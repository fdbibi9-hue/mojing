/// v4.0 数据参考：674,976 张命盘 × 13 维，**全部在服务器**。
///
/// 数据本体 155MB（77 个 `year-YYYY.jsonl.zst`），不可能进包。
/// 客户端只做三件事：把四柱参数发给 `/api/v4/lookup`、展示命中记录、显示来源署名。
///
/// **署名不能丢**：数据集为 CC BY 4.0，必须保留 `source.attribution`。
/// 倪师原话段落另有 CC BY-NC-SA 4.0 限制（禁商用），展示时要单独标注。
library;

import 'dart:convert';

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/types.dart';
import '../remote/api_client.dart';
import '../widgets/forms.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

class V4Page extends StatefulWidget {
  const V4Page({super.key});

  @override
  State<V4Page> createState() => _V4PageState();
}

class _V4PageState extends State<V4Page> {
  Map<String, dynamic>? _data;
  bool _busy = false;
  String? _error;

  Future<void> _lookup(BirthInfo birth) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await MjHttp.instance.getJson(
        '/api/v4/lookup',
        query: {
          'year': '${birth.year}',
          'month': '${birth.month}',
          'day': '${birth.day}',
          'hour': '${birth.hour}',
          'gender': birth.gender,
        },
        timeout: const Duration(seconds: 40),
      );
      if (data is! Map) {
        setState(() {
          _error = '返回结构异常';
          _busy = false;
        });
        return;
      }
      final map = Map<String, dynamic>.from(data);
      setState(() {
        _data = map;
        _busy = false;
        if (map['found'] != true) {
          _error = '${map['error'] ?? '未收录该日期'}';
        }
      });
    } on MjApiException catch (e) {
      setState(() {
        _error = e.statusCode == 404
            ? '该日期不在数据参考中（1950–2026）'
            : '查询失败（${e.statusCode}）';
        _busy = false;
      });
    } catch (e) {
      setState(() {
        _error = '查询失败：$e';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MjPageShell(
      title: 'v4 数据参考',
      subtitle: '67 万张命盘 · 服务器查询',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MjNotice(
            text: '本页查询的是服务器上的参考数据集（155MB，不进安装包）。'
                '断网时不可用——这一点与紫微排盘不同，请勿混淆。',
            tone: MjNoticeTone.info,
          ),

          if (_error != null) MjNotice(text: _error!, tone: MjNoticeTone.warn),
          if (_busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s10),
              child: MjLoading(message: '查询中'),
            )
          else if (_data == null || _data!['found'] != true)
            BirthForm(submitLabel: '查询参考', showName: false, onSubmit: _lookup)
          else
            _result(_data!),

          const SizedBox(height: MjGrid.s6),
          const MjDisclaimer(
            '数据集 CC BY 4.0，须保留来源署名；其中引用的倪师原话段落为 '
            'CC BY-NC-SA 4.0（禁商用），展示时单独标注，不与可商用内容混排。',
          ),
          const SizedBox(height: MjGrid.s8),
        ],
      ),
    );
  }

  Widget _result(Map<String, dynamic> d) {
    final source = d['source'];
    final topics = d['topics'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MjPaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '命中：${d['y']}-${d['m']}-${d['d']} · 时辰 ${d['h']} · '
                '${d['g'] == 'male' ? '男' : '女'}',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 18,
                  color: MjColors.goldBright,
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              const MjHairLine(),
              const SizedBox(height: MjGrid.s3),
              _kv('记录键', '${d['k']}'),
              _kv('命身主', '${d['ms']}'),
              if (d['t'] != null) _kv('摘要', '${d['t']}'),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s4),

        if (d['c'] != null) ...[
          const MjSectionTitle(index: '01', title: '十三维'),
          const SizedBox(height: MjGrid.s3),
          MjPaperCard(
            child: Text(
              const JsonEncoder.withIndent('  ').convert(d['c']),
              style: TextStyle(
                fontFamily: MjFont.mono,
                fontSize: MjFont.tiny,
                height: 1.7,
                color: MjColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s4),
        ],

        if (topics is List && topics.isNotEmpty) ...[
          const MjSectionTitle(index: '02', title: '可参照专题'),
          const SizedBox(height: MjGrid.s3),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final t in topics)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: MjGrid.s3,
                    vertical: MjGrid.s2,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(MjRadius.pill),
                    border: Border.all(
                      color: MjColors.goldLine.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    t is Map ? '${t['name'] ?? t['title'] ?? t}' : '$t',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.tiny,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
        ],

        if (source is Map) ...[
          const MjSectionTitle(index: '03', title: '来源署名'),
          const SizedBox(height: MjGrid.s3),
          MjPaperCard(
            child: Text(
              '${source['attribution'] ?? source['name'] ?? source}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.tiny,
                height: 1.8,
                color: MjColors.textMuted,
              ),
            ),
          ),
        ],

        const SizedBox(height: MjGrid.s4),
        MjPillButton(
          label: '查另一张',
          filled: false,
          expand: true,
          onPressed: () => setState(() => _data = null),
        ),
      ],
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: MjGrid.s2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              k,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                color: MjColors.textMuted,
              ),
            ),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: MjFont.caption,
                height: 1.7,
                color: MjColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
