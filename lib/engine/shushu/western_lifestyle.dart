/// 西玄生活三门：灵摆、水晶与脉轮、茶叶咖啡渣占卜。
///
/// 这三门的起象本身就是随机或意象对应，不冒充历法。
library;

import 'models.dart';

int _lcgNext(int s) => (s * 48271) % 2147483647;

int _seedOf(int? seed) {
  var s = (seed ?? DateTime.now().microsecondsSinceEpoch).abs() % 2147483647;
  if (s == 0) s = 23;
  return s;
}

// ===========================================================================
// 8. 灵摆
// ===========================================================================

enum PendulumSwing {
  clockwise('顺时针', '明确肯定', '身体给出的是「可以、向前」'),
  counterclockwise('逆时针', '建议暂缓 / 否定', '现在还不是时候，或答案偏否'),
  horizontal('左右横摆', '时机未熟 / 需多观察', '信息不够，先看、先等'),
  vertical('前后纵摆', '换个角度再问', '问题本身需要改写成更具体的一句');

  const PendulumSwing(this.label, this.meaning, this.plain);
  final String label;
  final String meaning;
  final String plain;
}

ShushuResult pendulumCast({required String question, int? seed}) {
  final q = question.trim();
  if (q.isEmpty) {
    throw ShushuException('灵摆需要一句明确的是非或选择问题，例如「这次合作现在签合适吗」。');
  }
  var s = _seedOf(seed);
  s = _lcgNext(s);
  final swing = PendulumSwing.values[s % 4];
  s = _lcgNext(s);
  final amp = 1 + s % 5; // 1–5 摆幅
  final ampText = switch (amp) {
    1 => '很弱，几乎像没动',
    2 => '弱，刚够辨认方向',
    3 => '中等，方向清楚',
    4 => '较强，身体很明确',
    _ => '很强，几乎不需要猜',
  };

  return ShushuResult(
    kind: 'pendulum',
    title: '灵摆占卜',
    headline: '${swing.label} · ${swing.meaning}',
    subtitle: q,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '校准',
        rows: [
          const ShushuRow('静心', '先把摆锤静止，问一句「请用顺时针表示是」做校准'),
          const ShushuRow('起摆', '问完后不要用手指去「帮忙」，只看它自己走'),
          ShushuRow('本次摆向', swing.label, accent: true),
          ShushuRow('摆幅', '$amp / 5　$ampText'),
        ],
        note: swing.plain,
      ),
      ShushuSection(
        title: '行动建议',
        columns: 1,
        rows: [
          ShushuRow('白话', swing.plain, accent: true),
          const ShushuRow(
            '若摆向含糊',
            '先喝水、双脚着地，把问题改成能用「是/否」回答的一句，再起一次。同一件事一天只问一次。',
          ),
        ],
      ),
      shushuReadingGuide(
        howCast: '灵摆是身体微动被放大的是非仪。本盘在「静心校准」之后，用可复现种子随机给出四类经典摆向：'
            '顺时针=明确肯定，逆时针=暂缓/否定，左右横摆=时机未熟，前后纵摆=问题要换角度。'
            '摆幅 1–5 表示信号强弱。随机起象是这门术数本身的方法。',
        howRead: '先看方向（是/否/再等等/改问题），再看摆幅（信不信这信号）。弱摆幅时宁可再校准，不要硬解释。'
            '灵摆回答的是「你此刻身体的倾向」，不是外部世界已经写好的剧本。',
      ),
    ],
    disclaimer: '灵摆反映的是提问者当下的身体倾向，不能代替医疗、法律或重大决策。同一问题反复追问会把信号搅乱。',
    aiContext: {
      'swing': swing.name,
      'amp': amp,
      'question': q,
    },
  );
}

// ===========================================================================
// 9. 水晶与脉轮（界面配色不用蓝）
// ===========================================================================

