/// 墨荆 · 皇极经世（huangji）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class HuangjiMethodPage extends StatelessWidget {
  const HuangjiMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'huangji',
      fallbackName: '皇极经世',
      no: 13,
      header: MjMethodHeaderKind.arcBanner,
      trial: trial,
    );
  }
}
