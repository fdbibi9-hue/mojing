/// 墨荆 · 八宅（bazhai）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class BazhaiMethodPage extends StatelessWidget {
  const BazhaiMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'bazhai',
      fallbackName: '八宅',
      no: 16,
      header: MjMethodHeaderKind.sealRoll,
      trial: trial,
    );
  }
}
