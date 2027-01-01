/// 墨荆中英文切换（v2.7.4）。
///
/// 默认中文。所有界面文案、复制模板默认输出纯中文；用户可在「我的」切到 English。
/// 主壳层、综合、我的、会员购买等主路径的文案会随语言即时切换并持久化到本机。
library;

import '../data/pinyin_dict.dart';

enum AppLang { zh, en }

class L10n {
  L10n._();

  /// 当前语言；由 AppState 在启动恢复与切换时同步。
  static AppLang current = AppLang.zh;

  static bool get isEn => current == AppLang.en;
  static bool get isZh => current != AppLang.en;

  /// 显式双语文案。英文为空、与中文相同、仍含中文或疑似乱码占位时，
  /// 统一走 [tr] 的人工词典 / 拼音回退，保证英文模式下不夹中文、不出坏翻译。
  static String t(String zh, String en) {
    if (!isEn) return zh;
    if (en.isEmpty || en == zh || hasCjk(en) || _looksBroken(en)) return tr(zh);
    return en;
  }

  /// 中文优先：英文模式下查人工词典；未收录或译文不可用时走拼音回退。
  static String auto(String zh) {
    if (!isEn) return zh;
    final hit = _en[zh];
    if (hit != null && !hasCjk(hit) && !_looksBroken(hit)) return hit;
    return tr(zh);
  }

  static bool _looksBroken(String s) =>
      s.contains('ZXQ') || s.contains('ZXZ') || s.contains('??');

  static final Map<String, String> _trCache = <String, String>{};

  static final RegExp _cjk = RegExp(r'[\u3400-\u9fff\uf900-\ufaff]');
  static bool hasCjk(String s) => _cjk.hasMatch(s);

  /// 把一段中文按字转成无声调、空格分隔的拼音；英文/数字/标点原样保留。
  /// 用于英文模式下漏翻、错翻、翻不出来的界面文案兜底（用户要求直接用拼音）。
  static String toPinyin(String zh) {
    final buf = StringBuffer();
    var pendingSpace = false;
    for (final rune in zh.runes) {
      final ch = String.fromCharCode(rune);
      final py = kPinyinChar[ch];
      if (py != null && py.isNotEmpty) {
        if (buf.isNotEmpty && pendingSpace) buf.write(' ');
        buf.write(py);
        pendingSpace = true;
      } else if (_cjk.hasMatch(ch)) {
        // 极少数未收录汉字：保留原字而不是输出空白
        if (buf.isNotEmpty && pendingSpace) buf.write(' ');
        buf.write(ch);
        pendingSpace = true;
      } else {
        buf.write(ch);
        // 任意非拼音字符之后，下一个拼音前补空格（保留英文/数字/标点原样）
        pendingSpace = true;
      }
    }
    return buf.toString().replaceAll(RegExp(r' {2,}'), ' ').trim();
  }

