/// 墨荆 · 水晶宝石相法（crystal）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class CrystalMethodPage extends StatelessWidget {
  const CrystalMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'crystal',
      fallbackName: '水晶宝石相法',
      no: 40,
      header: MjMethodHeaderKind.tablet,
      trial: trial,
    );
  }
}
