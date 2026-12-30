/// 卡牌类：塔罗、雷诺曼。
///
/// 本地完整提供抽牌、正逆位、关键词、正逆位核心释义、四元素能量与组合提示，
/// 即使不消耗积分调用 AI 也能让新手一眼看懂牌面；如需深度长文仍可手动点击 AI 解读。
library;

import 'models.dart';

/// 一张塔罗牌的定义
class TarotCard {
  const TarotCard(
    this.name,
    this.keywords, {
    this.arcana = 'minor',
    this.element = '',
    this.upright = '',
    this.reversedMeaning = '',
  });

  final String name;
  final List<String> keywords;

  /// 'major' 大阿卡纳 / 'minor' 小阿卡纳
  final String arcana;

  /// 所属四元素：火 / 水 / 风 / 土
  final String element;

  /// 正位核心释义（大白话）
  final String upright;

  /// 逆位核心释义（大白话）
  final String reversedMeaning;
}

/// 大阿卡纳 22 张（含正逆位核心释义与元素）
const List<TarotCard> kMajorArcana = [
  TarotCard('愚者', ['起点', '冒险', '天真'], arcana: 'major', element: '风',
      upright: '全新开始与轻装上阵，适合迈出第一步，保持好奇心',
      reversedMeaning: '容易冲动或准备不足，先看清脚下风险再出发'),
  TarotCard('魔术师', ['创造', '意志', '行动'], arcana: 'major', element: '风',
      upright: '你手头已具备所需资源，主动出击就能把想法落地',
      reversedMeaning: '精力分散或犹豫不决，警惕空想、华而不实'),
  TarotCard('女祭司', ['直觉', '内省', '秘密'], arcana: 'major', element: '水',
      upright: '答案在安静观察与直觉里，先倾听再做决定',
      reversedMeaning: '内心声音被杂念掩盖，或有些隐情尚未浮出水面'),
  TarotCard('皇后', ['丰饶', '滋养', '母性'], arcana: 'major', element: '土',
      upright: '丰盛、温柔与好孕育，适合照顾自己并让关系/项目自然生长',
      reversedMeaning: '过度操心或忽略自身需求，记得先给自己留出喘息空间'),
  TarotCard('皇帝', ['秩序', '权威', '结构'], arcana: 'major', element: '火',
      upright: '建立规则、稳住节奏、承担责任，适合理性拍板',
      reversedMeaning: '过于强势固执或缺乏边界，需在掌控与变通间找平衡'),
  TarotCard('教皇', ['传统', '教导', '信仰'], arcana: 'major', element: '土',
      upright: '遵循成熟经验、向长辈或专业人士请教，稳扎稳打',
      reversedMeaning: '旧规则已不再适用，可尝试打破常规寻找自己的方式'),
  TarotCard('恋人', ['选择', '结合', '价值'], arcana: 'major', element: '风',
      upright: '真诚契合与重要抉择，顺从内心真实价值观做决定',
      reversedMeaning: '关系或选择出现摇摆、步调不一，先理清自己真正要什么'),
  TarotCard('战车', ['推进', '意志', '胜利'], arcana: 'major', element: '水',
      upright: '目标明确、强势推进，凭专注与自律可突破阻力',
      reversedMeaning: '方向感偏离或用力过猛，先收住缰绳再调整路线'),
  TarotCard('力量', ['耐心', '温柔的控制', '勇气'], arcana: 'major', element: '火',
      upright: '以柔克刚、内在笃定，用耐心与同理心就能化解难题',
      reversedMeaning: '自我怀疑或情绪紧绷，别硬扛，先安抚好自己的情绪'),
  TarotCard('隐者', ['独处', '求索', '指引'], arcana: 'major', element: '土',
      upright: '放慢脚步独处思考，沉淀之后会看清真正的方向',
      reversedMeaning: '过度封闭或逃避交流，适度向信任的人求助会更好'),
  TarotCard('命运之轮', ['转机', '周期', '时机'], arcana: 'major', element: '火',
      upright: '顺势转折与好运窗口开启，抓住眼前变化',
      reversedMeaning: '暂时遇到阻滞或重复循环，别硬碰，静待下一波节拍'),
  TarotCard('正义', ['权衡', '因果', '公正'], arcana: 'major', element: '风',
      upright: '客观理性、赏罚分明，实事求是处理合约与分歧',
      reversedMeaning: '判断有失偏颇或逃避责任，先核对事实再下结论'),
  TarotCard('倒吊人', ['暂停', '换位', '牺牲'], arcana: 'major', element: '水',
      upright: '主动按下暂停键，换个角度看问题反而能打开死结',
      reversedMeaning: '无谓内耗或迟迟不肯放手，该止损时要果断抽身'),
  TarotCard('死神', ['结束', '蜕变', '断舍'], arcana: 'major', element: '水',
      upright: '旧阶段自然落幕，彻底断舍离后将迎来全新篇章',
      reversedMeaning: '抗拒改变、恋旧拖延，越早接受结束越早轻松'),
  TarotCard('节制', ['调和', '节奏', '中道'], arcana: 'major', element: '火',
      upright: '循序渐进、张弛有度，把不同元素融合成舒服的节奏',
      reversedMeaning: '作息或情绪失衡、急于求成，需要重新校准步调'),
  TarotCard('恶魔', ['执念', '束缚', '欲望'], arcana: 'major', element: '土',
      upright: '注意诱惑、过度依赖或不健康的绑定关系',
      reversedMeaning: '开始察觉束缚并准备挣脱，是重获自主权的好时机'),
  TarotCard('高塔', ['崩塌', '突变', '真相'], arcana: 'major', element: '火',
      upright: '突发变动打破脆弱表象，虽有震荡却能看清真相',
      reversedMeaning: '勉强维持摇摇欲坠的局面，主动微调比被动冲击更稳'),
  TarotCard('星星', ['希望', '疗愈', '远望'], arcana: 'major', element: '风',
      upright: '风雨后的清朗与疗愈，保持信心，长期愿景正在靠近',
      reversedMeaning: '一时疲惫失去信心，先从小小的日常确幸里恢复能量'),
  TarotCard('月亮', ['迷雾', '潜意识', '不安'], arcana: 'major', element: '水',
      upright: '信息尚不透明、情绪易起伏，别在迷雾中仓促做大决定',
      reversedMeaning: '迷雾渐散、误会开始澄清，不安情绪正在回落'),
  TarotCard('太阳', ['明朗', '成就', '生命力'], arcana: 'major', element: '火',
      upright: '阳光明朗、喜讯与成果显现，大胆展示你的热情与才华',
      reversedMeaning: '光芒暂时被小事遮挡，放低完美主义仍能收获好结果'),
  TarotCard('审判', ['觉醒', '召唤', '复盘'], arcana: 'major', element: '火',
      upright: '重要复盘与自我觉醒，过去积累将给出清晰回应',
      reversedMeaning: '过度自责或忽略内心召唤，先宽容自己再重新出发'),
  TarotCard('世界', ['完成', '整合', '圆满'], arcana: 'major', element: '土',
      upright: '阶段性圆满收官，经验整合完毕，准备迈向更高舞台',
      reversedMeaning: '离收尾只差最后一步，补齐收口细节即可圆满'),
];

