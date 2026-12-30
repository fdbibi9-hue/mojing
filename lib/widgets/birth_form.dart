/// 出生信息表单——**网页端 BirthForm 的 Flutter 对齐版**。
///
/// 选择方式与网页端一致：
/// - 姓名（可选）
/// - 出生日期：公历/农历切换 + 闰月勾选 + 年（数字输入）+ 月/日（下拉选择），
///   下方实时显示"对应公历/农历"
/// - 出生地点：省 → 市两级选择（可搜索），选后显示"经度 · 真太阳时（校正 ±N 分钟）"
/// - 出生时间：时(00-23) : 分(00-59) 两个下拉 + 「此刻」快捷键 + 真太阳时→X时预览，
///   「时辰不详」勾选后整行禁用、按子时起盘
/// - 性别 ♂男 / ♀女
/// - 完成度进度条 + 确认信息摘要条 + 立即起盘
///
/// 换算口径与网页版逐条一致（见 `formToBirthInfo`）：
/// - 农历输入先换公历；转换失败由校验拦截，不静默换日
/// - 晚子时换日按**真太阳时**判定（不只看钟表 23 点），
///   未选出生地时不做任何校正（与引擎 longitude 口径一致）
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:lunar/lunar.dart';

import '../data/cities.dart';
import '../data/place_pinyin.dart';
import '../design/tokens.dart';
import '../state/ux_copy.dart';
import '../engine/iztro/constants.dart' show kTimeRanges;
import '../engine/solar_time.dart';
import '../engine/types.dart';
import '../state/app_state.dart';
import 'liquid_glass.dart';
import 'surface.dart';

const List<String> _shichenNames = [
  '子',
  '丑',
  '寅',
  '卯',
  '辰',
  '巳',
  '午',
  '未',
  '申',
  '酉',
  '戌',
  '亥',
];

/// 表单口径（对齐网页版 BirthFormState；年月日为字符串，空 = 未填）。
class MjBirthFormState {
  const MjBirthFormState({
    this.name = '',
    this.year = '',
    this.month = '',
    this.day = '',
    this.clockHour = '8',
    this.clockMinute = '0',
    this.unknownTime = false,
    this.province = '',
    this.city = '',
    this.longitude = 120,
    this.gender = 'male',
    this.calendar = 'solar',
    this.leapMonth = false,
  });

  final String name;
  final String year;
  final String month;
  final String day;
  final String clockHour;
  final String clockMinute;
  final bool unknownTime;
  final String province;
  final String city;
  final double longitude;
  final String gender;
  final String calendar; // 'solar' | 'lunar'
  final bool leapMonth;
}

class BirthForm extends StatefulWidget {
  const BirthForm({
    super.key,
    required this.onSubmit,
    this.initial,
    this.submitLabel = '开始排盘',
    this.showName = true,
  });

  final ValueChanged<BirthInfo> onSubmit;
  final BirthInfo? initial;
  final String submitLabel;

  /// false = 隐藏姓名行（v4 查询等场景）
  final bool showName;

  @override
  State<BirthForm> createState() => _BirthFormState();
}

