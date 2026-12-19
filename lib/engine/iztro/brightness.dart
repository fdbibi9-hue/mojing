/// 十四主星亮度表。
///
/// 抄录自 `iztro@2.6.1/lib/data/stars.js`（MIT）的 `brightness` 字段。
///
/// **索引是宫位索引（寅=0）**，不是地支索引（子=0）——这点极易搞错。
/// 验证：紫微在午为「庙」，本表 `紫微[4]`（寅卯辰巳午 → 4=午）= miao ✓
///
/// iztro 中文只出 7 档：庙 / 旺 / 得 / 利 / 平 / 不 / 陷。
/// 本项目 `StarBrightness` 枚举里的「闲」与「地」保留定义但不产出，
/// 以免与 iztro 对拍时出现无对应值的字段。
library;

import '../types.dart';

/// 亮度 key → 中文档位
const Map<String, StarBrightness> _kBrightnessKeys = {
  'miao': StarBrightness.miao,
  'wang': StarBrightness.wang,
  'de': StarBrightness.de,
  'li': StarBrightness.li,
  'ping': StarBrightness.ping,
  'bu': StarBrightness.bu,
  'xian': StarBrightness.xian2, // iztro 的 xian = 陷
};

/// 十四主星亮度，索引 = 宫位索引（寅=0，顺行至丑=11）
const Map<String, List<String>> _kMajorBrightness = {
  '紫微': ['wang', 'wang', 'de', 'wang', 'miao', 'miao', 'wang', 'wang', 'de', 'wang', 'ping', 'miao'],
  '天机': ['de', 'wang', 'li', 'ping', 'miao', 'xian', 'de', 'wang', 'li', 'ping', 'miao', 'xian'],
  '太阳': ['wang', 'miao', 'wang', 'wang', 'wang', 'de', 'de', 'ping', 'bu', 'xian', 'xian', 'bu'],
  '武曲': ['de', 'li', 'miao', 'ping', 'wang', 'miao', 'de', 'li', 'miao', 'ping', 'wang', 'miao'],
  '天同': ['li', 'ping', 'ping', 'miao', 'xian', 'bu', 'wang', 'ping', 'ping', 'miao', 'wang', 'bu'],
  '廉贞': ['miao', 'ping', 'li', 'xian', 'ping', 'li', 'miao', 'ping', 'li', 'xian', 'ping', 'li'],
  '天府': ['miao', 'de', 'miao', 'de', 'wang', 'miao', 'de', 'wang', 'miao', 'de', 'miao', 'miao'],
  '太阴': ['wang', 'xian', 'xian', 'xian', 'bu', 'bu', 'li', 'wang', 'wang', 'miao', 'miao', 'miao'],
  '贪狼': ['ping', 'li', 'miao', 'xian', 'wang', 'miao', 'ping', 'li', 'miao', 'xian', 'wang', 'miao'],
  '巨门': ['miao', 'miao', 'xian', 'wang', 'wang', 'bu', 'miao', 'miao', 'xian', 'wang', 'wang', 'bu'],
  '天相': ['miao', 'xian', 'de', 'de', 'miao', 'de', 'miao', 'xian', 'de', 'de', 'miao', 'miao'],
  '天梁': ['miao', 'miao', 'miao', 'xian', 'miao', 'wang', 'xian', 'de', 'miao', 'xian', 'miao', 'wang'],
  '七杀': ['miao', 'wang', 'miao', 'ping', 'wang', 'miao', 'miao', 'wang', 'miao', 'ping', 'wang', 'miao'],
  '破军': ['de', 'xian', 'wang', 'ping', 'miao', 'wang', 'de', 'xian', 'wang', 'ping', 'miao', 'wang'],
};

/// 取某主星在某宫位的亮度。
///
/// [palaceIndex] 为宫位索引（寅=0）。
StarBrightness? brightnessOf(String star, int palaceIndex) {
  final row = _kMajorBrightness[star];
  if (row == null) return null;
  final key = row[palaceIndex % 12];
  return _kBrightnessKeys[key];
}

/// 粗粒度亮度（算法判断用）：庙旺得 → bright；利平 → normal；不陷 → dim。
String? coarseBrightnessOf(String star, int palaceIndex) {
  final b = brightnessOf(star, palaceIndex);
  if (b == null) return null;
  switch (b) {
    case StarBrightness.miao:
    case StarBrightness.wang:
    case StarBrightness.de:
      return 'bright';
    case StarBrightness.li:
    case StarBrightness.ping:
      return 'normal';
    default:
      return 'dim';
  }
}
