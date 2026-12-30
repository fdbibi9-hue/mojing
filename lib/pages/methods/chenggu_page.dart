/// 墨荆 · 袁天罡称骨（chenggu）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class ChengguMethodPage extends StatelessWidget {
  const ChengguMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'chenggu',
      fallbackName: '袁天罡称骨',
      no: 26,
      header: MjMethodHeaderKind.sealRoll,
      trial: trial,
    );
  }
}
