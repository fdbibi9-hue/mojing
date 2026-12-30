/// 墨荆 · 西洋占星（astrology）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class AstrologyMethodPage extends StatelessWidget {
  const AstrologyMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'astrology',
      fallbackName: '西洋占星',
      no: 9,
      header: MjMethodHeaderKind.atlas,
      trial: trial,
    );
  }
}
