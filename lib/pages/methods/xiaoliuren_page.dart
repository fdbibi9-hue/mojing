/// 墨荆 · 小六壬（xiaoliuren）独立排盘页 —— v1.7.6「一门一骨架」。
///
/// 卷首样式与排盘工作台由共用骨架绘制，本文件只保留该门入口。
library;

import 'package:flutter/material.dart';

import 'method_chrome.dart';

class XiaoliurenMethodPage extends StatelessWidget {
  const XiaoliurenMethodPage({super.key, this.trial});

  final String? trial;

  @override
  Widget build(BuildContext context) {
    return MjMethodPage(
      id: 'xiaoliuren',
      fallbackName: '小六壬',
      no: 7,
      header: MjMethodHeaderKind.folio,
      trial: trial,
    );
  }
}
