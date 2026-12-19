/// 术数流派视角。
///
/// 口径与网页端 `lib/shushu/school-perspective.ts` 同源（用户要求「以网页端为准」）：
/// 流派只影响**解读口径/侧重**，不改变排盘事实——同一张盘，换流派只是换讲法。
///
/// 网页端没有登记的门（姓名学、太乙、签占、如尼、骰子）按通行口径补了流派，
/// 标了 `// 补充`，方便以后核对。
library;

import 'dart:convert';

import '../update/app_updater.dart' show readHotText;

/// 一个流派：短名（UI 显示）+ 注入解读的视角说明
class School {
  const School(this.name, this.prompt);

  final String name;
  final String prompt;
}

const Map<String, List<School>> kSchools = {
  // ── 占卜 ──
  'liuyao': [
    School('纳甲筮法', '以「纳甲筮法」传统视角：重世应、六亲、动变与月建日辰的生克旺衰，用象讲事态风格。'),
    School('六爻意象', '以「六爻意象」视角：重卦象、爻位与辞象，偏重事态气质与心理取象，少作定量判断。'),
  ],
  'meihua': [
    School('体用生克', '以「体用生克」正统视角：先定体用，再论互卦变卦与五行生克，强调时机与趋势。'),
    School('象数直观', '以「象数直观」视角：重卦象、外应与联想，偏重启发思路，结论留有开放空间。'),
  ],
  'xiaoliuren': [
    School('三传六宫', '以「三传六宫」传统视角：月日时落宫，重落点吉凶气质与事态节奏。'),
    School('小六壬口诀', '以「小六壬口诀」视角：偏重传统口诀意象与日常决断的风格提示。'),
  ],
  // ── 三式 ──
  'qimen': [
    School('时家转盘', '以「时家奇门 · 转盘」视角：重九宫格局、门星神仪组合与方位取象。'),
    School('飞盘', '以「奇门 · 飞盘」视角：重星门飞布与宫位叠临，强调时空格局的流动。'),
  ],
  'daliuren': [
    School('四课三传', '以「四课三传」正统视角：重课体、传变与天将，讲事态结构与过程。'),
    School('大六壬象意', '以「大六壬 · 象意」视角：重类象与人事取象，偏重风格与关系解读。'),
  ],
  'jinkou': [
    School('四课', '以「金口诀 · 四课」视角：人元、贵神、将神、地分层层取象，重主客关系。'),
    School('象数', '以「金口诀 · 象数」视角：重地分与将神的类象，偏重事态定位与风格。'),
  ],
  'taiyi': [
    // 补充：网页端未登记，按通行口径
    School('太乙九宫', '以「太乙九宫」视角：重太乙临宫、主客算与九宫格局的传统说法。'),
    School('积年推局', '以「积年推局」视角：重积年与局数的时间框架，讲大势而不作细断。'),
  ],
  // ── 星象 ──
  'astrology': [
    School('古典占星', '以「古典占星」视角：重宫位主星、庙旺与相位容许度，兼看格局。'),
    School('心理占星', '以「心理占星」视角：重行星落座与相位的心理意象，偏重性格与成长议题。'),
  ],
  'qizheng': [
    School('命主', '以「七政四余 · 命主」视角：重命宫、十一曜与二十八宿，以立命论人。'),
    School('宫度', '以「七政四余 · 宫度」视角：重十二宫分布与星曜躔度，偏重结构解读。'),
  ],
  // ── 风水 ──
  'bazhai': [
    School('八宅命卦', '以「八宅 · 命卦」视角：重命卦与四吉四凶方的传统布局含义。'),
    School('紫白飞星', '以「紫白飞星」视角：重九宫飞泊与流年飞星的时空分布。'),
  ],
  'xuankong': [
    School('山向星', '以「玄空 · 山向星」视角：重运盘、山星向星与零神正神，兼看兼向。'),
    School('旺衰', '以「玄空 · 旺衰」视角：重当运与失运、生旺退气的格局判断。'),
  ],
  // ── 择日 / 运气 / 其他 ──
  'huangli': [
    School('建除十二神', '以「建除十二神」视角：重建除值与宜忌传统口径。'),
    School('干支节气', '以「干支节气」视角：重干支、节气与二十八宿的历法含义。'),
  ],
  'wuyun': [
    School('中运', '以「五运六气 · 中运」视角：重中运、司天在泉与主客六气的格局。'),
    School('时气', '以「五运六气 · 时气」视角：重节气时序与气化偏盛的风格提示。'),
  ],
  'huangji': [
    School('元会运世', '以「元会运世」视角：重时间大框架与历史节律的传统说法。'),
    School('皇极象数', '以「皇极 · 象数」视角：重卦气与数的推演意象。'),
  ],
  'name': [
    // 补充：网页端未登记，按通行口径
    School('五格剖象', '以「五格剖象」视角：重天人格地格与数理吉凶的传统讲法。'),
    School('三才配置', '以「三才配置」视角：重天地人三才的五行配合与生克。'),
  ],
  'lingqian': [
    // 补充：网页端未登记，按通行口径
    School('签谱本义', '以「签谱本义」视角：重签文原意与签等传统口径。'),
    School('签意引申', '以「签意引申」视角：重签文意象与当下处境的启发式解读。'),
  ],
  'tarot': [
    School('牌意正统', '以「塔罗 · 牌意正统」视角：重牌面正逆位与牌阵位置的传统牌义。'),
    School('心理投射', '以「塔罗 · 心理投射」视角：重牌面意象与提问心境的启发式解读。'),
  ],
  'lenormand': [
    School('牌组组合', '以「雷诺曼 · 牌组组合」视角：重牌与牌相邻的组词与距离读法。'),
    School('具象', '以「雷诺曼 · 具象」视角：重牌面日常物象与事态风格的直白提示。'),
  ],
  'rune': [
    // 补充：网页端未登记，按通行口径
    School('正逆位', '以「如尼 · 正逆位」视角：重符文正逆位的传统含义。'),
    School('元素对应', '以「如尼 · 元素对应」视角：重符文与元素、方位的对应关系。'),
  ],
  'dice': [
    // 补充：网页端未登记，按通行口径
    School('行星骰', '以「骰子 · 行星骰」视角：重行星落点的传统含义。'),
    School('星座宫位', '以「骰子 · 星座宫位」视角：重星座与宫位组合的风格提示。'),
  ],
  // ── 主盘 ──
  'ziwei': [
    School('三合', '以「紫微 · 三合」视角：重三方四正、主星组合与格局。'),
    School('飞星', '以「紫微 · 飞星」视角：重四化飞星与宫位牵引。'),
  ],
  'bazi': [
    School('子平格局', '以「子平 · 格局」视角：重月令、格局与用神，讲结构层次。'),
    School('盲派象法', '以「盲派 · 象法」视角：重干支类象、宫位与做功方式，偏重实象解读。'),
  ],
  'vedic': [
    School('本命', '以「吠陀 · 本命」视角：重上升、月亮宿与九曜落宫。'),
    School('大运', '以「吠陀 · 大运」视角：重 Vimshottari 大运分期与运期主题。'),
  ],
  // ── 单流派（网页端即如此）──
  'dream': [School('传统解梦', '以传统解梦意象视角：重象征与情绪联想。')],
  'mbti': [School('四维倾向', '以四维倾向视角：重行为偏好与情境变化。')],
  'xiangtu': [School('传统相法', '以传统相法视角：重可见特征的风格化描述，不预言吉凶。')],
};

