/// 墨荆 · 灵签（lingqian）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class LingqianMethodPage extends StatelessWidget {
  const LingqianMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'lingqian',
      fallbackName: '灵签',
      no: 21,
      header: MjMethodHeaderKind.sealRoll,
      trial: trial,
    );
  }
}
