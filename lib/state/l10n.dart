/// 墨荆中英文切换（v2.7.4）。
///
/// 默认中文。所有界面文案、复制模板默认输出纯中文；用户可在「我的」切到 English。
/// 主壳层、综合、我的、会员购买等主路径的文案会随语言即时切换并持久化到本机。
library;

enum AppLang { zh, en }

class L10n {
  L10n._();

  /// 当前语言；由 AppState 在启动恢复与切换时同步。
  static AppLang current = AppLang.zh;

  static bool get isEn => current == AppLang.en;
  static bool get isZh => current != AppLang.en;

  /// 显式双语文案。
  static String t(String zh, String en) => isEn ? en : zh;

  /// 中文优先：英文模式下查词典，未收录时回退中文（避免空白）。
  static String auto(String zh) => isEn ? (_en[zh] ?? zh) : zh;

  static const Map<String, String> _en = <String, String>{
    // 底部导航
    '主页': 'Home',
    '知识库': 'Library',
    '综合': 'Overview',
    '我的': 'Me',
    '术数': 'Methods',
    // 页面标题 / 副标题
    '三盘立命 · 术数排盘': 'Zi Wei · BaZi · Vedic',
    '单人命盘全景档案': 'Full natal archive',
    '账户 · 主题 · 设置': 'Account · Theme · Settings',
    '模型身份群组': 'Model Groups',
    '按需解锁 · 支付成功自动开通': 'Unlock on demand',
    '墨荆会员': 'Mojing Membership',
    '会员中心': 'Membership',
    // 综合页板块
    '今日': 'Today',
    '运势': 'Fortune',
    '性格': 'Character',
    '事业': 'Career',
    '感情': 'Love',
    '健康': 'Health',
    '开运': 'Lucky',
    '对照': 'Compare',
    // 我的页
    '界面颜色风格': 'Color Theme',
    '仅本机生效': 'Local only',
    '阅读与交互偏好': 'Reading & Motion',
    '清理缓存': 'Clear Cache',
    '联系我们': 'Contact Us',
    '服务条款': 'Terms',
    '隐私政策': 'Privacy',
    '退出登录': 'Sign Out',
    '软件与更新': 'App & Updates',
    '语言设置': 'Language',
    '界面与复制语言': 'App & Copy Language',
    '中文': '中文',
    'English': 'English',
    '会员权益': 'Benefits',
    '当前会员': 'Current Plan',
    '去开通': 'Upgrade',
    '查看权益': 'View',
  };
}