  /// 全局自动翻译：中文模式下原样返回；英文模式优先人工词典，
  /// 其次把整段中文按字转无声调拼音（不再使用机翻大词典与坏模板）。
  static String tr(String s) {
    if (!isEn || s.isEmpty || !hasCjk(s)) return s;
    final hit = _trCache[s];
    if (hit != null) return hit;
    var out = _en[s];
    if (out == null || hasCjk(out) || _looksBroken(out)) out = toPinyin(s);
    _trCache[s] = out;
    return out;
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
    // 我的命盘 / QQ 机器人 / 命盘知识库速查
    '我的命盘': 'My Chart',
    '绑定给墨墨 · 个人黄历与今日运势': 'Momo · Personal Almanac & Daily Fortune',
    '还没有选择命盘': 'No chart selected yet',
    '墨墨正在使用这张命盘': 'Momo is using this chart',
    '先添加或选择一张属于你的命盘。选好后，绑定 QQ 机器人「墨墨」，发送 /我的黄历 或 /今日运势 就能按这张盘查看。': 'Add or select your own chart first. Then bind the QQ bot Momo and send /我的黄历 or /今日运势 to view your personal almanac and fortune.',
    '添加命盘': 'Add Chart',
    '正在打开…': 'Opening…',
    '当前未登录：选择会先保存在本机，登录后自动同步到账号。': 'Not signed in: your choice is saved locally and synced after sign-in.',
    '已登录：选择后会自动同步到账号，QQ 机器人绑定同一账号即可读取。': 'Signed in: your choice syncs to your account for the bound QQ bot.',
    '从已排命盘中选择': 'Choose from Saved Charts',
    '还没有排盘记录。点击上方「添加命盘」填写出生信息，排盘后就会出现在这里。': 'No saved charts yet. Tap Add Chart above and enter birth details; the chart will appear here.',
    '已选定': 'Selected',
    '待选择': 'Select',
    '已设为我的命盘，QQ 机器人同步使用': 'Set as My Chart for the QQ bot',
    '选择或添加命盘，QQ 机器人可查个人黄历与今日运势': 'Choose or add a chart for personal almanac & fortune on QQ',
    '知识库速查 · 盘面关键词': 'Library Quick Links · Chart Terms',
    '自动识别': 'Auto-detected',
    '从这张命盘里认出的术语，点击直接打开知识库里的对应条目。': 'Terms found in this chart; tap to open the matching library entry.',
    '落': 'in',
    '主星详解': 'Main Star',
    '紫微知识库': 'Zi Wei Library',
    '日主天干': 'Day Master',
    '五行喜忌': 'Five Elements',
    '十神': 'Ten Gods',
    '地支藏干': 'Hidden Stems',
    '大运流年': 'Luck Cycles',
    '六十甲子纳音': 'Na Yin',
    // AI 解读档位 / 墨荆专属 / 一级会员选组弹窗
    '快速': 'Quick',
    '完整': 'Full',
    '墨荆专属': 'Mojing Exclusive',
    '快速解读': 'Quick Reading',
    '完整解读': 'Full Reading',
    '墨荆专属解读': 'Mojing Exclusive Reading',
    '选择档位后手动开始 · 不会自动发起': 'Pick a mode and start manually · never auto-run',
    '开始快速解读': 'Start Quick Reading',
    '开始完整解读': 'Start Full Reading',
    '开始墨荆专属解读': 'Start Exclusive Reading',
    '重试解读（不重复扣积分）': 'Retry Reading (no extra charge)',
    '当前模式：快速解读。只依据这张盘的基本信息做重点解读，确认后点击下方「开始解读」，不会自动发起请求。': 'Current mode: Quick Reading. Focuses on the chart basics. Confirm and tap Start below; no request is sent automatically.',
    '当前模式：完整解读。在基础盘面之上带入古籍资料目录与原文，确认后点击下方「开始解读」，不会自动发起请求。': 'Current mode: Full Reading. Adds classical source catalog and excerpts on top of the chart. Confirm and tap Start below; no request is sent automatically.',
    '当前模式：墨荆专属解读。完整解读基础上再加入墨荆紫微数据集，价格是完整解读的 2 倍，确认后点击下方「开始解读」。': 'Current mode: Mojing Exclusive Reading. Adds the Mojing Zi Wei dataset on top of Full Reading, priced at 2× Full. Confirm and tap Start below.',
    '「墨荆专属解读」只有紫微斗数有，其他术数暂不提供。': 'Mojing Exclusive Reading is available for Zi Wei Dou Shu only.',
    '本门暂未收录完整口径资料': 'Full source material is not available for this method yet',
    '仅紫微斗数 · 完整解读 2 倍': 'Zi Wei only · 2× Full Reading',
    'VIP · 选择模型群组': 'VIP · Choose Model Groups',
    '你已开通 VIP，可任选 3 个付费模型群组解锁（每个群组代表一组同系模型；DeepSeek 免费默认可用）。': 'You are a VIP member. Choose any 3 paid model groups to unlock (each group covers one model family; DeepSeek is free by default).',
    'VIP': 'VIP',
    'SVIP': 'SVIP',
    '初识': 'Chushi',
    '启明': 'Qiming',
    '探微': 'Tanwei',
    '通幽': 'Tongyou',
    '洞玄': 'Dongxuan',
    '知微': 'Zhiwei',
    '观澜': 'Guanlan',
    '执象': 'Zhixiang',
    '合道': 'Hedao',
    '墨荆宗师': 'Mojing Zongshi',
    '选择模型群组': 'Choose Model Groups',
    '选择后以后就不能更改了，请谨慎选择。': 'This choice is final and cannot be changed later. Choose carefully.',
    '最多选择 3 个模型群组。': 'You can choose up to 3 model groups.',
    '已解锁所选的 3 个模型群组。': 'Your 3 selected model groups are unlocked.',
    '稍后再选': 'Later',
    '保存中…': 'Saving…',
    '确认选择': 'Confirm',
    '保存失败，请稍后再试。': 'Save failed. Please try again.',
    '选择后以后不能更改，请谨慎选择': 'This choice is final. Choose carefully.',
    '已选': 'Selected',
  };
}
