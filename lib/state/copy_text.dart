/// 复制文本统一清理（v2.7.4）。
///
/// 中文模式下把模板里残留的英文标识统一改成中文（如 TOP3 / K 线 / 梵文宿名等），
/// 避免用户复制出去后夹着英文。English 模式保持原文，便于对照。
library;

import 'package:flutter/services.dart';

import 'l10n.dart';

const Map<String, String> _zhReplacements = <String, String>{
  'LIFE K-LINE': '人生走势线',
  'TOP3': '前三名',
  'TOP 3': '前三名',
  'OHLC': '开高低收',
  'K 线': '走势线',
  'K线': '走势线',
  'Vimshottari': '星宿大运',
  'Lahiri': '拉希里',
  'Ashwini': '阿湿毗尼',
  'Bharani': '婆罗尼',
  'Krittika': '迦利底迦',
  'Rohini': '罗希尼',
  'Mrigashira': '弥羯尸罗',
  'Ardra': '阿陀罗',
  'Punarvasu': '布那婆苏',
  'Pushya': '布湿耶',
  'Ashlesha': '阿湿离沙',
  'Magha': '摩伽',
  'Purva Phalguni': '布婆帕勒固尼',
  'Uttara Phalguni': '乌多罗帕勒固尼',
  'Hasta': '哈斯塔',
  'Chitra': '质多罗',
  'Swati': '斯婆提',
  'Vishakha': '毗舍佉',
  'Anuradha': '阿奴罗陀',
  'Jyeshtha': '逝瑟吒',
  'Mula': '穆罗',
  'Purva Ashadha': '布婆阿沙陀',
  'Uttara Ashadha': '乌多罗阿沙陀',
  'Shravana': '室罗婆那',
  'Dhanishta': '陀尼什陀',
  'Shatabhisha': '室多毗舍',
  'Purva Bhadrapada': '布婆帕陀罗',
  'Uttara Bhadrapada': '乌多罗帕陀罗',
  'Revati': '哩婆底',
  'Mesha': '白羊',
  'Vrishabha': '金牛',
  'Mithuna': '双子',
  'Karka': '巨蟹',
  'Simha': '狮子',
  'Kanya': '处女',
  'Tula': '天秤',
  'Vrischika': '天蝎',
  'Dhanu': '人马',
  'Makara': '摩羯',
  'Kumbha': '水瓶',
  'Meena': '双鱼',
};

/// 将复制文本统一为中文版本。
String localizeCopyText(String raw) {
  if (L10n.isEn) return raw;
  var out = raw;
  // 长词优先，避免短词先替换造成残留。
  final keys = _zhReplacements.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final k in keys) {
    out = out.replaceAll(k, _zhReplacements[k]!);
  }
  // 形如「[Ashwini]」的残留英文括号直接去掉。
  out = out.replaceAll(RegExp(r'\[[A-Za-z][A-Za-z0-9 .-]{1,24}\]'), '');
  return out;
}

/// 所有复制入口统一走这里：先本地化，再写入剪贴板。
Future<void> copyToClipboard(String raw) async {
  await Clipboard.setData(ClipboardData(text: localizeCopyText(raw)));
}