class _BirthFormState extends State<BirthForm> {
  late final TextEditingController _name;
  late final TextEditingController _yearCtrl;
  String _year = '';
  String _month = '';
  String _day = '';
  String _clockHour = '8';
  String _clockMinute = '0';
  bool _unknownTime = false;
  String _province = '';
  String _city = '';
  double _longitude = 120;
  String _gender = 'male';
  String _calendar = 'solar';
  bool _leapMonth = false;
  bool _submitAttempted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      final o = i.origInput;
      if (o != null) {
        // 优先还原用户实际填写的公历日期与钟点（含晚子时换日前的原始日期），
        // 不能用时辰支反推，否则 15:00–16:59 同属申时都会变回 15:00。
        _year = '${o.year}';
        _month = '${o.month}';
        _day = '${o.day}';
        _clockHour = '${o.clockHour}';
        _clockMinute = '${o.clockMinute}';
      } else {
        _year = '${i.year}';
        _month = '${i.month}';
        _day = '${i.day}';
        // 旧记录没有 origInput：按该时辰的起始钟点回填（子时按 23 点）
        _clockHour = i.hour == 0 ? '23' : '${i.hour * 2 - 1}';
        _clockMinute = '0';
      }
      _gender = i.gender;
      _name = TextEditingController(text: i.name ?? '');
      _province = i.province ?? '';
      _city = i.city ?? '';
      _longitude = i.longitude ?? 120;
    } else {
      _name = TextEditingController();
    }
    // 年份输入框必须复用同一个控制器：以前在 build 里每次 new 一个，
    // 输一个数字 setState 后光标回到开头，2004 会变成 4002，退格也只能一格一格点。
    _yearCtrl = TextEditingController(text: _year);
  }

  void _applyBirth(BirthInfo i) {
    final o = i.origInput;
    if (o != null) {
      _year = '${o.year}';
      _month = '${o.month}';
      _day = '${o.day}';
      _clockHour = '${o.clockHour}';
      _clockMinute = '${o.clockMinute}';
    } else {
      _year = '${i.year}';
      _month = '${i.month}';
      _day = '${i.day}';
      _clockHour = i.hour == 0 ? '23' : '${i.hour * 2 - 1}';
      _clockMinute = '0';
    }
    _gender = i.gender;
    _name.text = i.name ?? '';
    _province = i.province ?? '';
    _city = i.city ?? '';
    _longitude = i.longitude ?? 120;
    _calendar = 'solar';
    _leapMonth = false;
    _unknownTime = false;
    _yearCtrl.text = _year;
    _yearCtrl.selection = TextSelection.collapsed(offset: _year.length);
  }

  void _fillNow() {
    final n = DateTime.now();
    setState(() {
      _calendar = 'solar';
      _leapMonth = false;
      _year = '${n.year}';
      _month = '${n.month}';
      _day = '${n.day}';
      _clockHour = '${n.hour}';
      _clockMinute = '${n.minute}';
      _unknownTime = false;
      _yearCtrl.text = _year;
      _yearCtrl.selection = TextSelection.collapsed(offset: _year.length);
    });
  }

  void _fillSample({required bool male}) {
    setState(() {
      _applyBirth(
        BirthInfo(
          year: male ? 1990 : 1995,
          month: male ? 6 : 3,
          day: male ? 15 : 8,
          hour: male ? 4 : 7,
          gender: male ? 'male' : 'female',
          name: male ? '示例男' : '示例女',
          province: male ? '北京市' : '上海市',
          city: male ? '北京' : '上海',
          longitude: male ? 116.4 : 121.5,
          origInput: OrigInput(
            year: male ? 1990 : 1995,
            month: male ? 6 : 3,
            day: male ? 15 : 8,
            clockHour: male ? 8 : 14,
            clockMinute: male ? 0 : 30,
          ),
        ),
      );
    });
  }

  Future<void> _fillFromHistory() async {
    final state = AppScope.maybeRead(context);
    final items = state?.history ?? const <BirthInfo>[];
    if (items.isEmpty) return;
    final picked = await showModalBottomSheet<BirthInfo>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.62,
            ),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s3),
              itemCount: items.length,
              itemBuilder: (ctx, i) {
                final b = items[i];
                final date =
                    '${b.year}-${b.month.toString().padLeft(2, '0')}-${b.day.toString().padLeft(2, '0')}';
                final place = [
                  if ((b.city ?? '').isNotEmpty) b.city,
                  b.gender == 'male' ? '男' : '女',
                ].join(' · ');
                return ListTile(
                  dense: true,
                  title: Text(
                    (b.name ?? '').trim().isEmpty ? date : '${b.name} · $date',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 15,
                      color: MjColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    place,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted,
                    ),
                  ),
                  onTap: () => Navigator.of(ctx).pop(b),
                );
              },
            ),
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _applyBirth(picked));
  }

  @override
  void dispose() {
    _name.dispose();
    _yearCtrl.dispose();
    super.dispose();
  }

  // ── 派生值 ────────────────────────────────────────────────
  int get _y => int.tryParse(_year) ?? 0;
  int get _m => int.tryParse(_month) ?? 0;
  int get _d => int.tryParse(_day) ?? 0;

  bool _isValidDate(int y, int m, int d) {
    if (y == 0 || m == 0 || d == 0) return false;
    final date = DateTime(y, m, d);
    return date.year == y && date.month == m && date.day == d;
  }

  /// 该农历年 m 月是否闰月（0 = 无闰月）。
  int _leapMonthOf(int year) {
    try {
      return LunarYear.fromYear(year).getLeapMonth();
    } catch (_) {
      return 0;
    }
  }

  bool get _leapAvailable =>
      _calendar == 'lunar' && _y > 0 && _m > 0 && _leapMonthOf(_y) == _m;

  /// 农历 → 公历；非法返回 null。
  ({int year, int month, int day})? _lunarToSolar(
    int y,
    int m,
    int d,
    bool leap,
  ) {
    try {
      final lunar = Lunar.fromYmd(y, leap ? -m : m, d);
      final solar = lunar.getSolar();
      return (
        year: solar.getYear(),
        month: solar.getMonth(),
        day: solar.getDay(),
      );
    } catch (_) {
      return null;
    }
  }

  /// 真太阳时预览（口径同网页版：未选出生地不做任何校正）。
  TrueSolarTimeResult get _solarPreview => calculateTrueSolarTime(
    year: _y,
    month: _m,
    day: _d,
    clockHour: int.tryParse(_clockHour) ?? 0,
    clockMinute: int.tryParse(_clockMinute) ?? 0,
    longitude: _province.isNotEmpty ? _longitude : null,
  );

  // ── 校验（文案同网页版）──────────────────────────────────
  Map<String, String> get _errors {
    final lunarInvalid =
        _calendar == 'lunar' &&
        _y > 0 &&
        _m > 0 &&
        _d > 0 &&
        _lunarToSolar(_y, _m, _d, _leapMonth && _leapAvailable) == null;
    return {
      'year': _year.isEmpty
          ? '请输入出生年份'
          : (_y < 1900 || _y > 2026 ? '年份范围：1900–2026' : ''),
      'month': _month.isEmpty ? '请选择月份' : '',
      'day': _day.isEmpty
          ? '请选择日期'
          : (_calendar == 'lunar'
                ? (lunarInvalid ? '这个农历日期不存在，请检查闰月' : '')
                : (_year.isNotEmpty &&
                          _month.isNotEmpty &&
                          !_isValidDate(_y, _m, _d)
                      ? '$_m 月没有 $_d 日'
                      : '')),
    };
  }

  bool get _hasError => _errors.values.any((e) => e.isNotEmpty);

  /// 表单当前日期对应的公历年月日；不完整或非法时返回 null。
  ({int year, int month, int day})? get _solarYmd {
    if (_calendar == 'lunar') {
      return _lunarToSolar(_y, _m, _d, _leapMonth && _leapAvailable);
    }
    if (!_isValidDate(_y, _m, _d)) return null;
    return (year: _y, month: _m, day: _d);
  }

  // ── 农历/公历对应预览 ────────────────────────────────────
  _BirthCalendarPreview? get _calendarPreview {
    final solar = _solarYmd;
    if (solar == null) return null;
    try {
      final solarObj = Solar.fromYmd(solar.year, solar.month, solar.day);
      final lunar = solarObj.getLunar();
      final mm = lunar.getMonth();
      final leap = mm < 0;
      final lunarText =
          '农历 ${lunar.getYear()}年${leap ? '闰' : ''}${mm.abs()}月${lunar.getDay()}日';
      final solarText = '公历 ${solar.year}年${solar.month}月${solar.day}日';
      final counterpart = _calendar == 'lunar'
          ? '对应$solarText'
          : '对应$lunarText';
      final shengxiao = lunar.getYearShengXiao();
      final yearPillar = lunar.getYearInGanZhiByLiChun();
      final currentJq = lunar.getCurrentJieQi();
      final jieqi = currentJq != null
          ? currentJq.getName()
          : '${lunar.getPrevJieQi().getName()}后';
      final xingzuo = solarObj.getXingZuo();
      return _BirthCalendarPreview(
        counterpart: counterpart,
        solarText: solarText,
        lunarText: lunarText,
        shengxiao: shengxiao,
        yearPillar: yearPillar,
        jieqi: jieqi,
        xingzuo: xingzuo,
      );
    } catch (_) {
      return null;
    }
  }

  // ── 提交（网页版 formToBirthInfo 逐条对应）────────────────
  void _submit() {
    setState(() => _submitAttempted = true);
    final errs = _errors;
    if (_hasError) {
      setState(() {
        _error = errs.values.firstWhere((e) => e.isNotEmpty, orElse: () => '');
      });
      return;
    }
    setState(() => _error = null);

    var y = _y, m = _m, d = _d;
    var hour = 0;

    if (_calendar == 'lunar') {
      final s = _lunarToSolar(y, m, d, _leapMonth && _leapAvailable);
      if (s == null) {
        setState(() => _error = '这个农历日期不存在，请检查闰月');
        return;
      }
      y = s.year;
      m = s.month;
      d = s.day;
    }

    OrigInput? orig;
    if (!_unknownTime) {
      final clockHour = int.tryParse(_clockHour) ?? 0;
      final clockMinute = int.tryParse(_clockMinute) ?? 0;
      final solar = calculateTrueSolarTime(
        year: y,
        month: m,
        day: d,
        clockHour: clockHour,
        clockMinute: clockMinute,
        longitude: _province.isNotEmpty ? _longitude : null,
      );
      hour = solar.branch;
      // 记录用户实际填写的日期与钟点（换日修正之前），供再次编辑时精确回填。
      orig = OrigInput(
        year: y,
        month: m,
        day: d,
        clockHour: clockHour,
        clockMinute: clockMinute,
      );
      final dayOffset = resolveZiweiDayOffset(solar);
      if (dayOffset != 0) {
        final shifted = shiftGregorianDate(
          MjGregorianDate(year: y, month: m, day: d),
          dayOffset,
        );
        y = shifted.year;
        m = shifted.month;
        d = shifted.day;
      }
    }

    widget.onSubmit(
      BirthInfo(
        year: y,
        month: m,
        day: d,
        hour: hour,
        gender: _gender,
        name: _name.text.trim().isEmpty ? null : _name.text.trim(),
        province: _province.isEmpty ? null : _province,
        city: _city.isEmpty ? null : _city,
        longitude: _province.isNotEmpty ? _longitude : null,
        origInput: orig,
      ),
    );
  }

  // ── build ────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final errors = _errors;
    final steps = [
      _year.isNotEmpty &&
          _month.isNotEmpty &&
          _day.isNotEmpty &&
          errors['year']!.isEmpty &&
          errors['month']!.isEmpty &&
          errors['day']!.isEmpty,
      _province.isNotEmpty && _city.isNotEmpty,
      _unknownTime || (_clockHour.isNotEmpty && _clockMinute.isNotEmpty),
      true, // 性别有默认值
    ];
    final showSummary =
        steps[0] && steps[2] && !_hasError && _y > 0 && _m > 0 && _d > 0;
    final branch = _unknownTime ? 0 : _solarPreview.branch;

    return MjPaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              '── 输入生辰八字 ──',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 13,
                letterSpacing: 6,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 进度条 ──
          Row(
            children: [
              for (final done in steps)
                Expanded(
                  child: Container(
                    height: 2,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: done
                          ? MjColors.goldBright
                          : MjColors.goldLine.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
          _quickFillBar(),
          const SizedBox(height: MjGrid.s4),

          if (widget.showName) ..._nameField(),
          ..._dateField(errors),
          ..._placeField(),
          ..._timeField(),
          ..._genderField(),

          // ── 摘要条 ──
          if (showSummary) ...[
            const SizedBox(height: MjGrid.s3),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: MjGrid.s4,
                vertical: MjGrid.s3,
              ),
              decoration: BoxDecoration(
                color: MjColors.goldBright.withValues(alpha: 0.08),
                border: Border.all(
                  color: MjColors.goldLine.withValues(alpha: 0.35),
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '✓ ${_summaryText(branch)}',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  color: MjColors.goldBright,
                ),
              ),
            ),
          ],

          if (_error != null) ...[
            const SizedBox(height: MjGrid.s3),
            Text(
              '✕ $_error',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                color: MjColors.error,
              ),
            ),
          ],

          const SizedBox(height: MjGrid.s5),
          MjPillButton(
            label: widget.submitLabel,
            onPressed: _submit,
            expand: true,
          ),
        ],
      ),
    );
  }

  String _summaryText(int branch) {
    final dateText = _calendar == 'lunar'
        ? '农历$_year年${_leapMonth && _leapAvailable ? '闰' : ''}$_month月$_day日'
        : '$_year年$_month月$_day日';
    return [
      dateText,
      if (_city.isNotEmpty) _city,
      _unknownTime ? '时辰不详' : '${_shichenNames[branch]}时',
      _gender == 'male' ? '男' : '女',
    ].join(' · ');
  }

  // ── 各字段区块 ────────────────────────────────────────────
  List<Widget> _nameField() => [
    _label('姓名（可选）'),
    TextField(
      controller: _name,
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: 15,
        color: MjColors.textPrimary,
      ),
      decoration: _inputDecoration('请输入姓名'),
    ),
    const SizedBox(height: MjGrid.s4),
  ];

  List<Widget> _dateField(Map<String, String> errors) {
    final dayOptions = List.generate(31, (i) => '${i + 1}');
    return [
      Row(
        children: [
          Expanded(child: _label('出生日期')),
          _calChip('公历', 'solar'),
          const SizedBox(width: MjGrid.s2),
          _calChip('农历', 'lunar'),
          if (_calendar == 'lunar') ...[
            const SizedBox(width: MjGrid.s2),
            _leapChip(),
          ],
        ],
      ),
      const SizedBox(height: MjGrid.s2),
      LayoutBuilder(
        builder: (context, constraints) {
          final yearBad = errors['year']!.isNotEmpty && _submitAttempted;
          final monthField = _SelectField(
            value: _month.isEmpty ? null : '$_month 月',
            placeholder: '月份',
            invalid: _submitAttempted && errors['month']!.isNotEmpty,
            onTap: () =>
                _pickOption(
                  options: List.generate(12, (i) => '${i + 1}'),
                  format: (v) => '$v 月',
                  selected: _month,
                ).then((v) {
                  if (v != null) {
                    setState(() {
                      _month = v;
                      // 超出当月天数的日回退到月末
                      final max = _daysInMonth(_y, _m);
                      if (_d > max) _day = '$max';
                    });
                  }
                }),
          );
          final dayField = _SelectField(
            value: _day.isEmpty ? null : '$_day 日',
            placeholder: '日期',
            invalid: _submitAttempted && errors['day']!.isNotEmpty,
            onTap: () =>
                _pickOption(
                  options: dayOptions,
                  format: (v) => '$v 日',
                  selected: _day,
                ).then((v) {
                  if (v != null) setState(() => _day = v);
                }),
          );
          // 窄屏或大字号时，年月日三格并排一定放不下（一加 Ace 3 Pro
          // 等机型会出现「1…」「2…」）。窄于 300 时改为年份独占一行、
          // 月日各半行，其余机型按 4:3:3 分配宽度，年份更宽裕。
          final narrow = constraints.maxWidth < 300;
          if (narrow) {
            return Column(
              children: [
                _yearBox(yearBad),
                const SizedBox(height: MjGrid.s2),
                Row(
                  children: [
                    Expanded(child: monthField),
                    const SizedBox(width: MjGrid.s2),
                    Expanded(child: dayField),
                  ],
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 4, child: _yearBox(yearBad)),
              const SizedBox(width: MjGrid.s2),
              Expanded(flex: 3, child: monthField),
              const SizedBox(width: MjGrid.s2),
              Expanded(flex: 3, child: dayField),
            ],
          );
        },
      ),
      for (final e in ['year', 'month', 'day'])
        if (_submitAttempted && errors[e]!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: MjGrid.s2),
            child: Text(
              '✕ ${errors[e]}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.error,
              ),
            ),
          ),
      if (_leapMonth && _calendar == 'lunar' && !_leapAvailable)
        Padding(
          padding: const EdgeInsets.only(top: MjGrid.s2),
          child: Text(
            '该年该月没有闰月，按普通月份排盘。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
        ),
      if (_calendarPreview != null) ...[
        const SizedBox(height: MjGrid.s2),
        _calendarPreviewBar(_calendarPreview!),
      ],
      const SizedBox(height: MjGrid.s4),
    ];
  }

  Widget _quickFillBar() {
    final history = AppScope.maybeOf(context)?.history ?? const <BirthInfo>[];
    Widget chip(String label, VoidCallback onTap) => GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.28)),
          color: MjColors.goldBright.withValues(alpha: 0.06),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            color: MjColors.goldBright,
          ),
        ),
      ),
    );
    return Wrap(
      spacing: MjGrid.s2,
      runSpacing: MjGrid.s2,
      children: [
        chip('此刻', _fillNow),
        chip('男命示例', () => _fillSample(male: true)),
        chip('女命示例', () => _fillSample(male: false)),
        if (history.isNotEmpty) chip('从历史填入', _fillFromHistory),
      ],
    );
  }

  Widget _calendarPreviewBar(_BirthCalendarPreview p) {
    return Container(
      key: const ValueKey('birth-calendar-preview'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s3,
        vertical: MjGrid.s2,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: MjColors.goldBright.withValues(alpha: 0.06),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.counterpart,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.goldBright,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${p.lunarText} · ${p.solarText}',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '生肖${p.shengxiao} · 年柱${p.yearPillar} · ${p.jieqi} · ${p.xingzuo}座',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _calChip(String label, String cal) {
    final active = _calendar == cal;
    return GestureDetector(
      onTap: () => setState(() {
        _calendar = cal;
        if (cal == 'solar') _leapMonth = false;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active
                ? MjColors.goldLine.withValues(alpha: 0.4)
                : MjColors.goldLine.withValues(alpha: 0.18),
          ),
          color: active ? MjColors.goldBright.withValues(alpha: 0.16) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 11,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? MjColors.goldBright : MjColors.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _leapChip() {
    final enabled = _leapAvailable;
    return GestureDetector(
      onTap: enabled ? () => setState(() => _leapMonth = !_leapMonth) : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(5),
                border: Border.all(
                  color: _leapMonth
                      ? MjColors.goldLine
                      : MjColors.goldLine.withValues(alpha: 0.18),
                ),
                color: _leapMonth
                    ? MjColors.goldBright.withValues(alpha: 0.16)
                    : null,
              ),
              child: _leapMonth
                  ? Icon(Icons.check, size: 11, color: MjColors.goldBright)
                  : null,
            ),
            const SizedBox(width: MjGrid.s1),
            Text(
              '闰月',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                color: MjColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _placeField() => [
    _label('出生地点（用于校正当地太阳时）'),
    _SelectField(
      value: _province.isEmpty
          ? null
          : (_city.isEmpty ? _province : '$_province · $_city'),
      placeholder: '选择省份 / 城市',
      onTap: _pickPlace,
    ),
    const SizedBox(height: MjGrid.s2),
    if (_province.isNotEmpty) ...[
      Text(
        '${_city.isEmpty ? '（请选择城市）' : _city} · '
        '经度 ${_longitude.toStringAsFixed(1)}°E · '
        '真太阳时 ${formatTrueSolarClock(_solarPreview)}'
        '（校正 ${offsetSign(_solarPreview.totalCorrectionMinutes.round())} 分钟）',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 12,
          color: MjColors.textSecondary,
        ),
      ),
      const SizedBox(height: MjGrid.s2),
      _solarOffsetBadge(),
    ] else
      Text(
        '* 「真太阳时」会按出生地自动校正；不填出生地时，按北京时间排盘',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 12,
          color: MjColors.textMuted,
        ),
      ),
    const SizedBox(height: MjGrid.s4),
  ];

  List<Widget> _timeField() {
    final solar = _solarPreview;
    return [
      _label('出生时间（北京时间）'),
      Opacity(
        opacity: _unknownTime ? 0.45 : 1,
        child: IgnorePointer(
          ignoring: _unknownTime,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SelectField(
                      value: '${_clockHour.padLeft(2, '0')}时',
                      onTap: () =>
                          _pickOption(
                            options: List.generate(24, (i) => '$i'),
                            format: (v) => '${v.padLeft(2, '0')}时',
                            selected: _clockHour,
                            hint: (v) => v == '0' || v == '23' ? '晚子时' : null,
                          ).then((v) {
                            if (v != null) setState(() => _clockHour = v);
                          }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: MjGrid.s2),
                    child: Text(
                      ':',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 16,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _SelectField(
                      value: '${_clockMinute.padLeft(2, '0')}分',
                      onTap: () =>
                          _pickOption(
                            options: List.generate(60, (i) => '$i'),
                            format: (v) => '${v.padLeft(2, '0')}分',
                            selected: _clockMinute,
                          ).then((v) {
                            if (v != null) setState(() => _clockMinute = v);
                          }),
                    ),
                  ),
                  const SizedBox(width: MjGrid.s2),
                  GestureDetector(
                    onTap: () {
                      final n = DateTime.now();
                      setState(() {
                        _clockHour = '${n.hour}';
                        _clockMinute = '${n.minute}';
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: MjColors.goldLine.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        '此刻',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13,
                          color: MjColors.goldBright,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s2),
              Center(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '真太阳时 → ',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          color: MjColors.textMuted,
                        ),
                      ),
                      TextSpan(
                        text: '${_shichenNames[solar.branch]}时',
                        style: TextStyle(
                          fontFamily: MjFont.serif,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: MjColors.goldBright,
                        ),
                      ),
                      TextSpan(
                        text: '（${kTimeRanges[solar.branch]}）',
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          color: MjColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: MjGrid.s2),
      _checkRow(
        checked: _unknownTime,
        onChanged: (v) => setState(() => _unknownTime = v),
        label: '不知道出生时间，以子时（23:00–01:00）起盘',
      ),
      if (_unknownTime) ...[
        const SizedBox(height: MjGrid.s2),
        Container(
          key: const ValueKey('birth-unknown-time-help'),
          padding: const EdgeInsets.all(MjGrid.s3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: MjColors.goldBright.withValues(alpha: 0.06),
            border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.28)),
          ),
          child: Text(
            MjUxCopy.birthUnknownTimeHelp,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              height: 1.55,
              color: MjColors.textSecondary,
            ),
          ),
        ),
      ],
      const SizedBox(height: MjGrid.s4),
    ];
  }

  List<Widget> _genderField() => [
    _label('性别'),
    Row(
      children: [
        Expanded(child: _genderButton('male', '♂ 男')),
        const SizedBox(width: MjGrid.s3),
        Expanded(child: _genderButton('female', '♀ 女')),
      ],
    ),
    const SizedBox(height: MjGrid.s2),
    Text(
      '性别会影响十年运的排法方向，请按实际情况选择',
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: 11,
        color: MjColors.textMuted,
      ),
    ),
    const SizedBox(height: MjGrid.s4),
  ];

  Widget _genderButton(String gender, String label) {
    final active = _gender == gender;
    return GestureDetector(
      onTap: () => setState(() => _gender = gender),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: MjGrid.s3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active
                ? MjColors.goldLine.withValues(alpha: 0.6)
                : MjColors.goldLine.withValues(alpha: 0.18),
          ),
          color: active
              ? MjColors.goldBright.withValues(alpha: 0.08)
              : MjColors.goldBright.withValues(alpha: 0.02),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 15,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? MjColors.goldBright : MjColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _checkRow({
    required bool checked,
    required ValueChanged<bool> onChanged,
    required String label,
  }) => GestureDetector(
    onTap: () => onChanged(!checked),
    child: Row(
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: checked
                  ? MjColors.goldLine
                  : MjColors.goldLine.withValues(alpha: 0.18),
            ),
            color: checked ? MjColors.goldBright.withValues(alpha: 0.16) : null,
          ),
          child: checked
              ? Icon(Icons.check, size: 12, color: MjColors.goldBright)
              : null,
        ),
        const SizedBox(width: MjGrid.s2),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textMuted,
            ),
          ),
        ),
      ],
    ),
  );

  // ── 小部件 ────────────────────────────────────────────────
  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: MjGrid.s2),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: 13,
        letterSpacing: 0.6,
        color: MjColors.textSecondary,
      ),
    ),
  );

  InputDecoration _inputDecoration(String hint) => InputDecoration(
    isDense: true,
    hintText: hint,
    hintStyle: TextStyle(color: MjColors.textMuted),
    filled: true,
    fillColor: MjColors.goldBright.withValues(alpha: 0.03),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: MjColors.goldLine.withValues(alpha: 0.25)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: MjColors.goldLine),
    ),
  );

  Widget _yearBox(bool invalid) => TextField(
    keyboardType: TextInputType.number,
    textInputAction: TextInputAction.done,
    inputFormatters: [
      FilteringTextInputFormatter.digitsOnly,
      LengthLimitingTextInputFormatter(4),
    ],
    onChanged: (v) => setState(() => _year = v),
    onSubmitted: (_) => FocusScope.of(context).unfocus(),
    controller: _yearCtrl,
    style: TextStyle(
      fontFamily: MjFont.sans,
      fontSize: 15,
      fontFeatures: MjFont.tabularNums,
      color: invalid ? MjColors.error : MjColors.textPrimary,
    ),
    textAlign: TextAlign.center,
    decoration: _inputDecoration('1990'),
  );

  int _daysInMonth(int y, int m) {
    if (y <= 0 || m <= 0) return 31;
    final next = m == 12 ? DateTime(y + 1, 1, 1) : DateTime(y, m + 1, 1);
    return next.difference(DateTime(y, m, 1)).inDays;
  }

  String offsetSign(int minutes) => '${minutes > 0 ? '+' : ''}$minutes';

  Widget _solarOffsetBadge() {
    final lonDeltaMin = ((_longitude - 120) * 4).round();
    final faster = lonDeltaMin > 0;
    final slower = lonDeltaMin < 0;
    final pace = faster
        ? '较北京时间快 ${lonDeltaMin.abs()} 分钟'
        : slower
        ? '较北京时间慢 ${lonDeltaMin.abs()} 分钟'
        : '与北京时间经度一致';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: MjColors.goldBright.withValues(alpha: 0.08),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.3)),
      ),
      child: Text(
        '东经 ${_longitude.toStringAsFixed(2)}° · $pace',
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 11.5,
          color: MjColors.goldBright,
        ),
      ),
    );
  }

  // ── 选择弹层 ──────────────────────────────────────────────
  Future<String?> _pickOption({
    required List<String> options,
    required String Function(String) format,
    required String selected,
    String? Function(String)? hint,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.62,
            ),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: MjGrid.s3),
              itemCount: options.length,
              itemBuilder: (ctx, i) {
                final v = options[i];
                final isSel = v == selected;
                return ListTile(
                  dense: true,
                  title: Text(
                    format(v),
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 15,
                      fontFeatures: MjFont.tabularNums,
                      color: isSel ? MjColors.goldBright : MjColors.textPrimary,
                    ),
                  ),
                  subtitle: hint != null && hint(v) != null
                      ? Text(
                          hint(v)!,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 11,
                            color: MjColors.goldBright,
                          ),
                        )
                      : null,
                  trailing: isSel
                      ? Icon(Icons.check, size: 16, color: MjColors.goldBright)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(v),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickPlace() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => MjGlassSheet(
        padding: EdgeInsets.zero,
        child: MjPlaceSheet(
          initialProvince: _province,
          initialCity: _city,
          onPicked: (prov, city, lon) {
            setState(() {
              _province = prov;
              _city = city;
              _longitude = lon;
            });
          },
        ),
      ),
    );
  }
}