class ChakraDef {
  const ChakraDef({
    required this.id,
    required this.name,
    required this.plain,
    required this.colorName,
    required this.crystals,
    required this.place,
    required this.breath,
    required this.keywords,
  });

  final String id;
  final String name;
  final String plain;
  final String colorName;
  final List<String> crystals;
  final String place;
  final String breath;
  final List<String> keywords;
}

/// 七脉轮。喉轮传统对应青绿，这里用「玉绿 / 青绿」表述，避免界面出现蓝色。
const List<ChakraDef> kChakras = [
  ChakraDef(
    id: 'root',
    name: '海底轮',
    plain: '安全感、生存、能不能落地',
    colorName: '赤红',
    crystals: ['红碧玉', '黑曜石', '血红石'],
    place: '靠近尾椎或放在两脚之间',
    breath: '把呼吸沉到会阴，想象脚底板有根',
    keywords: ['焦虑', '失眠', '害怕', '不安全', '漂', '没根', '生存', '钱不够'],
  ),
  ChakraDef(
    id: 'sacral',
    name: '脐轮',
    plain: '感受、欲望、创造的水流',
    colorName: '琥珀',
    crystals: ['橙方解石', '月光石', '太阳石'],
    place: '小腹、腰带位置',
    breath: '呼吸时让小腹轻轻鼓起再落下',
    keywords: ['情感', '疗愈', '亲密', '欲望', '卡住', '没感觉', '性', '关系'],
  ),
  ChakraDef(
    id: 'solar',
    name: '太阳神经丛',
    plain: '意志、消化、敢不敢做主',
    colorName: '暖金',
    crystals: ['黄水晶', '虎眼石', '琥珀'],
    place: '胃脘、上腹',
    breath: '吸气时把胸口略打开，呼气时说「我可以」',
    keywords: ['压力', '工作', '没力', '行动力', '不敢', '胃', '自信', '怕被看'],
  ),
  ChakraDef(
    id: 'heart',
    name: '心轮',
    plain: '连接、慈悲、对自己也温柔',
    colorName: '玉绿',
    crystals: ['绿幽灵', '蔷薇辉石', '粉晶'],
    place: '胸口正中',
    breath: '吸气到胸口，呼气时肩膀松开',
    keywords: ['心', '爱', '原谅', '孤独', '心疼', '关闭', '失落', '温柔'],
  ),
  ChakraDef(
    id: 'throat',
    name: '喉轮',
    plain: '表达、真实的声音',
    colorName: '青绿（玉绿）',
    crystals: ['天河石', '玉髓', '青绿莹石'],
    place: '喉咙、锁骨中窝',
    breath: '慢慢呼气发轻声「哈」，把没说的话呼出去',
    keywords: ['表达', '说不出', '卡顿', '嗓子', '不敢说', '沟通', '写作', '声音'],
  ),
  ChakraDef(
    id: 'third',
    name: '眉心轮',
    plain: '看见、直觉、头脑的画面',
    colorName: '墨紫',
    crystals: ['紫水晶', '萤石', '拉长石'],
    place: '两眉之间',
    breath: '眼睛轻闭，注意眉心那一小块温度',
    keywords: ['直觉', '混乱', '想太多', '方向', '看不清', '失眠', '多梦'],
  ),
  ChakraDef(
    id: 'crown',
    name: '顶轮',
    plain: '意义、连接更大的秩序',
    colorName: '暖白金',
    crystals: ['透明水晶', '硒盐', '白水晶'],
    place: '头顶上方约一掌',
    breath: '想象呼气从头顶轻轻散开，不要用力',
    keywords: ['意义', '空虚', '迷茫', '信仰', '无聊', '无意义', '灵性'],
  ),
];

int _scoreChakra(ChakraDef c, String q) {
  var s = 0;
  for (final k in c.keywords) {
    if (q.contains(k)) s += 2;
  }
  return s;
}

