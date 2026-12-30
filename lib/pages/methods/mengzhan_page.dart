/// 墨荆 · 梦占（mengzhan）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class MengzhanMethodPage extends StatelessWidget {
  const MengzhanMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'mengzhan',
      fallbackName: '梦占',
      no: 35,
      header: MjMethodHeaderKind.tablet,
      trial: trial,
    );
  }
}
