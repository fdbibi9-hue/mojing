/// 十四主星安放。
///
/// 移植自 `iztro@2.6.1/lib/star/majorStar.js`（MIT）。
///
/// 安紫微诸星诀：
/// - 紫微逆去天机星，隔一太阳武曲辰，
/// - 连接天同空二宫，廉贞居处方是真。
///
/// 安天府诸星诀：
/// - 天府顺行有太阴，贪狼而后巨门临，
/// - 随来天相天梁继，七杀空三是破军。
library;

import 'constants.dart';
import 'location.dart';

/// 安十四主星。
///
/// 返回长度为 12 的列表，索引为宫位索引（寅=0），
/// 每个元素是该宫的主星名（可能为空列表）。
List<List<String>> getMajorStars(StartIndex start) {
  final stars = List.generate(12, (_) => <String>[]);

  // 紫微系：自紫微宫起**逆时针**排，空位跳过
  const ziweiGroup = <String?>[
    '紫微', // +0
    '天机', // +1
    null, // +2 空
    '太阳', // +3
    '武曲', // +4
    '天同', // +5
    null, // +6 空
    null, // +7 空
    '廉贞', // +8
  ];
  for (var i = 0; i < ziweiGroup.length; i++) {
    final name = ziweiGroup[i];
    if (name == null) continue;
    stars[fixIndex(start.ziweiIndex - i)].add(name);
  }

  // 天府系：自天府宫起**顺时针**排，空位跳过
  const tianfuGroup = <String?>[
    '天府', // +0
    '太阴', // +1
    '贪狼', // +2
    '巨门', // +3
    '天相', // +4
    '天梁', // +5
    '七杀', // +6
    null, // +7 空
    null, // +8 空
    null, // +9 空
    '破军', // +10
  ];
  for (var i = 0; i < tianfuGroup.length; i++) {
    final name = tianfuGroup[i];
    if (name == null) continue;
    stars[fixIndex(start.tianfuIndex + i)].add(name);
  }

  return stars;
}

/// 十四主星名集合（判断空宫、借星用）。
const Set<String> kMajorStarNames = {
  '紫微', '天机', '太阳', '武曲', '天同', '廉贞',
  '天府', '太阴', '贪狼', '巨门', '天相', '天梁', '七杀', '破军',
};

/// 判断某宫是否空宫（无主星）。
bool isEmptyPalace(List<String> palaceStars) =>
    !palaceStars.any(kMajorStarNames.contains);
