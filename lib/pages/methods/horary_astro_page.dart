/// 墨荆 · 卜卦占星（horary-astro）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class HoraryAstroMethodPage extends StatelessWidget {
  const HoraryAstroMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'horary-astro',
      fallbackName: '卜卦占星',
      no: 42,
      header: MjMethodHeaderKind.folio,
      trial: trial,
    );
  }
}