ShushuResult crystalHealing({required String theme}) {
  final q = theme.trim();
  if (q.isEmpty) {
    throw ShushuException('请写一个最想调理的身心主题，例如「焦虑失眠」「工作压力」「情感疗愈」。');
  }
  final scored = [
    for (final c in kChakras) (c, _scoreChakra(c, q)),
  ]..sort((a, b) => b.$2.compareTo(a.$2));

  // 无关键词命中时，按主题字的哈希稳定落到一个主导脉轮（非每次乱跳）
  var lead = scored.first.$1;
  var support = scored[1].$1;
  if (scored.first.$2 == 0) {
    var h = 0;
    for (final u in q.runes) {
      h = (h * 31 + u) & 0x7fffffff;
    }
    lead = kChakras[h % 7];
    support = kChakras[(h + 3) % 7];
    if (support.id == lead.id) support = kChakras[(h + 1) % 7];
  } else if (scored[1].$2 == 0) {
    support = kChakras[(_indexOfChakra(lead.id) + 3) % 7];
  }

  return ShushuResult(
    kind: 'crystal_healing',
    title: '水晶与脉轮',
    headline: '主导 ${lead.name}（${lead.colorName}）· 辅助 ${support.name}',
    subtitle: q,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '脉轮定位',
        rows: [
          ShushuRow('主导失衡', '${lead.name} · ${lead.plain}', accent: true),
          ShushuRow('辅助平衡', '${support.name} · ${support.plain}'),
          ShushuRow('传统色', '${lead.colorName}（界面只用墨、纸、暖金、琥珀、玉绿）'),
        ],
      ),
      ShushuSection(
        title: '天然水晶建议',
        columns: 1,
        rows: [
          ShushuRow('主导可备', lead.crystals.join('、'), accent: true),
          ShushuRow('辅助可备', support.crystals.join('、')),
          ShushuRow('佩戴 / 摆放', lead.place),
        ],
        note: '水晶是「提醒物」，不是药。选你看得顺眼、摸着踏实的那一颗即可。',
      ),
      ShushuSection(
        title: '日常呼吸 / 冥想',
        columns: 1,
        rows: [
          ShushuRow('${lead.name}呼吸', lead.breath, accent: true),
          ShushuRow('${support.name}呼吸', support.breath),
          const ShushuRow('时长', '一次 3–5 分钟即可，不必硬坐很久'),
        ],
      ),
      shushuReadingGuide(
        howCast: '按传统七脉轮身心对应表（海底、脐、太阳神经丛、心、喉、眉心、顶），'
            '用你写下的主题关键词匹配主导失衡脉轮，再取对侧或次高分作为辅助。'
            '喉轮传统对应青绿，本盘用玉绿/青绿表述。',
        howRead: '主导脉轮是眼下最紧的那一层（安全 / 感受 / 意志 / 心 / 表达 / 看见 / 意义），'
            '辅助脉轮是用来托住它的。水晶放在对应位置当提醒，呼吸是真正每天能做的。'
            '若主题和身体感觉对不上，以身体为准，主题只是入口。',
      ),
    ],
    disclaimer: '脉轮与水晶属近现代身心对应体系，不能替代医疗。本盘不承诺疗效。',
    aiContext: {
      'lead': lead.id,
      'support': support.id,
      'theme': q,
    },
  );
}

int _indexOfChakra(String id) {
  for (var i = 0; i < kChakras.length; i++) {
    if (kChakras[i].id == id) return i;
  }
  return 0;
}

// ===========================================================================
// 10. 茶叶 / 咖啡渣占卜
// ===========================================================================

class TasseoSymbol {
  const TasseoSymbol(this.name, this.aliases, this.plain, this.hint);
  final String name;
  final List<String> aliases;
  final String plain;
  final String hint;
}