/// 小阿卡纳四花色 + 十四阶
const List<String> kSuits = ['权杖', '圣杯', '宝剑', '星币'];
const List<String> kRanks = [
  '一', '二', '三', '四', '五', '六', '七',
  '八', '九', '十', '侍从', '骑士', '王后', '国王',
];

const Map<String, String> kSuitElement = {
  '权杖': '火',
  '圣杯': '水',
  '宝剑': '风',
  '星币': '土',
};

/// 四花色的关键词基调
const Map<String, List<String>> kSuitKeywords = {
  '权杖': ['行动', '热情', '事业'],
  '圣杯': ['情感', '关系', '直觉'],
  '宝剑': ['思维', '冲突', '决断'],
  '星币': ['现实', '金钱', '身体'],
};

const Map<String, String> kRankUpright = {
  '一': '崭新起点与纯粹机遇',
  '二': '权衡选择、合作与初步规划',
  '三': '向外拓展、协作见效与成长',
  '四': '稳固阶段、休整与守成',
  '五': '小摩擦或竞争考验，需要调整心态',
  '六': '顺畅推进、收获认可或良性互动',
  '七': '需要坚持立场与策略应对',
  '八': '专注深耕、提速或突破瓶颈',
  '九': '接近成果、经验积累与独立自信',
  '十': '周期集大成，也提醒注意承载上限',
  '侍从': '新消息、好奇心与学习尝试',
  '骑士': '快速行动、奔赴目标的执行力',
  '王后': '成熟包容、以柔和智慧掌控局面',
  '国王': '稳健统筹、具备实力与话语权',
};

