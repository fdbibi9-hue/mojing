/// 墨荆 · 烛占 · 烟占 · 蜡占（candle）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class CandleMethodPage extends StatelessWidget {
  const CandleMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'candle',
      fallbackName: '烛占 · 烟占 · 蜡占',
      no: 44,
      header: MjMethodHeaderKind.atlas,
      trial: trial,
    );
  }
}
