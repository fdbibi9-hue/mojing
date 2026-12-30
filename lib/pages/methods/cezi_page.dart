/// 墨荆 · 测字拆字（cezi）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class CeziMethodPage extends StatelessWidget {
  const CeziMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'cezi',
      fallbackName: '测字拆字',
      no: 34,
      header: MjMethodHeaderKind.atlas,
      trial: trial,
    );
  }
}