const Map<String, String> kRankReversed = {
  '一': '启动偏慢或时机未熟，先蓄力准备',
  '二': '犹豫拖延或沟通不畅，需尽早理清',
  '三': '合作节奏未对齐，建议重新分工',
  '四': '过于保守或陷入停滞，需要适度松动',
  '五': '冲突逐渐缓和，或选择避开无谓争执',
  '六': '进展略慢或期待落差，放平心态稳步走',
  '七': '感到疲惫想放弃，先守住核心重点',
  '八': '节奏受阻或重复打转，换个方法效率更高',
  '九': '防备心偏重或略感焦虑，允许自己放松',
  '十': '压力超载，学会分担与做减法',
  '侍从': '想法较多但落地不足，专注做好一件事',
  '骑士': '急躁冒进或停滞观望，控制好节奏',
  '王后': '情绪敏感或过度付出，先照顾好自己',
  '国王': '过于固执或掌控欲偏强，多听不同意见',
};

/// 全 78 张
List<TarotCard> allTarotCards() {
  final out = <TarotCard>[...kMajorArcana];
  for (final suit in kSuits) {
    final el = kSuitElement[suit] ?? '';
    final kws = kSuitKeywords[suit] ?? const [];
    final domain = kws.join('/');
    for (final rank in kRanks) {
      out.add(
        TarotCard(
          '$suit$rank',
          kws,
          element: el,
          upright: '【$domain】${kRankUpright[rank] ?? '稳步推进'}',
          reversedMeaning: '【$domain】${kRankReversed[rank] ?? '先放缓节奏复盘'}',
        ),
      );
    }
  }
  return out;
}

/// 雷诺曼 36 张（名称 + 关键词 + 吉凶属性）
const List<String> kLenormand = [
  '骑士', '四叶草', '船', '房屋', '树', '云', '蛇', '棺材', '花束',
  '镰刀', '鞭子', '鸟', '小孩', '狐狸', '熊', '星星', '鹳', '狗',
  '高塔', '花园', '山', '十字路口', '老鼠', '心', '戒指', '书',
  '信', '男人', '女人', '百合', '太阳', '月亮', '钥匙', '鱼',
  '锚', '十字架',
];

const Map<String, ({String tone, String meaning})> kLenormandMeta = {
  '骑士': (tone: '吉', meaning: '好消息、访客、快速推进与新动态'),
  '四叶草': (tone: '吉', meaning: '小确幸、意外好运、短暂轻松窗口'),
  '船': (tone: '中性', meaning: '远行、变动、跨界发展与贸易往来'),
  '房屋': (tone: '吉', meaning: '家庭、稳定根基、安全感与房产事务'),
  '树': (tone: '中性', meaning: '健康、长期扎根、缓慢稳健的成长'),
  '云': (tone: '警示', meaning: '暂时迷雾、误解或犹豫，待拨云见日'),
  '蛇': (tone: '警示', meaning: '绕弯路、竞争或复杂人际，宜多留心眼'),
  '棺材': (tone: '警示', meaning: '阶段结束、休息重启，旧事告一段落'),
  '花束': (tone: '吉', meaning: '礼物、赞美、愉快邀约与和谐氛围'),
  '镰刀': (tone: '警示', meaning: '果断切割、突发决定或快速收割'),
  '鞭子': (tone: '警示', meaning: '反复沟通、争论或高强度重复投入'),
  '鸟': (tone: '中性', meaning: '聊天、社交消息、些许牵挂或双人对话'),
  '小孩': (tone: '吉', meaning: '新开始、纯真好奇、小项目或年轻气息'),
  '狐狸': (tone: '警示', meaning: '职场谋略、机警防备，注意核实动机'),
  '熊': (tone: '吉', meaning: '实力、财务保障、主管或可靠靠山'),
  '星星': (tone: '吉', meaning: '希望、清晰愿景、口碑与灵感指引'),
  '鹳': (tone: '吉', meaning: '迁徙改善、升级焕新与良性转变'),
  '狗': (tone: '吉', meaning: '忠实朋友、信任同伴与长久支持'),
  '高塔': (tone: '中性', meaning: '机构平台、独立边界或长远规划'),
  '花园': (tone: '吉', meaning: '公开场合、聚会社交与人脉拓展'),
  '山': (tone: '警示', meaning: '现实阻力、延迟考验，宜耐心绕行'),
  '十字路口': (tone: '中性', meaning: '面临选项与分岔口，需要主动抉择'),
  '老鼠': (tone: '警示', meaning: '琐碎消耗、焦虑或细节流失，及时止损'),
  '心': (tone: '吉', meaning: '爱意、热忱投入与温暖的情感连结'),
  '戒指': (tone: '吉', meaning: '承诺、合约达成、稳定关系与循环'),
  '书': (tone: '中性', meaning: '知识学习、尚未公开的信息或专业深研'),
  '信': (tone: '中性', meaning: '书面通知、邮件文档与正式消息'),
  '男人': (tone: '中性', meaning: '重要男性人物、问事者本人或阳刚行动力'),
  '女人': (tone: '中性', meaning: '重要女性人物、问事者本人或阴柔感受力'),
  '百合': (tone: '吉', meaning: '成熟安宁、长辈贵人与长久和谐'),
  '太阳': (tone: '吉', meaning: '大吉明朗、成功喜悦与充沛能量'),
  '月亮': (tone: '吉', meaning: '声誉认可、直觉创意与浪漫情感'),
  '钥匙': (tone: '吉', meaning: '关键解法、破局契机与必然打开的门'),
  '鱼': (tone: '吉', meaning: '现金流、丰沛资源与商业机会'),
  '锚': (tone: '吉', meaning: '稳定落地、长期目标与安心坚持'),
  '十字架': (tone: '警示', meaning: '重要责任、考验课题，挺过即成长'),
};

