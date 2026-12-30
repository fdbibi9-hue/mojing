/// 墨荆 · 符号与徽相（symbol）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class SymbolMethodPage extends StatelessWidget {
  const SymbolMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'symbol',
      fallbackName: '符号与徽相',
      no: 39,
      header: MjMethodHeaderKind.atlas,
      trial: trial,
    );
  }
}
