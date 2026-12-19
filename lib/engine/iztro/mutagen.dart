/// 四化：生年四化与宫干自化。
///
/// 依据 `iztro@2.6.1/lib/data/heavenlyStems.js` 的 `mutagen` 字段
/// （顺序固定为【禄、权、科、忌】）：
///
/// - 甲：【廉，破，武，阳】　乙：【机，梁，紫，月】
/// - 丙：【同，机，昌，廉】　丁：【阴，同，机，巨】
/// - 戊：【贪，月，弼，机】　己：【武，贪，梁，曲】
/// - 庚：【阳，武，阴，同】　辛：【巨，日，曲，昌】
/// - 壬：【梁，紫，左，武】　癸：【破，巨，阴，贪】
///
/// 宫干自化是倪师体系的核心判断依据：本宫天干所化之星**又落在本宫**，
/// 即为自化——禄出、忌入的判断全建立在这张表上，不能省。
library;

import '../types.dart';
import 'constants.dart';

/// 十天干四化表，索引 = 年干/宫干，值 = [禄, 权, 科, 忌] 星名。
const List<List<String>> kMutagenTable = [
  ['廉贞', '破军', '武曲', '太阳'], // 甲
  ['天机', '天梁', '紫微', '太阴'], // 乙
  ['天同', '天机', '文昌', '廉贞'], // 丙
  ['太阴', '天同', '天机', '巨门'], // 丁
  ['贪狼', '太阴', '右弼', '天机'], // 戊
  ['武曲', '贪狼', '天梁', '文曲'], // 己
  ['太阳', '武曲', '太阴', '天同'], // 庚
  ['巨门', '太阳', '文曲', '文昌'], // 辛
  ['天梁', '紫微', '左辅', '武曲'], // 壬
  ['破军', '巨门', '太阴', '贪狼'], // 癸
];

/// 取某天干的四化，返回 `{星名: 化}`。
///
/// 注意：同一颗星在同一个天干下只会化一次，所以用 Map 不会丢信息。
Map<String, SiHua> mutagenOfStem(int stemIndex) {
  final row = kMutagenTable[fixIndex(stemIndex, 10)];
  return {
    row[0]: SiHua.lu,
    row[1]: SiHua.quan,
    row[2]: SiHua.ke,
    row[3]: SiHua.ji,
  };
}

/// 生年四化：某颗星因出生年干而化的状态。
SiHua? natalSiHuaOf(int yearStemIndex, String starName) =>
    mutagenOfStem(yearStemIndex)[starName];

/// 判断某宫是否存在宫干自化。
///
/// 规则：用**本宫天干**去化，若所化之星的落宫正好是本宫，则该星自化。
///
/// [starsInPalace] 是本宫实际落入的星名（含主星与辅星）；
/// 之所以用"落入"判断而不是查表，是因为自化必须是"化出又落回"，
/// 只看天干会漏掉"星不在本宫"的普通四化。
List<SelfSihuaMark> selfSihuaOf({
  required int palaceStem,
  required List<String> starsInPalace,
}) {
  final table = mutagenOfStem(palaceStem);
  final out = <SelfSihuaMark>[];
  for (final entry in table.entries) {
    if (starsInPalace.contains(entry.key)) {
      out.add(SelfSihuaMark(siHua: entry.value, starName: entry.key));
    }
  }
  // 固定顺序：禄 → 权 → 科 → 忌，展示时不跳来跳去
  out.sort((a, b) => a.siHua.index.compareTo(b.siHua.index));
  return out;
}

/// 把生年四化写回到星上。
///
/// 输入是"每宫的星名列表"，输出是同样的结构但附带四化标记，
/// 避免在组装命盘时反复查表。
Map<int, Map<String, SiHua>> natalMutagenByPalace({
  required int yearStemIndex,
  required Map<int, List<String>> starsByPalace,
}) {
  final table = mutagenOfStem(yearStemIndex);
  final out = <int, Map<String, SiHua>>{};
  for (final entry in starsByPalace.entries) {
    final hits = <String, SiHua>{};
    for (final star in entry.value) {
      final hua = table[star];
      if (hua != null) hits[star] = hua;
    }
    if (hits.isNotEmpty) out[entry.key] = hits;
  }
  return out;
}

/// 四化的吉凶倾向（仅用于展示层排序与配色，不参与排盘计算）。
///
/// 禄权科为吉、忌为凶是通行口径；具体到某宫某星还得看组合，
/// 这里只给一个**显示优先级**，不承担判断职责。
int siHuaDisplayRank(SiHua h) => switch (h) {
      SiHua.lu => 0,
      SiHua.quan => 1,
      SiHua.ke => 2,
      SiHua.ji => 3,
    };
