/// 墨荆 · 八字 · 时辰反推（bazi-reverse）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class BaziReverseMethodPage extends StatelessWidget {
  const BaziReverseMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'bazi-reverse',
      fallbackName: '八字 · 时辰反推',
      no: 8,
      header: MjMethodHeaderKind.arcBanner,
      trial: trial,
    );
  }
}
