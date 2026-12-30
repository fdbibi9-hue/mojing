/// 墨荆 · 奇门遁甲（qimen）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class QimenMethodPage extends StatelessWidget {
  const QimenMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'qimen',
      fallbackName: '奇门遁甲',
      no: 3,
      header: MjMethodHeaderKind.arcBanner,
      trial: trial,
    );
  }
}
