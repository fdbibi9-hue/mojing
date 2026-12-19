/// 八字时辰反推的输入表单。
///
/// 口径与网页端 `app/bazi-reverse/page.tsx` 一致：
/// 出生年月日 + 性别 + 至少一件人生大事（内置类型或自定义）+ 可选体征。
/// 体征只用于同分排序，不参与主分——页面里必须写明，免得用户当成定盘依据。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/bazi/hour_reverse.dart';
import 'page_shell.dart' show MjNotice, MjNoticeTone;
import 'surface.dart' show MjPillButton;

/// 表单产出
class ReverseFormResult {
  const ReverseFormResult({
    required this.year,
    required this.month,
    required this.day,
    required this.gender,
    required this.events,
    required this.clues,
  });

  final int year;
  final int month;
  final int day;
  final String gender;
  final List<ReverseEvent> events;
  final Map<String, String> clues;
}

class ReverseForm extends StatefulWidget {
  const ReverseForm({super.key, required this.onSubmit});

  final ValueChanged<ReverseFormResult> onSubmit;

  @override
  State<ReverseForm> createState() => _ReverseFormState();
}

class _ReverseFormState extends State<ReverseForm> {
  final _y = TextEditingController();
  final _m = TextEditingController();
  final _d = TextEditingController();
  String _gender = 'male';
  String? _error;

  /// 内置事件行：年份 + 类型
  final List<({TextEditingController year, ReverseEventType type})> _events = [
    (year: TextEditingController(), type: ReverseEventType.marry),
  ];

  /// 自定义事件行：年份 + 描述 + 吉/凶
  final List<({TextEditingController year, TextEditingController label, bool bad})>
      _customs = [];

  final Map<String, String> _clues = {};