/// 取某门术数的流派列表；没有登记的返回空（UI 上不加流派切换）
/// 资源热更覆盖的流派列表（`hotres/.../schools.json`），缺省为空。
Map<String, List<School>> _hotSchools = const {};

/// 启动时调用：读取资源包里的 `schools.json`，热覆盖内置流派视角。
/// 坏包/缺文件不生效，继续用内置 `kSchools`。
Future<void> loadHotSchools() async {
  _hotSchools = const {};
  try {
    final raw = await readHotText('schools.json');
    if (raw == null || raw.isEmpty) return;
    final j = jsonDecode(raw);
    if (j is! Map) return;
    final sc = j['schools'];
    if (sc is! Map) return;
    final m = <String, List<School>>{};
    sc.forEach((k, v) {
      if (v is List) {
        final list = <School>[];
        for (final e in v) {
          if (e is Map) {
            final name = '${e['name'] ?? ''}'.trim();
            final prompt = '${e['prompt'] ?? ''}'.trim();
            if (name.isNotEmpty && prompt.isNotEmpty) {
              list.add(School(name, prompt));
            }
          }
        }
        if (list.isNotEmpty) m['$k'] = list;
      }
    });
    if (m.isNotEmpty) _hotSchools = m;
  } catch (_) {
    // 坏资源包不生效，用内置
  }
}

List<School> schoolsOf(String method) =>
    _hotSchools[method] ?? kSchools[method] ?? const [];

/// 注入解读的流派说明（与网页端同格式）
String schoolPrompt(School s) =>
    '\n\n【本次解读流派视角】${s.prompt}\n'
    '（按该流派侧重组织解读，但仍须遵守本术数输出规范与合规铁律。）';