/// 牌阵
class Spread {
  const Spread(this.name, this.positions);

  final String name;
  final List<String> positions;
}

/// 常用塔罗牌阵（覆盖日常指引、时间线、情感与抉择）
const List<Spread> kTarotSpreads = [
  Spread('单张', ['今日指引']),
  Spread('三张', ['过去', '现在', '未来']),
  Spread('爱情关系', ['你的想法', '对方想法', '关系走向']),
  Spread('二选一', ['方案 A 走向', '方案 B 走向', '核心建议']),
  Spread('五张', ['现状', '阻碍', '根源', '建议', '走向']),
  Spread('凯尔特十字（简）', ['现状', '挑战', '根基', '过去', '目标', '近未来']),
];

/// 抽塔罗
ShushuResult drawTarot({
  required Spread spread,
  required int seed,
  String question = '',
}) {
  final deck = allTarotCards();
  var s = seed.abs() % 2147483647;
  if (s == 0) s = 12345;

  int next() {
    s = (s * 1103515245 + 12345) & 0x7FFFFFFF;
    return s;
  }

  final used = <int>{};
  final cards = <DrawnCard>[];
  final pickedMeta = <(DrawnCard, TarotCard)>[];
  final elCount = <String, int>{'火': 0, '水': 0, '风': 0, '土': 0};
  var majorCount = 0;

  for (final pos in spread.positions) {
    var idx = next() % deck.length;
    var guard = 0;
    while (used.contains(idx) && guard < 200) {
      idx = next() % deck.length;
      guard++;
    }
    used.add(idx);
    final card = deck[idx];
    final reversed = next() % 2 == 0;
    final drawn = DrawnCard(
      name: card.name,
      position: pos,
      reversed: reversed,
      keywords: card.keywords,
    );
    cards.add(drawn);
    pickedMeta.add((drawn, card));
    if (card.arcana == 'major') majorCount++;
    if (elCount.containsKey(card.element)) {
      elCount[card.element] = elCount[card.element]! + 1;
    }
  }

  final dominantEl = elCount.entries.reduce((a, b) => a.value >= b.value ? a : b);
  final elSummary =
      '火 ${elCount['火']} · 水 ${elCount['水']} · 风 ${elCount['风']} · 土 ${elCount['土']}（大阿卡纳 $majorCount 张）';
  final elHint = switch (dominantEl.key) {
    '火' => '火元素偏旺：重行动力与热情推进，适合主动表态与推进计划。',
    '水' => '水元素偏旺：重情感体验与直觉感受，多倾听内心与关系氛围。',
    '风' => '风元素偏旺：重沟通、理性判断与信息梳理，适合先想透再做决定。',
    _ => '土元素偏旺：重现实落地、财务与日常节奏，脚踏实地最容易见效。',
  };

  return ShushuResult(
    kind: 'tarot',
    title: '塔罗',
    headline: '${spread.name} · ${cards.map((c) => c.name).join(' / ')}',
    subtitle: question.isEmpty ? '牌阵 ${spread.positions.length} 张 · 含正逆位释义' : question,
    diagram: ShushuDiagram.cards,
    cards: cards,
    sections: [
      ShushuSection(
        title: '牌面与正逆位释义',
        columns: 1,
        rows: [
          for (final pair in pickedMeta)
            ShushuRow(
              '${pair.$1.position} · ${pair.$1.name}${pair.$1.reversed ? '（逆位）' : '（正位）'}',
              '${pair.$1.reversed ? pair.$2.reversedMeaning : pair.$2.upright}（关键词：${pair.$1.keywords.join(' · ')}）',
              accent: pair.$1.position == spread.positions.first,
            ),
        ],
      ),
      ShushuSection(
        title: '四元素能量速览',
        columns: 1,
        rows: [
          ShushuRow('元素分布', elSummary),
          ShushuRow('整体基调', elHint),
        ],
        note: '大阿卡纳占比越高，往往代表这件事处于较关键的转折或主题节点。',
      ),
    ],
    disclaimer: '塔罗取共时性而非因果，本页已给出本地正逆位与元素解读；如需结合你的具体问题深度展开，可点下方按钮手动开启 AI 解读。',
    aiContext: {
      'spread': spread.name,
      'question': question,
      'elements': elCount,
      'majorCount': majorCount,
      'cards': [
        for (final pair in pickedMeta)
          {
            ...pair.$1.toJson(),
            'element': pair.$2.element,
            'meaning': pair.$1.reversed
                ? pair.$2.reversedMeaning
                : pair.$2.upright,
          },
      ],
    },
  );
}

