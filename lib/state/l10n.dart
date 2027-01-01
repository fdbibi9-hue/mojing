/// 墨荆中英文切换（v2.7.4）。
///
/// 默认中文。所有界面文案、复制模板默认输出纯中文；用户可在「我的」切到 English。
/// 主壳层、综合、我的、会员购买等主路径的文案会随语言即时切换并持久化到本机。
library;

import '../data/l10n_en_dict.dart';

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
  static String auto(String zh) => isEn ? (_en[zh] ?? tr(zh)) : zh;

  static final Map<String, String> _trCache = <String, String>{};
  static Map<String, List<_CompiledL10nPattern>>? _patIndex;
  static List<_CompiledL10nPattern>? _patWild;

  static final RegExp _cjk = RegExp(r'[\u3400-\u9fff]');
  static bool hasCjk(String s) => _cjk.hasMatch(s);

  static void _ensurePatterns() {
    if (_patIndex != null) return;
    final idx = <String, List<_CompiledL10nPattern>>{};
    final wild = <_CompiledL10nPattern>[];
    for (final p in kL10nEnPatterns) {
      if (p.parts.isEmpty) continue;
      final src = '^${p.parts.map(RegExp.escape).join('(.+?)')}\$';
      final c = _CompiledL10nPattern(RegExp(src, dotAll: true), p.en);
      final prefix = p.parts.first;
      if (prefix.isEmpty) {
        wild.add(c);
      } else {
        idx.putIfAbsent(prefix.substring(0, 1), () => <_CompiledL10nPattern>[]).add(c);
      }
    }
    _patIndex = idx;
    _patWild = wild;
  }

  /// 全局自动翻译：中文模式下原样返回；英文模式优先手工词典，其次
  /// 全量离线生成的界面词典与动态模板，最后回退原文。
  static String tr(String s) {
    if (!isEn || s.isEmpty || !hasCjk(s)) return s;
    final hit = _trCache[s];
    if (hit != null) return hit;
    var out = _en[s];
    out ??= kL10nEnStatic[s];
    if (out == null) {
      _ensurePatterns();
      final first = s.substring(0, 1);
      final candidates = <_CompiledL10nPattern>[
        ...?_patWild,
        ...?_patIndex?[first],
      ];
      for (final c in candidates) {
        final m = c.re.firstMatch(s);
        if (m == null) continue;
        var repl = c.en;
        for (var i = 0; i < m.groupCount; i++) {
          repl = repl.replaceAll('{{$i}}', m.group(i + 1) ?? '');
        }
        out = repl;
        break;
      }
    }
    final result = out ?? s;
    _trCache[s] = result;
    return result;
  }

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

class _CompiledL10nPattern {
  const _CompiledL10nPattern(this.re, this.en);
  final RegExp re;
  final String en;
}
