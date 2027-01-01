/**
 * Flutter 客户端「内置更新」清单（AppUpdater 读 /api/app/flutter-latest）。
 * 字段与客户端 UpdateManifest.tryParse 对齐：
 *   codeVersion  → 安装包版本（比安装的版本新就提示下载 APK）
 *   resourceVersion → 资源热更版本（Flutter 端目前没有资源包，留空）
 * 数据源就是下载页用的 public/app-version.json，避免两处版本号打架。
 */
import { promises as fs } from 'fs';
import path from 'path';

export const runtime = 'nodejs';
export const dynamic = 'force-dynamic';

export async function GET(): Promise<Response> {
  // 资源热更清单（scripts 生成，放 public/res/latest.json）
  let res: Record<string, unknown> = {};
  try {
    const rj = JSON.parse(
      await fs.readFile(path.join(process.cwd(), 'public', 'res', 'latest.json'), 'utf8'),
    );
    res = {
      resourceVersion: String(rj.resourceVersion || ''),
      packUrl: String(rj.packUrl || ''),
      packSize: Number(rj.packSize || 0),
      packSha256: String(rj.packSha256 || ''),
    };
  } catch {
    // 没有资源包：resourceVersion 留空，客户端跳过资源更新
  }
  try {
    const file = path.join(process.cwd(), 'public', 'app-version.json');
    const j = JSON.parse(await fs.readFile(file, 'utf8'));
    return Response.json(
      {
        codeVersion: String(j.versionName || ''),
        versionCode: Number(j.versionCode || 0),
        resourceVersion: '',
        // 2.2.10 起只提供 4 个正式安装包（Android 64 位、iOS 26、macOS 26、Windows 11）；
        // 客户端更新弹窗统一打开下载页，由用户在系统默认浏览器里选择并下载。
        apkUrl: String(j.downloadPage || 'https://shushu.cyou/download.html'),
        downloadPage: String(j.downloadPage || 'https://shushu.cyou/download.html'),
        apkUrlArm64: String(j.apkUrlArm64 || j.apkUrl || ''),
        apkSizeArm64: String(j.apkSizeArm64 || j.apkSize || ''),
        apkSha256Arm64: String(j.apkSha256Arm64 || j.apkSha256 || ''),
        apkSize: String(j.apkSize || ''),
        apkSha256: String(j.apkSha256 || ''),
        notes: String(j.notes || ''),
        // iOS 16 直链与校验信息：客户端「检查更新」按 platforms.ios.ios16 选择 IPA 与签名工具
        platforms: j.platforms || {},
        ...res,
      },
      { headers: { 'Cache-Control': 'no-store' } },
    );
  } catch {
    return Response.json({ codeVersion: '', resourceVersion: '' }, { status: 200 });
  }
}
