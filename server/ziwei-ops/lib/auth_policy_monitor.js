'use strict';
/**
 * 注册认证策略与平台安装包矩阵只读监测模块（v2.6.3 新增）。
 *
 * 硬约束：
 * - 只做本地只读文件读取与 systemctl is-active 状态查询；
 * - 不发任何模型测活请求、不发任何邮件、不触发验证码核销、不调用外部 HTTP 探测。
 */
function createAuthPolicyMonitor({ fs, run, manifestPath = '/opt/ziwei/ziwei-doushu/public/app-version.json', authDistDir = '/opt/shushu-auth/dist/auth' }) {
  const authServiceFile = `${authDistDir}/auth.service.js`;
  const captchaUtilFile = `${authDistDir}/captcha.util.js`;
  const webPanelFile = '/opt/ziwei/ziwei-doushu/components/AuthPanel.tsx';
  const profileDartFile = '/opt/ziwei/app-flutter-src/lib/pages/profile_page.dart';

  async function readFileSafe(p) {
    try { return await fs.promises.readFile(p, 'utf8'); } catch { return ''; }
  }

  function extractPackages(m) {
    const urls = [];
    const add = (u) => { if (typeof u === 'string' && /^https?:\/\//.test(u) && !urls.includes(u)) urls.push(u); };
    if (!m || typeof m !== 'object') return urls;
    add(m.apkUrl); add(m.apkUrlArm64);
    for (const p of Object.values(m.platforms || {})) {
      if (!p || typeof p !== 'object') continue;
      for (const v of Object.values(p)) {
        if (v && typeof v === 'object' && typeof v.url === 'string') add(v.url);
      }
    }
    return urls;
  }

  async function read(force = false) {
    const [svcText, capText, panelText, avRaw, svcState] = await Promise.all([
      readFileSafe(authServiceFile),
      readFileSafe(captchaUtilFile),
      readFileSafe(webPanelFile),
      readFileSafe(manifestPath),
      run('systemctl', ['is-active', 'shushu-auth'], { timeout: 8000 }).then((r) => String(r.out || '').trim()).catch(() => 'unknown'),
    ]);

    let av = null;
    try { av = JSON.parse(avRaw); } catch { av = null; }

    const captchaPatchLive = !!capText && svcText.includes('verifyCaptchaOnce') && svcText.includes('getRegisterCaptcha');
    const codeOptionalPatch = svcText.includes('if (hasCaptcha)') && svcText.includes('captchaRequired');
    const ownEmailGuard = svcText.includes('assertOwnEmailIfLoggedIn') && svcText.includes('emailMismatch');
    const referralAfterVerify = svcText.includes('defer') || (svcText.includes('if (emailCodeVerified)') && svcText.includes('rewardOnEmailConfirmed'));
    const webRegisterNoEmailCode = !!panelText && !panelText.includes('sendRegEmailCode') && panelText.includes('captchaToken');
    const webMeVerifyUi = !!panelText && panelText.includes('confirmEmailCode(user.email') && !panelText.includes('邮箱验证码通道暂未开放');
    const versionCode = Number((av && av.versionCode) || 0);
    const versionName = String((av && av.versionName) || '');

    const pkgUrls = extractPackages(av);
    const pkgNames = pkgUrls.map((u) => { try { return decodeURIComponent(new URL(u).pathname.split('/').pop()); } catch { return u; } });
    const retiredRe = /arm32|ios16-compat|windows10-noeffect|win10-noeffect|macos16-noeffect|mac16-noeffect/i;
    const hasRetired = pkgNames.some((n) => retiredRe.test(n)) || Boolean(av && av.apkUrlArm32) ||
      Boolean(av && av.platforms && ((av.platforms.ios && av.platforms.ios.ios16) || (av.platforms.windows && av.platforms.windows.win10) || (av.platforms.macos && av.platforms.macos.mac16)));

    const matrixTarget = versionCode >= 2000030
      ? { expectedCount: 4, activeCount: pkgNames.length, packages: pkgNames, retiredRemoved: !hasRetired, ok: pkgNames.length === 4 && !hasRetired, note: '仅保留 4 个正式包：安卓 64 位、iOS 26、macOS 26、Windows 11；其余 4 个变体已下线（410）' }
      : { expectedCount: 4, activeCount: pkgNames.length, packages: pkgNames, retiredRemoved: !hasRetired, ok: pkgNames.length === 4 && !hasRetired, note: `当前线上清单为 ${versionName || '—'}（切换至 v2.2.10 后收敛为 4 包）` };

    const authOk = svcState === 'active' && captchaPatchLive && codeOptionalPatch && ownEmailGuard;
    return {
      ts: Date.now(),
      service: 'shushu-auth',
      serviceActive: svcState === 'active',
      serviceState: svcState || 'unknown',
      ok: authOk,
      registration: {
        mode: '邮箱 + 邀请码 + 人机验证',
        emailCodeAtRegister: false,
        legacyClientCompat: '已安装旧客户端（v2.2.9 及更早）仍兼容原邮箱验证码注册通道，升级至 v2.3.0 及以上版本后使用新流程并可体验最新模型群组与追问功能',
        captchaType: '服务端 HMAC 签名算术挑战（5 分钟有效、一次性核销，答案哈希不落明文）',
        captchaPatchLive,
        codeOptionalPatch,
        legacyRegisterCodeEndpoint: '保留兼容已装机旧客户端；新网页与新客户端不再调用',
      },
      emailVerify: {
        location: '「我的」内主动验证码验证（Web /me 页 + 账户面板 + App「我的」页）',
        purpose: 'verify',
        ownEmailGuard,
        webMeVerifyUi,
        benefit: '验证后 AI 解读等积分消耗享 9 折；个人邀请奖励顺延至邮箱验证后结算（防自邀刷分）',
      },
      webFrontend: {
        versionTag: panelText.includes('V1.0.20') ? 'V1.0.20' : (panelText.includes('V1.0.19') ? 'V1.0.19' : (panelText.includes('V1.0.18') ? 'V1.0.18' : '旧版')),
        registerNoEmailCode: webRegisterNoEmailCode,
      },
      appVersion: { versionName, versionCode, platformMatrix: matrixTarget },
      zeroProbeNote: '本卡片仅读本地文件与 systemctl 状态，不做模型测活、不发邮件、不请求外部模型接口',
      profileDartChecked: Boolean(await readFileSafe(profileDartFile)),
    };
  }

  return { read };
}
module.exports = { createAuthPolicyMonitor };
