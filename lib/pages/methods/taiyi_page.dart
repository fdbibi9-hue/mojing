/// 墨荆 · 太乙神数（taiyi）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class TaiyiMethodPage extends StatelessWidget {
  const TaiyiMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'taiyi',
      fallbackName: '太乙神数',
      no: 5,
      header: MjMethodHeaderKind.tablet,
      trial: trial,
    );
  }
}
