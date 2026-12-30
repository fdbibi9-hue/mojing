/// 墨荆 · 黄历（huangli）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class HuangliMethodPage extends StatelessWidget {
  const HuangliMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'huangli',
      fallbackName: '黄历',
      no: 12,
      header: MjMethodHeaderKind.folio,
      trial: trial,
    );
  }
}