// ── 下拉字段（触发器外观，对齐网页 InkSelect 的输入框形态）────────
class _SelectField extends StatelessWidget {
  const _SelectField({
    required this.onTap,
    this.value,
    this.placeholder = '请选择',
    this.invalid = false,
  });

  final VoidCallback onTap;
  final String? value;
  final String placeholder;
  final bool invalid;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: invalid
                ? MjColors.error
                : MjColors.goldLine.withValues(alpha: 0.25),
          ),
          color: MjColors.goldBright.withValues(alpha: 0.03),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value ?? placeholder,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 15,
                  fontFeatures: MjFont.tabularNums,
                  color: value != null
                      ? (invalid ? MjColors.error : MjColors.textPrimary)
                      : MjColors.textMuted,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.expand_more, size: 16, color: MjColors.textMuted),
          ],
        ),
      ),
    );
  }
}

// ── 出生地两级选择弹层（省 → 市 + 搜索，对齐网页 PlacePicker）──────
class MjPlaceSheet extends StatefulWidget {
  const MjPlaceSheet({
    required this.initialProvince,
    required this.initialCity,
    required this.onPicked,
  });

  final String initialProvince;
  final String initialCity;
  final void Function(String province, String city, double longitude) onPicked;

  @override
  State<MjPlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<MjPlaceSheet> {
  String? _province;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _province = widget.initialProvince.isEmpty ? null : widget.initialProvince;
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.82;
    return SizedBox(
      height: height,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: MjGrid.s3),
            // 标题 / 返回
            Row(
              children: [
                const SizedBox(width: MjGrid.s4),
                if (_province != null)
                  GestureDetector(
                    onTap: () => setState(() => _province = null),
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 16,
                      color: MjColors.textSecondary,
                    ),
                  ),
                Expanded(
                  child: Center(
                    child: Text(
                      _province == null ? '选择省份' : '$_province · 选择城市',
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 16,
                        color: MjColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: MjGrid.s4),
                    child: Icon(
                      Icons.close,
                      size: 18,
                      color: MjColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(MjGrid.s4),
              child: Text(
                'BIRTHPLACE · 真太阳时',
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 10,
                  letterSpacing: 3,
                  color: MjColors.textMuted,
                ),
              ),
            ),
            // 搜索框
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: MjGrid.s4),
              child: TextField(
                onChanged: (v) => setState(() => _query = v.trim()),
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 14,
                  color: MjColors.textPrimary,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(
                    Icons.search,
                    size: 16,
                    color: MjColors.textMuted,
                  ),
                  hintText: _province == null
                      ? '搜索省份或城市（中文 / 拼音）'
                      : '搜索城市（中文 / 拼音）',
                  hintStyle: TextStyle(color: MjColors.textMuted),
                  filled: true,
                  fillColor: MjColors.goldBright.withValues(alpha: 0.04),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: MjColors.goldLine.withValues(alpha: 0.2),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: MjColors.goldLine),
                  ),
                ),
              ),
            ),
            const SizedBox(height: MjGrid.s2),
            if (_query.isEmpty) _hotCityBar(),
            Expanded(child: _buildList()),
          ],
        ),
      ),
    );
  }

  static const List<(String, String)> _hotCities = [
    ('北京市', '北京'),
    ('上海市', '上海'),
    ('广东省', '广州'),
    ('广东省', '深圳'),
    ('四川省', '成都'),
    ('浙江省', '杭州'),
    ('湖北省', '武汉'),
    ('陕西省', '西安'),
    ('香港特别行政区', '香港'),
    ('台湾省', '台北'),
  ];

  Widget _hotCityBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(MjGrid.s4, 0, MjGrid.s4, MjGrid.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '热门城市',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s2),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final hot in _hotCities)
                GestureDetector(
                  onTap: () {
                    final city = _lookupCity(hot.$1, hot.$2);
                    if (city == null) return;
                    widget.onPicked(hot.$1, city.name, city.longitude);
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: MjColors.goldLine.withValues(alpha: 0.28),
                      ),
                      color: MjColors.goldBright.withValues(alpha: 0.06),
                    ),
                    child: Text(
                      hot.$2,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.goldBright,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  MjCity? _lookupCity(String province, String city) {
    for (final p in kProvinces) {
      if (p.name != province) continue;
      for (final c in p.cities) {
        if (c.name == city) return c;
      }
    }
    return null;
  }

  Widget _buildList() {
    final q = _query;

    // 跨省搜索：直接匹配城市名（中文 / 拼音 / 首字母）
    if (q.isNotEmpty && _province == null) {
      final hits = <(MjProvince, MjCity)>[];
      for (final p in kProvinces) {
        if (placeMatchesQuery(p.name, q)) {
          for (final c in p.cities) {
            hits.add((p, c));
          }
        } else {
          for (final c in p.cities) {
            if (placeMatchesQuery(c.name, q)) hits.add((p, c));
          }
        }
      }
      if (hits.isEmpty) return _empty('没有匹配的城市');
      return ListView.builder(
        itemCount: hits.length,
        itemBuilder: (ctx, i) {
          final (p, c) = hits[i];
          return _cityTile(p.name, c, subtitle: '${p.name} · ${c.longitude}°E');
        },
      );
    }

    if (_province == null) {
      final provs = q.isEmpty
          ? kProvinces
          : kProvinces.where((p) => placeMatchesQuery(p.name, q)).toList();
      if (provs.isEmpty) return _empty('没有匹配的省份');
      return ListView.builder(
        itemCount: provs.length,
        itemBuilder: (ctx, i) {
          final p = provs[i];
          return ListTile(
            dense: true,
            title: Text(
              p.name,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 15,
                color: p.name == widget.initialProvince
                    ? MjColors.goldBright
                    : MjColors.textPrimary,
              ),
            ),
            trailing: Icon(
              Icons.chevron_right,
              size: 16,
              color: MjColors.textMuted,
            ),
            onTap: () => setState(() {
              _province = p.name;
              _query = '';
            }),
          );
        },
      );
    }

    final prov = kProvinces.firstWhere(
      (p) => p.name == _province,
      orElse: () => kProvinces.first,
    );
    final cities = q.isEmpty
        ? prov.cities
        : prov.cities.where((c) => placeMatchesQuery(c.name, q)).toList();
    if (cities.isEmpty) return _empty('没有匹配的城市');
    return ListView.builder(
      itemCount: cities.length,
      itemBuilder: (ctx, i) =>
          _cityTile(prov.name, cities[i], subtitle: '${cities[i].longitude}°E'),
    );
  }

  Widget _cityTile(String provName, MjCity c, {String? subtitle}) {
    final isSel =
        provName == widget.initialProvince && c.name == widget.initialCity;
    return ListTile(
      dense: true,
      title: Text(
        c.name,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 15,
          color: isSel ? MjColors.goldBright : MjColors.textPrimary,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                fontFeatures: MjFont.tabularNums,
                color: MjColors.textMuted,
              ),
            )
          : null,
      trailing: isSel
          ? Icon(Icons.check, size: 16, color: MjColors.goldBright)
          : null,
      onTap: () {
        widget.onPicked(provName, c.name, c.longitude);
        Navigator.of(context).pop();
      },
    );
  }

  Widget _empty(String text) => Center(
    child: Text(
      text,
      style: TextStyle(
        fontFamily: MjFont.sans,
        fontSize: 13,
        color: MjColors.textMuted,
      ),
    ),
  );
}

/// 出生地选择弹层的公开入口（卜卦页、音乐地区等场景复用）。
///
/// 返回 (省, 市, 经度)；用户关闭弹层返回 null。
Future<(String, String, double)?> showMjPlacePicker(
  BuildContext context, {
  String province = '',
  String city = '',
}) {
  return showModalBottomSheet<(String, String, double)>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => MjGlassSheet(
      padding: EdgeInsets.zero,
      child: MjPlaceSheet(
        initialProvince: province,
        initialCity: city,
        onPicked: (p, c, lon) {
          Navigator.of(ctx).pop((p, c, lon));
        },
      ),
    ),
  );
}

class _BirthCalendarPreview {
  const _BirthCalendarPreview({
    required this.counterpart,
    required this.solarText,
    required this.lunarText,
    required this.shengxiao,
    required this.yearPillar,
    required this.jieqi,
    required this.xingzuo,
  });

  final String counterpart;
  final String solarText;
  final String lunarText;
  final String shengxiao;
  final String yearPillar;
  final String jieqi;
  final String xingzuo;
}