/// 36 种传统欧洲茶渣符号。
const List<TasseoSymbol> kTasseoSymbols = [
  TasseoSymbol('山', ['山峰', '高山'], '有目标在远处，要花力气爬', '适合做中长期规划，别指望明天就到顶'),
  TasseoSymbol('桥', ['桥梁'], '两边正在被接上', '有人、有机会在搭线，主动走过去'),
  TasseoSymbol('鸟', ['飞鸟', '雀'], '消息要来', '留意信件、电话、忽然出现的人'),
  TasseoSymbol('钥匙', ['钥'], '能打开一扇一直关着的门', '那把「钥匙」往往是一句真话或一个决定'),
  TasseoSymbol('船', ['舟', '帆'], '出行、离开、货在路上', '事情在移动，不要在岸上干等'),
  TasseoSymbol('月亮', ['月牙', '月'], '情绪与月相周期，夜里更清楚', '适合回想、写信、不适合硬闯'),
  TasseoSymbol('树', ['树木', '林'], '慢慢长，根已经有了', '保养现有关系与技能，比另起炉灶稳'),
  TasseoSymbol('蛇', ['长虫'], '隐秘的智慧或隐秘的危险', '把那条「不对劲」说出来，它就没那么吓人'),
  TasseoSymbol('心', ['红心'], '情感主题走上桌面', '先分清是心动还是习惯'),
  TasseoSymbol('环', ['圈', '圆', '戒指'], '承诺、循环、完成一个圈', '有合约或关系要定下来'),
  TasseoSymbol('十字', ['交叉'], '需要做选择，两条路不能同时走', '停一下，选一条真正能走完的'),
  TasseoSymbol('星', ['星星'], '希望与被看见', '把作品/心意亮出来'),
  TasseoSymbol('房屋', ['房子', '屋'], '家、安全、产业', '先把窝安稳，再谈外面'),
  TasseoSymbol('道路', ['路', '径'], '行程已经铺开', '一步一步走，不要抄近路进沟'),
  TasseoSymbol('水', ['河', '湖', '海'], '情绪与流动', '允许自己哭或休息，堵住会溢'),
  TasseoSymbol('火', ['焰', '烛'], '热情或争吵', '看火在暖你还是在烧你'),
  TasseoSymbol('鱼', ['双鱼'], '钱与机会在水里', '机会是活的，要及时捞'),
  TasseoSymbol('马', ['奔马'], '行动力、出行、助力', '现在适合动身'),
  TasseoSymbol('狗', ['犬'], '忠诚的朋友或助手', '去找那个一直靠谱的人'),
  TasseoSymbol('猫', ['猫咪'], '独立、直觉、夜里的观察者', '少解释，多看'),
  TasseoSymbol('眼', ['眼睛'], '被看见，或你需要看清', '核对事实，别只听一面'),
  TasseoSymbol('手', ['掌'], '帮助或请求', '可以伸手，也可以把手给别人'),
  TasseoSymbol('门', ['门口'], '新空间，但还在门槛', '先站在门口看清楚再进'),
  TasseoSymbol('窗', ['窗户'], '有光进来，但隔着一层', '沟通还隔着玻璃，需要打开'),
  TasseoSymbol('塔', ['高塔'], '结构、权威、也有突然倒塌的可能', '检查你依赖的那座「塔」还稳不稳'),
  TasseoSymbol('王冠', ['皇冠'], '成就、被承认', '把成绩收下，也别被帽子压到'),
  TasseoSymbol('钱币', ['硬币', '圆钱'], '具体的钱或资源', '数清楚再承诺'),
  TasseoSymbol('书', ['本子'], '学习、合约、需要记录的事', '写下来，别只记在脑子里'),
  TasseoSymbol('剑', ['刀'], '切割、边界、真话', '有些关系要剪，有些话要直说'),
  TasseoSymbol('杯', ['酒杯'], '情感被盛出来', '干杯或泼掉，选一个，别一直端着'),
  TasseoSymbol('锚', ['船锚'], '稳定，或被钩住走不了', '问自己：这是安全感还是沉船'),
  TasseoSymbol('伞', ['雨伞'], '保护，也提示可能有「雨」', '提前做一点防备'),
  TasseoSymbol('梯子', ['阶梯'], '一步一级往上', '别想一步登天'),
  TasseoSymbol('钟', ['时钟'], '时机、期限', '看日历，这件事有时间窗'),
  TasseoSymbol('云', ['云朵'], '暂时看不清', '等风吹一下再判断'),
  TasseoSymbol('花', ['花朵'], '好意、邀请、柔软的开始', '接受善意，也给出去'),
];

