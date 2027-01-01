/// 全应用 UI 基础导出：隐藏 Flutter 原生 Text / SelectableText，
/// 换成在英文模式下自动查词典的包装组件，保证所有页面的文本都能统一翻译。
library;

import 'package:flutter/material.dart' as m;
import 'package:flutter/widgets.dart' show StatelessWidget, BuildContext, Widget;

import 'state/l10n.dart';

export 'package:flutter/material.dart' hide Text, SelectableText;

class Text extends StatelessWidget {
  const Text(
    this.data, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
  }) : textSpan = null;

  const Text.rich(
    m.InlineSpan this.textSpan, {
    super.key,
    this.style,
    this.strutStyle,
    this.textAlign,
    this.textDirection,
    this.locale,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
    this.semanticsIdentifier,
    this.textWidthBasis,
    this.textHeightBehavior,
  }) : data = null;

  final String? data;
  final m.InlineSpan? textSpan;
  final m.TextStyle? style;
  final m.StrutStyle? strutStyle;
  final m.TextAlign? textAlign;
  final m.TextDirection? textDirection;
  final m.Locale? locale;
  final bool? softWrap;
  final m.TextOverflow? overflow;
  final m.TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;
  final String? semanticsIdentifier;
  final m.TextWidthBasis? textWidthBasis;
  final m.TextHeightBehavior? textHeightBehavior;

  @override
  Widget build(BuildContext context) {
    final span = textSpan;
    if (span != null) {
      return m.Text.rich(
        translateInlineSpan(span),
        style: style,
        strutStyle: strutStyle,
        textAlign: textAlign,
        textDirection: textDirection,
        locale: locale,
        softWrap: softWrap,
        overflow: overflow,
        textScaler: textScaler,
        maxLines: maxLines,
        semanticsLabel: semanticsLabel == null ? null : L10n.tr(semanticsLabel!),
        semanticsIdentifier: semanticsIdentifier,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
      );
    }
    final raw = data ?? '';
    return m.Text(
      L10n.tr(raw),
      style: style,
      strutStyle: strutStyle,
      textAlign: textAlign,
      textDirection: textDirection,
      locale: locale,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel == null ? null : L10n.tr(semanticsLabel!),
      semanticsIdentifier: semanticsIdentifier,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
    );
  }
}

/// 可选择的正文包装：英文模式下同样自动翻译，保留选中复制能力。
class SelectableText extends StatelessWidget {
  const SelectableText(
    String this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.textWidthBasis,
    this.textHeightBehavior,
  }) : textSpan = null;

  const SelectableText.rich(
    m.TextSpan this.textSpan, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.textWidthBasis,
    this.textHeightBehavior,
  }) : data = null;

  final String? data;
  final m.TextSpan? textSpan;
  final m.TextStyle? style;
  final m.TextAlign? textAlign;
  final int? maxLines;
  final m.TextWidthBasis? textWidthBasis;
  final m.TextHeightBehavior? textHeightBehavior;

  @override
  Widget build(BuildContext context) {
    final span = textSpan;
    if (span != null) {
      return m.SelectableText.rich(
        translateInlineSpan(span) as m.TextSpan,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        textWidthBasis: textWidthBasis,
        textHeightBehavior: textHeightBehavior,
      );
    }
    return m.SelectableText(
      L10n.tr(data ?? ''),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      textWidthBasis: textWidthBasis,
      textHeightBehavior: textHeightBehavior,
    );
  }
}

m.InlineSpan translateInlineSpan(m.InlineSpan span) {
  if (span is m.TextSpan) {
    final kids = span.children;
    return m.TextSpan(
      text: span.text == null ? null : L10n.tr(span.text!),
      children: kids == null
          ? null
          : kids.map(translateInlineSpan).toList(growable: false),
      style: span.style,
      recognizer: span.recognizer,
      semanticsLabel: span.semanticsLabel == null
          ? null
          : L10n.tr(span.semanticsLabel!),
      locale: span.locale,
      spellOut: span.spellOut,
    );
  }
  return span;
}
