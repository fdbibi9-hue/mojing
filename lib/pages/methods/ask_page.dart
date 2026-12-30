/// 墨荆 · 问事解读（ask）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class AskMethodPage extends StatelessWidget {
  const AskMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'ask',
      fallbackName: '问事解读',
      no: 30,
      header: MjMethodHeaderKind.tablet,
      trial: trial,
    );
  }
}