const List<(String, String, String)> kCupZones = [
  ('杯缘', '近期 1–4 周', '已经快碰到嘴唇的事，最先发生'),
  ('杯壁', '中期 1–3 个月', '还在侧面滑动，需要时间靠近'),
  ('杯底', '深层根源与长远', '沉在底上的，是老习惯或大方向'),
];

List<TasseoSymbol> matchTasseoSymbols(String text) {
  final q = text.trim();
  if (q.isEmpty) return const [];
  final hit = <TasseoSymbol>[];
  for (final s in kTasseoSymbols) {
    if (q.contains(s.name) || s.aliases.any(q.contains)) {
      hit.add(s);
    }
  }
  return hit;
}

ShushuResult tasseography({String? description, int? seed}) {
  final q = (description ?? '').trim();
  var hits = matchTasseoSymbols(q);
  final guided = q.isEmpty;
  if (hits.isEmpty) {
    // 留空：按三区经典意象引导，用种子各抽一个示范符号（起象，不是历法）
    var s = _seedOf(seed ?? (q.isEmpty ? null : q.hashCode));
    final used = <int>{};
    hits = [];
    for (var i = 0; i < 3; i++) {
      s = _lcgNext(s);
      var idx = s % kTasseoSymbols.length;
      while (used.contains(idx)) {
        idx = (idx + 1) % kTasseoSymbols.length;
      }
      used.add(idx);
      hits.add(kTasseoSymbols[idx]);
    }
  }

  final rows = <ShushuRow>[];
  for (var i = 0; i < hits.length && i < 3; i++) {
    final z = kCupZones[i];
    rows.add(ShushuRow(
      '${z.$1}（${z.$2}）',
      '${hits[i].name}：${hits[i].plain}',
      accent: i == 0,
    ));
  }

  return ShushuResult(
    kind: 'tasseography',
    title: '茶叶咖啡渣占卜',
    headline: hits.map((e) => e.name).take(3).join(' · '),
    subtitle: guided ? '三区引导记录（杯缘 / 杯壁 / 杯底）' : q,
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '杯中三区',
        columns: 1,
        rows: rows,
        note: [
          for (var i = 0; i < hits.length && i < 3; i++)
            '${kCupZones[i].$1}：${hits[i].hint}',
        ].join('\n'),
      ),
      ShushuSection(
        title: '综合指引',
        columns: 1,
        rows: [
          ShushuRow(
            '一句话',
            hits.take(3).map((e) => e.plain).join('；'),
            accent: true,
          ),
        ],
      ),
      shushuReadingGuide(
        howCast: '欧洲茶渣 / 咖啡渣占卜看两件事：你看见了什么形状，以及它在杯子的哪一区。'
            '杯缘=近 1–4 周，杯壁=1–3 个月，杯底=更深的根与长远走向。'
            '本盘内置 36 种传统符号。你写下看见的形状就按词匹配；留空则按三区各给一个经典意象，方便你对照杯底去认。',
        howRead: '先认形状（山、桥、鸟、钥匙……各有一口头禅），再看它贴在哪一区——贴得越靠近杯口，越快碰到生活。'
            '许多小渣连在一起要当「一句话」读，不要每个点都单独吓自己。',
      ),
    ],
    disclaimer: '茶渣占卜是欧洲民间意象术，看见什么在很大程度上取决于提问者的眼睛。仅供娱乐与自我观察。',
    aiContext: {
      'symbols': [for (final h in hits.take(3)) h.name],
      'guided': guided,
    },
  );
}
