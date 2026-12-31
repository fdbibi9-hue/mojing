/// 表单组件：出生信息、时刻、报数、坐向、文本。
///
/// 25 门术数的输入只有这五类，所以表单也只做这五个。
/// 各页面按 `ShushuDef.input` 选一个用，不要为每门术数各写一套表单——
/// 网页版 `BirthForm` 575 行、被复制改过多次，就是没有做这层的后果。
library;

export 'birth_form.dart' show BirthForm;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design/tokens.dart';
import '../engine/iztro/constants.dart'
    show kEarthlyBranches;
import '../widgets/surface.dart';

/// 时刻选择（用于时间起卦）
class MomentPicker extends StatefulWidget {
  const MomentPicker({
    super.key,
    required this.onSubmit,
    this.submitLabel = '起课',
  });

  final ValueChanged<({DateTime date, int hourBranch})> onSubmit;
  final String submitLabel;

  @override
  State<MomentPicker> createState() => _MomentPickerState();
}

class _MomentPickerState extends State<MomentPicker> {
  late DateTime _date;
  late int _hour;

  @override
  void initState() {
    super.initState();
    _date = DateTime.now();
    // 钟点 → 时辰地支：(hour + 1) ~/ 2 % 12；23 点属次日子时
    final h = _date.hour;
    _hour = h == 23 ? 0 : ((h + 1) ~/ 2) % 12;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
      builder: (ctx, child) => Theme(
        data: MjTheme.build(),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldRow(
          label: '日期',
          child: GestureDetector(
            onTap: _pickDate,
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s4,
                vertical: MjGrid.s3,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MjRadius.inner),
                border: Border.all(color: MjColors.goldLine.withAlpha(0x33)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${_date.year}-${_date.month.toString().padLeft(2, '0')}-'
                    '${_date.day.toString().padLeft(2, '0')}',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: MjFont.body,
                      color: MjColors.textPrimary,
                      fontFeatures: MjFont.tabularNums,
                    ),
                  ),
                  const SizedBox(width: MjGrid.s3),
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 16,
                    color: MjColors.goldLine,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: MjGrid.s4),
        _FieldRow(
          label: '时辰',
          child: Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (var i = 0; i < 12; i++)
                _Chip(
                  label: kEarthlyBranches[i],
                  selected: _hour == i,
                  onTap: () => setState(() => _hour = i),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: widget.submitLabel,
          onPressed: () => widget.onSubmit((date: _date, hourBranch: _hour)),
          expand: true,
        ),
      ],
    );
  }
}

/// 报数输入（六爻、金口诀、灵签）
class NumberPad extends StatefulWidget {
  const NumberPad({
    super.key,
    required this.count,
    required this.onSubmit,
    this.min = 1,
    this.max = 99,
    this.submitLabel = '起卦',
    this.hint,
  });

  final int count;
  final ValueChanged<List<int>> onSubmit;
  final int min;
  final int max;
  final String submitLabel;
  final String? hint;

  @override
  State<NumberPad> createState() => _NumberPadState();
}

class _NumberPadState extends State<NumberPad> {
  late final List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.count, (_) => TextEditingController());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.hint != null) ...[
          Text(
            widget.hint!,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              height: MjFont.lineBody,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s4),
        ],
        Wrap(
          spacing: MjGrid.s3,
          runSpacing: MjGrid.s3,
          children: [
            for (var i = 0; i < widget.count; i++)
              SizedBox(
                width: 84,
                child: TextField(
                  controller: _controllers[i],
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: MjFont.h,
                    color: MjColors.textPrimary,
                    fontFeatures: MjFont.tabularNums,
                  ),
                  decoration: InputDecoration(
                    hintText: '${i + 1}',
                    hintStyle: TextStyle(color: MjColors.textMuted),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: MjColors.goldLine.withAlpha(0x33)),
                    ),
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(color: MjColors.goldLine),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: widget.submitLabel,
          expand: true,
          onPressed: () {
            final values = <int>[];
            for (final c in _controllers) {
              final v = int.tryParse(c.text.trim());
              if (v == null || v < widget.min || v > widget.max) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('请填写 ${widget.min}–${widget.max} 之间的数字'),
                  ),
                );
                return;
              }
              values.add(v);
            }
            widget.onSubmit(values);
          },
        ),
      ],
    );
  }
}

/// 坐向选择（玄空、八宅）
class HousePicker extends StatefulWidget {
  const HousePicker({super.key, required this.onSubmit});

  final ValueChanged<({String sitting, String facing, int yun})> onSubmit;

  @override
  State<HousePicker> createState() => _HousePickerState();
}

class _HousePickerState extends State<HousePicker> {
  /// 二十四山按对宫取朝向
  static const List<String> _mountains = [
    '子', '癸', '丑', '艮', '寅', '甲', '卯', '乙',
    '辰', '巽', '巳', '丙', '午', '丁', '未', '坤',
    '申', '庚', '酉', '辛', '戌', '乾', '亥', '壬',
  ];

  int _sitting = 0;
  int _yun = 9;

  @override
  Widget build(BuildContext context) {
    final facing = _mountains[(_sitting + 12) % 24];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _FieldRow(
          label: '运',
          child: Wrap(
            spacing: MjGrid.s2,
            children: [
              for (var i = 1; i <= 9; i++)
                _Chip(
                  label: '$i运',
                  selected: _yun == i,
                  onTap: () => setState(() => _yun = i),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s4),
        _FieldRow(
          label: '坐山',
          child: Wrap(
            spacing: MjGrid.s1,
            runSpacing: MjGrid.s1,
            children: [
              for (var i = 0; i < 24; i++)
                _Chip(
                  label: _mountains[i],
                  selected: _sitting == i,
                  onTap: () => setState(() => _sitting = i),
                ),
            ],
          ),
        ),
        const SizedBox(height: MjGrid.s3),
        Text(
          '坐 ${_mountains[_sitting]} · 向 $facing',
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.caption,
            color: MjColors.goldBright,
          ),
        ),
        const SizedBox(height: MjGrid.s6),
        MjPillButton(
          label: '排宅盘',
          expand: true,
          onPressed: () => widget.onSubmit(
            (sitting: _mountains[_sitting], facing: facing, yun: _yun),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// 内部小件
// ---------------------------------------------------------------------------

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.tiny,
            letterSpacing: 1.5,
            color: MjColors.textMuted,
          ),
        ),
        const SizedBox(height: MjGrid.s2),
        child,
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: MjMotion.micro,
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: MjGrid.s2,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: selected ? MjColors.goldBright : Colors.transparent,
          border: Border.all(
            color: selected
                ? MjColors.goldBright
                : MjColors.goldLine.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.caption,
            color: selected ? MjColors.textOnGold : MjColors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}