/// 抽雷诺曼
ShushuResult drawLenormand({
  required int count,
  required int seed,
  String question = '',
}) {
  if (count < 1 || count > 9) {
    throw ShushuException('雷诺曼抽牌数量须 1–9，收到 $count');
  }
  var s = seed.abs() % 2147483647;
  if (s == 0) s = 6789;
  int next() {
    s = (s * 48271) % 2147483647;
    return s;
  }

  final used = <int>{};
  final cards = <DrawnCard>[];
  var goodCount = 0;
  var warnCount = 0;

  for (var i = 0; i < count; i++) {
    var idx = next() % kLenormand.length;
    var guard = 0;
    while (used.contains(idx) && guard < 200) {
      idx = next() % kLenormand.length;
      guard++;
    }
    used.add(idx);
    final name = kLenormand[idx];
    final meta = kLenormandMeta[name];
    if (meta?.tone == '吉') goodCount++;
    if (meta?.tone == '警示') warnCount++;
    cards.add(
      DrawnCard(
        name: name,
        position: '第 ${i + 1} 张',
        reversed: false,
        keywords: meta == null ? const [] : [meta.tone],
      ),
    );
  }

  final pairHints = <ShushuRow>[];
  for (var i = 0; i + 1 < cards.length; i++) {
    final a = cards[i].name;
    final b = cards[i + 1].name;
    final ma = kLenormandMeta[a]?.meaning ?? a;
    final mb = kLenormandMeta[b]?.meaning ?? b;
    pairHints.add(
      ShushuRow('$a + $b', '前牌「$ma」引出后牌「$mb」'),
    );
  }

  return ShushuResult(
    kind: 'lenormand',
    title: '雷诺曼',
    headline: cards.map((c) => c.name).join(' · '),
    subtitle: question.isEmpty ? '$count 张牌 · 吉牌 $goodCount / 警示 $warnCount' : question,
    diagram: ShushuDiagram.cards,
    cards: cards,
    sections: [
      ShushuSection(
        title: '单牌释义与吉凶',
        columns: 1,
        rows: [
          for (final c in cards)
            ShushuRow(
              '${c.position} · ${c.name}（${kLenormandMeta[c.name]?.tone ?? '中性'}）',
              kLenormandMeta[c.name]?.meaning ?? '结合相邻牌面解读',
              accent: kLenormandMeta[c.name]?.tone == '吉',
            ),
        ],
      ),
      if (pairHints.isNotEmpty)
        ShushuSection(
          title: '相邻组合读法',
          columns: 1,
          rows: pairHints,
          note: '雷诺曼重相邻两张牌串句解读（前牌定主题，后牌定结果或修饰）。',
        ),
    ],
    disclaimer: '雷诺曼通行口径不作逆位处理；本页已提供单牌释义与相邻组合指引。',
    aiContext: {
      'count': count,
      'question': question,
      'cards': [
        for (final c in cards)
          {
            'name': c.name,
            'tone': kLenormandMeta[c.name]?.tone ?? '中性',
            'meaning': kLenormandMeta[c.name]?.meaning ?? '',
          },
      ],
    },
  );
}
