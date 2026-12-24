export const metadata = {
  title: '隐私政策 · 墨荆',
  description: '墨荆隐私政策：收集范围、面相手相照片等敏感信息处理、第三方 AI 处理者、数据保留期限、用户权利与未成年人保护。',
};

const H2 = ({ children }: { children: React.ReactNode }) => (
  <h2 style={{ fontSize: 20, marginTop: 32, marginBottom: 12 }}>{children}</h2>
);
const NOTE = ({ children }: { children: React.ReactNode }) => (
  <div style={{ background: 'var(--ac-bg)', border: '1px solid var(--ac-bdr)', padding: 16, borderRadius: 12, margin: '14px 0' }}>{children}</div>
);

export default function PrivacyPage() {
  return (
    <>
      <header style={{ position: 'sticky', top: 0, zIndex: 50, background: 'var(--bg-0)', borderBottom: '1px solid var(--bdr)', padding: '14px 24px', display: 'flex', alignItems: 'center', gap: '16px' }}>
        <a href="/" style={{ display: 'inline-flex', alignItems: 'center', gap: '6px', fontSize: '15px', color: 'var(--tx-3)', textDecoration: 'none' }}>
          <span style={{ fontSize: '18px' }}>‹</span><span>返回首页</span>
        </a>
        <div style={{ width: '1px', height: '20px', background: 'var(--bdr-med)' }} />
        <span style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.2em' }}>墨荆</span>
      </header>
      <main style={{ maxWidth: 820, margin: '0 auto', padding: '60px 24px 80px', color: 'var(--tx-1)', lineHeight: 1.9 }}>
        <h1 style={{ fontSize: 32, fontWeight: 600, marginBottom: 8 }}>隐私政策</h1>
        <p style={{ fontSize: 14, color: 'var(--tx-3)', marginBottom: 32 }}>最后更新：2026 年 12 月 17 日 · 生效日期：2026 年 12 月 17 日</p>

        <H2>1. 我们收集的信息</H2>
        <p>我们坚持最小必要原则，仅收集实现排盘、知识库查阅和 AI 解读所必需的信息：</p>
        <ul style={{ paddingLeft: 24 }}>
          <li><strong>命盘信息</strong>：姓名（选填）、出生公历年月日、出生时间、性别、出生省/市及经度；</li>
          <li><strong>面相 / 手相照片（敏感个人信息）</strong>：仅在您主动使用“面相手相（图片）”功能时上传，处理方式见第 2 条；</li>
          <li><strong>问题与对话</strong>：您主动输入的提问、追问及 AI 回复，用于当次生成与上下文连续；</li>
          <li><strong>本地记录</strong>：主题偏好、最近命盘、草稿等保存在您的浏览器 localStorage；</li>
          <li><strong>日志</strong>：访问时间、接口状态、错误信息等安全日志，不记录您的完整命盘正文；</li>
          <li><strong>反馈</strong>：您主动提交的“准 / 不准”评分或文字反馈。</li>
          <li><strong>账户、邮箱与验证码</strong>：注册与重置密码时需填写邮箱，系统会向该邮箱发送 6 位验证码，发件人名称为「墨荆」；验证码仅保存不可逆哈希与有效期并限制尝试次数，密码采用不可逆加密存储；积分流水与充值订单仅用于计费与对账。</li>
        </ul>

<H2>2. 面相 / 手相照片的处理（重要）</H2>
        <NOTE>
          面相 / 手相照片可能构成<strong>敏感个人信息（生物识别信息）</strong>。仅在您主动上传时收集，仅用于当次相术取象解读：<br />
          ① 图片在服务端压缩后发送给第三方视觉 AI 服务商完成当次识别；<br />
          ② 识别完成后不长期保存原图，不用于模型训练、广告画像或向无关第三方共享；<br />
          ③ 您可以随时撤回同意，并通过客服渠道申请删除服务器侧残留数据；<br />
          ④ 请勿上传他人照片或包含他人隐私的图片，否则由上传者承担相应责任。<br /><br />
          根据《个人信息保护法》，处理敏感个人信息应取得您的<strong>单独同意</strong>。您点击上传并提交，即表示单独同意本条所述处理目的、方式和范围。
        </NOTE>

        <H2>3. 我们如何使用信息</H2>
        <ul style={{ paddingLeft: 24 }}>
          <li>命盘信息用于当次排盘、真太阳时校正和 AI 解读；</li>
          <li>问题与对话用于生成回复和保持上下文；不会用于与本次服务无关的广告推送；</li>
          <li>本地记录用于记住主题、最近命盘和草稿，您可在浏览器中清除；</li>
          <li>日志用于安全审计、故障排查和配合监管部门依法调查；</li>
          <li>经脱敏、聚合后的统计信息可用于改进内容质量和产品体验，不包含可识别个人的信息。</li>
        </ul>

        <H2>4. 第三方处理者与跨境传输</H2>
        <p>为实现 AI 解读和图片识别，我们可能向以下类型的服务商传输必要信息：</p>
        <ul style={{ paddingLeft: 24 }}>
          <li><strong>大语言模型服务商</strong>：命盘事实、您的问题、必要的对话上下文；不主动发送姓名、照片等非必要信息；</li>
          <li><strong>视觉 AI 服务商</strong>：仅处理您主动上传的面相 / 手相照片；</li>
          <li><strong>云服务与日志服务商</strong>：技术承载、安全审计；</li>
          <li><strong>支付 / 短信服务商</strong>：仅在相应功能上线且您主动使用时涉及；</li>
          <li>司法机关或政府部门基于法律法规的合法要求。</li>
        </ul>
        <p>部分模型服务商可能位于境外。如涉及个人信息跨境传输，我们将按《个人信息保护法》《数据出境安全评估办法》等规定，在适用范围内取得单独同意、开展安全评估或采取其他合法措施；您可随时停止使用相关功能。</p>

        <H2>5. 数据存储与保留期限</H2>
        <ul style={{ paddingLeft: 24 }}>
          <li>命盘历史、草稿和主题偏好默认保存在<strong>您的浏览器 localStorage</strong>，服务器不长期保存完整命盘历史；</li>
          <li>面相 / 手相原图在识别完成后不长期保存；</li>
          <li>系统安全日志按《网络安全法》要求留存<strong>不少于六个月</strong>，本平台当前实际保留约 180 天；</li>
          <li>如未来开通账号，账号与订单信息按法定义务和交易需要保留；注销后按法律允许的最短期限删除或匿名化。</li>
        </ul>

        <H2>6. 您的权利</H2>
        <ul style={{ paddingLeft: 24 }}>
          <li><strong>查询与复制</strong>：查看您的本地历史、草稿和（如未来开通的）账号信息；</li>
          <li><strong>更正</strong>：修改不准确的个人信息；</li>
          <li><strong>删除</strong>：删除本地记录、申请删除服务器侧照片残留数据；</li>
          <li><strong>撤回同意</strong>：停止使用 AI 解读、图片识别或清除浏览器本地存储；</li>
          <li><strong>注销</strong>：如未来开通账号，可申请注销并按第 5 条处理数据。</li>
        </ul>
        <p>您可通过站内“联系客服”入口或运营主体公示的联系方式行使上述权利。我们将在<strong>15 个工作日内</strong>回复；法律另有规定的除外。</p>

        <H2>7. Cookie 与本地存储</H2>
        <p>本站使用 localStorage 保存主题偏好、最近命盘、草稿和（如适用）登录状态，不使用第三方广告 Cookie。您可在浏览器设置中清除；清除后历史记录、主题偏好和草稿等本地功能会受影响，但不影响排盘算法的基本使用。</p>

        <H2>8. 未成年人保护</H2>
        <p>本平台面向年满 18 周岁的用户。未成年人应在监护人同意和指导下使用，不得将解读内容用于重大人生决策。</p>
        <p>依据《个人信息保护法》与《未成年人网络保护条例》，不满 14 周岁的未成年人个人信息属于敏感个人信息，处理前应取得监护人的单独同意。该年龄段用户请由监护人代为操作；如我们发现未经监护人同意收集了此类信息，将依法删除。</p>

        <H2>9. 信息安全与安全事件</H2>
        <p>我们采取 HTTPS 传输、访问控制、最小权限、日志审计等措施保护信息。互联网传输和存储无法保证绝对安全；如发生个人信息泄露、篡改、丢失等安全事件，我们将按法律要求及时采取补救措施并通知您和相关监管部门。</p>

        <H2>10. 政策更新与联系方式</H2>
        <p>本政策更新后将在本页面公示，重大变更会以显著方式提示。继续使用即表示接受更新后的政策；如不同意，请停止使用相关功能。</p>
        <p>如对本政策或个人信息处理有疑问、投诉或行使权利，可通过站内“联系客服”入口或运营主体公示的联系方式联系我们。</p>

        <p style={{ marginTop: 48, fontSize: 14, color: 'var(--tx-3)' }}>
          <a href="/terms" style={{ color: 'var(--ac)' }}>服务条款</a> · <a href="/" style={{ color: 'var(--ac)' }}>返回首页</a>
        </p>
      </main>
    </>
  );
}
