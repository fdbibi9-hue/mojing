/// 墨荆 · 西方面相 · 颅相（west-face）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class WestFaceMethodPage extends StatelessWidget {
  const WestFaceMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'west-face',
      fallbackName: '西方面相 · 颅相',
      no: 38,
      header: MjMethodHeaderKind.arcBanner,
      trial: trial,
    );
  }
}
