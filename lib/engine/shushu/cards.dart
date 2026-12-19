/// 卡牌类：塔罗、雷诺曼。
///
/// 卡牌是"图像 + 关键词 + 牌位"的组合，不涉及历法计算，
/// 所以本地只做**抽牌与牌义骨架**，完整解读交给服务器模型——
/// 这也是网页版的做法（`lib/shushu/cards.ts` 只存牌名与关键词）。
library;

import 'models.dart';

/// 一张塔罗牌的定义
class TarotCard {
  const TarotCard(this.name, this.keywords, {this.arcana = 'minor'});

  final String name;
  final List<String> keywords;

  /// 'major' 大阿卡纳 / 'minor' 小阿卡纳
  final String arcana;
}

/// 大阿卡纳 22 张
const List<TarotCard> kMajorArcana = [
  TarotCard('愚者', ['起点', '冒险', '天真'], arcana: 'major'),
  TarotCard('魔术师', ['创造', '意志', '行动'], arcana: 'major'),
  TarotCard('女祭司', ['直觉', '内省', '秘密'], arcana: 'major'),
  TarotCard('皇后', ['丰饶', '滋养', '母性'], arcana: 'major'),
  TarotCard('皇帝', ['秩序', '权威', '结构'], arcana: 'major'),
  TarotCard('教皇', ['传统', '教导', '信仰'], arcana: 'major'),
  TarotCard('恋人', ['选择', '结合', '价值'], arcana: 'major'),
  TarotCard('战车', ['推进', '意志', '胜利'], arcana: 'major'),
  TarotCard('力量', ['耐心', '温柔的控制', '勇气'], arcana: 'major'),
  TarotCard('隐者', ['独处', '求索', '指引'], arcana: 'major'),
  TarotCard('命运之轮', ['转机', '周期', '时机'], arcana: 'major'),
  TarotCard('正义', ['权衡', '因果', '公正'], arcana: 'major'),
  TarotCard('倒吊人', ['暂停', '换位', '牺牲'], arcana: 'major'),
  TarotCard('死神', ['结束', '蜕变', '断舍'], arcana: 'major'),
  TarotCard('节制', ['调和', '节奏', '中道'], arcana: 'major'),
  TarotCard('恶魔', ['执念', '束缚', '欲望'], arcana: 'major'),
  TarotCard('高塔', ['崩塌', '突变', '真相'], arcana: 'major'),
  TarotCard('星星', ['希望', '疗愈', '远望'], arcana: 'major'),
  TarotCard('月亮', ['迷雾', '潜意识', '不安'], arcana: 'major'),
  TarotCard('太阳', ['明朗', '成就', '生命力'], arcana: 'major'),
  TarotCard('审判', ['觉醒', '召唤', '复盘'], arcana: 'major'),
  TarotCard('世界', ['完成', '整合', '圆满'], arcana: 'major'),
];

/// 小阿卡纳四花色 + 十四阶
const List<String> kSuits = ['权杖', '圣杯', '宝剑', '星币'];
const List<String> kRanks = [
  '一', '二', '三', '四', '五', '六', '七',
  '八', '九', '十', '侍从', '骑士', '王后', '国王',
];

/// 四花色的关键词基调（不是逐张牌义，只用于生成时的语气）
const Map<String, List<String>> kSuitKeywords = {
  '权杖': ['行动', '热情', '事业'],
  '圣杯': ['情感', '关系', '直觉'],
  '宝剑': ['思维', '冲突', '决断'],
  '星币': ['现实', '金钱', '身体'],
};

/// 全 78 张
List<TarotCard> allTarotCards() {
  final out = <TarotCard>[...kMajorArcana];
  for (final suit in kSuits) {
    for (final rank in kRanks) {
      out.add(
        TarotCard(
          '$suit$rank',
          kSuitKeywords[suit] ?? const [],
        ),
      );
    }
  }
  return out;
}

/// 雷诺曼 36 张
const List<String> kLenormand = [
  '骑士', '四叶草', '船', '房屋', '树', '云', '蛇', '棺材', '花束',
  '镰刀', '鞭子', '鸟', '小孩', '狐狸', '熊', '星星', '鹳', '狗',
  '高塔', '花园', '山', '十字路口', '老鼠', '心', '戒指', '书',
  '信', '男人', '女人', '百合', '太阳', '月亮', '钥匙', '鱼',
  '锚', '十字架',
];

/// 牌阵
class Spread {
  const Spread(this.name, this.positions);

  final String name;
  final List<String> positions;
}

/// 常用塔罗牌阵
const List<Spread> kTarotSpreads = [
  Spread('单张', ['指引']),
  Spread('三张', ['过去', '现在', '未来']),
  Spread('五张', ['现状', '阻碍', '根源', '建议', '走向']),
  Spread('凯尔特十字（简）', ['现状', '挑战', '根基', '过去', '目标', '近未来']),
];

/// 抽塔罗
///
/// 用**线性同余**而不是 `Random()`：同样的种子必须给同样的牌，
/// 这样"分享结果"时对方能复现，也便于回归测试。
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
    cards.add(
      DrawnCard(
        name: card.name,
        position: pos,
        reversed: reversed,
        keywords: card.keywords,
      ),
    );
  }

  return ShushuResult(
    kind: 'tarot',
    title: '塔罗',
    headline: '${spread.name} · ${cards.map((c) => c.name).join(' / ')}',
    subtitle: question.isEmpty ? '牌阵 ${spread.positions.length} 张' : question,
    diagram: ShushuDiagram.cards,
    cards: cards,
    sections: [
      ShushuSection(
        title: '牌面',
        columns: 1,
        rows: [
          for (final c in cards)
            ShushuRow(
              c.position,
              '${c.name}${c.reversed ? '（逆位）' : '（正位）'}'
                  '　${c.keywords.join(' · ')}',
              accent: c.position == spread.positions.first,
            ),
        ],
      ),
    ],
    disclaimer: '塔罗取共时性而非因果，牌义随牌阵与问事变化。'
        '本页给牌面与关键词，不代替个人判断。',
    aiContext: {
      'spread': spread.name,
      'question': question,
      'cards': cards.map((c) => c.toJson()).toList(),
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
  for (var i = 0; i < count; i++) {
    var idx = next() % kLenormand.length;
    var guard = 0;
    while (used.contains(idx) && guard < 200) {
      idx = next() % kLenormand.length;
      guard++;
    }
    used.add(idx);
    cards.add(
      DrawnCard(
        name: kLenormand[idx],
        position: '第 ${i + 1} 张',
        reversed: false,
      ),
    );
  }

  return ShushuResult(
    kind: 'lenormand',
    title: '雷诺曼',
    headline: cards.map((c) => c.name).join(' · '),
    subtitle: question.isEmpty ? '$count 张牌' : question,
    diagram: ShushuDiagram.cards,
    cards: cards,
    sections: [
      ShushuSection(
        title: '牌面',
        columns: 1,
        rows: [
          for (final c in cards) ShushuRow(c.position, c.name),
        ],
        note: '雷诺曼重牌与牌的组合义（如「骑士+信」为消息将至），'
            '单张牌义较窄，务必看组合。',
      ),
    ],
    disclaimer: '雷诺曼不作逆位处理（通行口径）。',
    aiContext: {
      'count': count,
      'question': question,
      'cards': cards.map((c) => c.name).toList(),
    },
  );
}