  @override
  void dispose() {
    _y.dispose();
    _m.dispose();
    _d.dispose();
    for (final e in _events) {
      e.year.dispose();
    }
    for (final c in _customs) {
      c.year.dispose();
      c.label.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final y = int.tryParse(_y.text.trim());
    final m = int.tryParse(_m.text.trim());
    final d = int.tryParse(_d.text.trim());
    if (y == null || m == null || d == null) {
      setState(() => _error = '请填完整的公历出生年月日');
      return;
    }
    if (y < 1900 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) {
      setState(() => _error = '出生日期超出范围（1900–2100 年）');
      return;
    }

    final events = <ReverseEvent>[];
    for (final e in _events) {
      final ey = int.tryParse(e.year.text.trim());
      if (ey == null) continue;
      events.add(ReverseEvent(year: ey, type: e.type));
    }
    for (final c in _customs) {
      final cy = int.tryParse(c.year.text.trim());
      final label = c.label.text.trim();
      if (cy == null || label.isEmpty) continue;
      events.add(ReverseEvent(
        year: cy,
        type: ReverseEventType.custom,
        label: label.length > 40 ? label.substring(0, 40) : label,
        bad: c.bad,
      ));
    }
    if (events.isEmpty) {
      setState(() => _error = '至少填一件人生大事（年份必填）');
      return;
    }

    setState(() => _error = null);
    widget.onSubmit(ReverseFormResult(
      year: y,
      month: m,
      day: d,
      gender: _gender,
      events: events,
      clues: Map<String, String>.from(_clues),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = TextStyle(
      fontFamily: MjFont.sans,
      fontSize: MjFont.tiny,
      letterSpacing: 1.5,
      color: MjColors.textMuted,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null) ...[
          MjNotice(text: _error!, tone: MjNoticeTone.error),
          const SizedBox(height: MjGrid.s4),
        ],

        Text('── 出生信息（公历）──', style: labelStyle),
        const SizedBox(height: MjGrid.s2),
        Row(
          children: [
            Expanded(child: _num(_y, '年', '1990')),
            const SizedBox(width: MjGrid.s2),
            Expanded(child: _num(_m, '月', '6')),
            const SizedBox(width: MjGrid.s2),
            Expanded(child: _num(_d, '日', '15')),
          ],
        ),
        const SizedBox(height: MjGrid.s3),
        Row(
          children: [
            for (final g in const [('male', '♂ 男'), ('female', '♀ 女')])
              Padding(
                padding: const EdgeInsets.only(right: MjGrid.s2),
                child: _chip(
                  g.$2,
                  _gender == g.$1,
                  () => setState(() => _gender = g.$1),
                ),
              ),
          ],
        ),

        const SizedBox(height: MjGrid.s5),
        Text('── 人生大事（至少一件）──', style: labelStyle),
        const SizedBox(height: MjGrid.s2),
        for (var i = 0; i < _events.length; i++) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s2),
            child: Row(
              children: [
                SizedBox(width: 86, child: _num(_events[i].year, '年份', '2016')),
                const SizedBox(width: MjGrid.s2),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: MjColors.goldLine.withValues(alpha: 0.3),
                        ),
                      ),
                      child: DropdownButton<ReverseEventType>(
                        value: _events[i].type,
                        isExpanded: true,
                        isDense: true,
                        dropdownColor: MjColors.inkCard,
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: MjFont.caption,
                          color: MjColors.textPrimary,
                        ),
                        items: [
                          for (final t in ReverseEventType.values)
                            if (t != ReverseEventType.custom)
                              DropdownMenuItem(value: t, child: Text(t.label)),
                        ],
                        onChanged: (v) => setState(() {
                          if (v != null) _events[i] = (year: _events[i].year, type: v);
                        }),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _events.length <= 1
                      ? null
                      : () => setState(() {
                            _events[i].year.dispose();
                            _events.removeAt(i);
                          }),
                  icon: Icon(Icons.close, size: 18, color: MjColors.textMuted),
                ),
              ],
            ),
          ),
        ],
        TextButton(
          onPressed: () => setState(() => _events.add(
                (year: TextEditingController(), type: ReverseEventType.wealthGain),
              )),
          child: Text(
            '+ 再加一件',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: MjColors.goldLine,
            ),
          ),
        ),

        const SizedBox(height: MjGrid.s3),
        Text('── 自定义事件（可选）──', style: labelStyle),
        const SizedBox(height: MjGrid.s2),
        for (var i = 0; i < _customs.length; i++) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SizedBox(width: 86, child: _num(_customs[i].year, '年份', '2019')),
                    const SizedBox(width: MjGrid.s2),
                    Expanded(
                      child: _text(_customs[i].label, '发生了什么（≤40 字）'),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        _customs[i].year.dispose();
                        _customs[i].label.dispose();
                        _customs.removeAt(i);
                      }),
                      icon: Icon(Icons.close, size: 18, color: MjColors.textMuted),
                    ),
                  ],
                ),
                Row(
                  children: [
                    const SizedBox(width: 88),
                    _chip('利好', !_customs[i].bad,
                        () => setState(() => _customs[i] = (
                              year: _customs[i].year,
                              label: _customs[i].label,
                              bad: false,
                            ))),
                    const SizedBox(width: MjGrid.s2),
                    _chip('受阻', _customs[i].bad,
                        () => setState(() => _customs[i] = (
                              year: _customs[i].year,
                              label: _customs[i].label,
                              bad: true,
                            ))),
                  ],
                ),
              ],
            ),
          ),
        ],
        TextButton(
          onPressed: () => setState(() => _customs.add((
                year: TextEditingController(),
                label: TextEditingController(),
                bad: false,
              ))),
          child: Text(
            '+ 加一件自定义事件',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: MjColors.goldLine,
            ),
          ),
        ),

        const SizedBox(height: MjGrid.s3),
        Text('── 体征初筛（可选，只在同分时参考）──', style: labelStyle),
        const SizedBox(height: MjGrid.s2),
        for (final entry in reverseClueOptions.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: MjGrid.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(reverseClueTitle[entry.key] ?? entry.key, style: labelStyle),
                const SizedBox(height: 4),
                Wrap(
                  spacing: MjGrid.s2,
                  runSpacing: MjGrid.s2,
                  children: [
                    for (final opt in entry.value)
                      _chip(
                        opt.$2,
                        _clues[entry.key] == opt.$1,
                        () => setState(() {
                          if (_clues[entry.key] == opt.$1) {
                            _clues.remove(entry.key);
                          } else {
                            _clues[entry.key] = opt.$1;
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: MjGrid.s6),
        MjPillButton(label: '反推时辰', expand: true, onPressed: _submit),
        const SizedBox(height: MjGrid.s4),
        Text(
          '方法：对十二时辰各排一张完整命盘，逐件大事核流年与原局的作用关系并记分，'
          '按总分排序。得分最高的是与人生轨迹最贴合的时辰——不是「唯一正确」，'
          '反推天然多解，仅供娱乐参考。',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            height: 1.8,
            color: MjColors.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _num(TextEditingController c, String label, String hint) => _text(
        c,
        hint,
        label: label,
        digits: true,
      );

  Widget _text(
    TextEditingController c,
    String hint, {
    String? label,
    bool digits = false,
  }) {
    return TextField(
      controller: c,
      keyboardType: digits ? TextInputType.number : TextInputType.text,
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: MjFont.body,
        color: MjColors.textPrimary,
      ),
      decoration: InputDecoration(
        isDense: true,
        labelText: label,
        labelStyle: TextStyle(color: MjColors.textMuted, fontSize: 12),
        hintText: hint,
        hintStyle: TextStyle(color: MjColors.textMuted),
        enabledBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x33)),
        ),
        focusedBorder: UnderlineInputBorder(
          borderSide: BorderSide(color: MjColors.goldLine),
        ),
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: MjGrid.s3,
            vertical: MjGrid.s2,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            color: active ? MjColors.goldBright : Colors.transparent,
            border: Border.all(
              color: MjColors.goldLine.withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              color: active ? MjColors.textOnGold : MjColors.textSecondary,
            ),
          ),
        ),
      );
}
