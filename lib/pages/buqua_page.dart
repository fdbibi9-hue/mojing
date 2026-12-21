/// /buqua — 紫微卜卦（网页端 1:1 对齐）。
///
/// 以问事当下的时间起一张紫微盘，按所问之事取用神宫，直看用神宫与三方四正，
/// 来因宫辅参。分析与追问调 /api/shushu/ziwei-buqua。
library;

import 'package:flutter/material.dart';

import '../design/tokens.dart';
import '../engine/iztro/chart_builder.dart';
import '../engine/iztro/constants.dart' show kHeavenlyStems;
import '../engine/solar_time.dart';
import '../engine/types.dart';
import '../remote/ai_api.dart';
import '../data/local_templates.dart';
import '../state/app_state.dart';
import '../state/stores.dart';
import '../widgets/birth_form.dart' show showMjPlacePicker;
import '../widgets/method_intro.dart';
import '../widgets/interpret_mode_bar.dart';
import '../widgets/interpret_result.dart';
import '../widgets/page_shell.dart';
import '../widgets/surface.dart';
import '../widgets/states.dart';

/// 问事类别 → 用神宫（与网页 lib/ziwei/horary.ts 的 HORARY_CATEGORIES 同表）。
const List<({String id, String label, String palace, String hint})>
    kHoraryCategories = [
  (id: 'career', label: '事业 · 工作', palace: '官禄', hint: '求职、升迁、项目、合作方向'),
  (id: 'wealth', label: '财运 · 交易', palace: '财帛', hint: '收入、投资、买卖、回款'),
  (id: 'love', label: '感情 · 婚姻', palace: '夫妻', hint: '关系走向、相处、复合'),
  (id: 'health', label: '健康 · 疾病', palace: '疾厄', hint: '身心状态、调养节奏'),
  (id: 'travel', label: '出行 · 搬迁', palace: '迁移', hint: '远行、出差、搬家、异地'),
  (id: 'study', label: '考试 · 学业', palace: '官禄', hint: '考试、进修、文书、面试'),
  (id: 'lost', label: '寻物 · 失物', palace: '田宅', hint: '物品方位、遗失、找回线索'),
  (id: 'family', label: '家宅 · 房产', palace: '田宅', hint: '买房、租房、家庭事务'),
  (id: 'people', label: '人际 · 合作', palace: '仆役', hint: '朋友、同事、合伙、贵人'),
  (id: 'other', label: '其他', palace: '命宫', hint: '未归类的问题，以命宫为用神'),
];

class BuquaPage extends StatefulWidget {
  const BuquaPage({super.key});

  @override
  State<BuquaPage> createState() => _BuquaPageState();
}

class _BuquaPageState extends State<BuquaPage> {
  final TextEditingController _question = TextEditingController();
  String _category = 'career';
  String _gender = 'male';
  String _province = '';
  String _city = '';
  double? _longitude;

  ({DateTime at, double? longitude})? _castMeta;
  ZiweiChart? _chart;
  String? _error;
  bool _casting = false;

  final InterpretCache _interp = InterpretCache();

  /// 解读档位（本地 / 快速 / 完整）
  InterpretMode _mode = InterpretMode.quick;
  final TextEditingController _followUp = TextEditingController();

  @override
  void dispose() {
    _question.dispose();
    _followUp.dispose();
    super.dispose();
  }

  Future<void> _cast() async {
    final state = AppScope.read(context);
    if (_question.text.trim().isEmpty) {
      setState(() => _error = '请写下要问的事（一句话即可）。');
      return;
    }
    if (_province.isEmpty) {
      setState(() => _error = '请选择问事地点，用于真太阳时校正。');
      return;
    }
    final now = DateTime.now();
    setState(() {
      _casting = true;
      _error = null;
    });
    try {
      final solar = calculateTrueSolarTime(
        year: now.year,
        month: now.month,
        day: now.day,
        clockHour: now.hour,
        clockMinute: now.minute,
        longitude: _longitude,
      );
      var y = now.year, m = now.month, d = now.day;
      final dayOffset = resolveZiweiDayOffset(solar);
      if (dayOffset != 0) {
        final shifted = shiftGregorianDate(
            MjGregorianDate(year: y, month: m, day: d), dayOffset);
        y = shifted.year;
        m = shifted.month;
        d = shifted.day;
      }
      final chart = generateChart(
        BirthInfo(
          year: y,
          month: m,
          day: d,
          hour: solar.branch,
          gender: _gender,
          province: _province,
          city: _city,
          longitude: _longitude,
        ),
        lunar: state.lunar,
        now: now,
        options: ChartOptions(leapMonth: state.leapPolicy),
      );
      setState(() {
        _chart = chart;
        _castMeta = (at: now, longitude: _longitude);
        _casting = false;
        _interp.clear();
      });
    } catch (e) {
      setState(() {
        _error = '起盘失败：$e';
        _casting = false;
      });
    }
  }

  Future<void> _ask({String? question}) async {
    final state = AppScope.read(context);
    final chart = _chart;
    final meta = _castMeta;
    if (chart == null || meta == null) return;
    final m = _mode;
    final category = kHoraryCategories.firstWhere((c) => c.id == _category);
    if (m == InterpretMode.local) {
      final localText = _localTemplate();
      setState(() => _interp.setSuccess(m, localText));
      AiHistoryStore.add(
        method: 'buqua',
        title: '紫微卜卦',
        mode: 'local',
        text: localText,
        scope: state.user?.id ?? 'guest',
      );
      return;
    }
    final prev = _interp.textFor(m) ?? '';
    setState(() {
      _interp.setBusy(m, true);
      _interp.setError(m, null);
    });
    final at = meta.at;
    String pad(int v) => v.toString().padLeft(2, '0');
    final reqId = _interp.requestIdFor(m, newRequestId);
    var ok = false;
    try {
      final res = await const AiApi().ziweiBuqua(
        token: state.token ?? '',
        datetime:
            '${at.year}-${pad(at.month)}-${pad(at.day)}T${pad(at.hour)}:${pad(at.minute)}',
        city: _city.isEmpty ? null : _city,
        longitude: meta.longitude,
        gender: _gender,
        question: question ??
            _question.text
                .trim()
                .substring(0, _question.text.trim().length.clamp(0, 240)),
        category: category.id,
        mode: m,
        requestId: reqId,
        history: question != null && prev.isNotEmpty
            ? [
                {'role': 'assistant', 'content': prev},
              ]
            : null,
        onProgress: (p) {
          if (mounted && _interp.isBusy(m)) {
            setState(() => _interp.setProgress(m, p));
          }
        },
      );
      if (!mounted || _chart != chart || _castMeta != meta) return;
      ok = res.error == null;
      setState(() {
        if (res.error != null) {
          _interp.setError(m, res.error);
        } else {
          _interp.setSuccess(
            m,
            question != null && prev.isNotEmpty
                ? '$prev\n\n—— 追问 ——\n${res.text}'
                : res.text,
          );
        }
      });
      if (res.error == null) {
        AiHistoryStore.add(
          method: 'buqua',
          title: '紫微卜卦',
          mode: m.key,
          text: res.text,
          scope: state.user?.id ?? 'guest',
        );
      }
    } catch (e) {
      if (mounted && _chart == chart) {
        setState(() => _interp.setError(m, friendlyAiError(e, fallback: '解卦暂时未完成，请稍后再试。')));
      }
    } finally {
      if (mounted) {
        setState(() => _interp.finish(m, reqId, success: ok));
      }
    }
  }

  /// 本地模板（离线，不耗积分）：问事时刻的长文盘面模板（≥1000 字）。
  String _localTemplate() {
    final cat = kHoraryCategories.firstWhere((x) => x.id == _category);
    final at = _castMeta!.at;
    String pad(int v) => v.toString().padLeft(2, '0');
    return ziweiLocalText(
      _chart!,
      title: '紫微卜卦',
      intro: '所问：${cat.label}（用神宫：${cat.palace}）；问事时刻：'
          '${at.year}-${pad(at.month)}-${pad(at.day)} ${pad(at.hour)}:${pad(at.minute)}。',
    );
  }

  /// 切换解读档位：已解读过的档位直接显示缓存，不重复请求/扣费。
  void _switchMode(InterpretMode m) {
    if (_mode == m) return;
    setState(() => _mode = m);
    if (_interp.textFor(m) == null &&
        _interp.errorFor(m) == null &&
        !_interp.isBusy(m)) {
      _ask();
    }
  }

  @override
  Widget build(BuildContext context) {
    final category =
        kHoraryCategories.firstWhere((c) => c.id == _category);
    final analysis = _interp.textFor(_mode) ?? '';
    final analysisError = _interp.errorFor(_mode);
    final analyzing = _interp.isBusy(_mode);

    return MjPageShell(
      title: '紫微卜卦',
      subtitle: '卜卦 · 一事一占 · 当下取象',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const MethodIntroCard(methodId: 'buqua', name: '紫微卜卦', subtitle: '一事一占 · 当下取象'),
          Text(
            '以问事当下的时间起一张紫微盘，不推大限流年；取用神宫直看，来因宫辅参。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.7,
                color: MjColors.textSecondary),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 所问何事 ──
          Text('所问何事',
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  color: MjColors.textSecondary)),
          const SizedBox(height: MjGrid.s2),
          TextField(
            controller: _question,
            maxLength: 240,
            minLines: 2,
            maxLines: 4,
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13.5,
                color: MjColors.textPrimary),
            decoration: InputDecoration(
              hintText: '想问什么？写具体一点，例如：这三个月内换工作顺利吗？',
              hintStyle: TextStyle(color: MjColors.textMuted),
              filled: true,
              fillColor: MjColors.goldBright.withValues(alpha: 0.03),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide:
                    BorderSide(color: MjColors.goldLine.withValues(alpha: 0.25)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: MjColors.goldLine),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s3),

          // ── 问事类别 ──
          Text('问事类别 · 决定用神宫',
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12,
                  color: MjColors.textMuted)),
          const SizedBox(height: MjGrid.s2),
          Wrap(
            spacing: MjGrid.s2,
            runSpacing: MjGrid.s2,
            children: [
              for (final c in kHoraryCategories)
                _chip(c.label, _category == c.id, () {
                  setState(() => _category = c.id);
                }),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          Text(
            '用神宫：${category.palace}宫 — ${category.hint}',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 12,
                color: MjColors.goldBright),
          ),
          const SizedBox(height: MjGrid.s3),

          // ── 性别与地点 ──
          Row(
            children: [
              Text('性别',
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.textMuted)),
              const SizedBox(width: MjGrid.s2),
              for (final g in const [('male', '男'), ('female', '女')])
                Padding(
                  padding: const EdgeInsets.only(right: MjGrid.s2),
                  child: _chip(g.$2, _gender == g.$1,
                      () => setState(() => _gender = g.$1)),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s2),
          GestureDetector(
            onTap: () async {
              final picked = await showMjPlacePicker(
                context,
                province: _province,
                city: _city,
              );
              if (picked != null) {
                setState(() {
                  _province = picked.$1;
                  _city = picked.$2;
                  _longitude = picked.$3;
                });
              }
            },
            child: Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.25)),
                color: MjColors.goldBright.withValues(alpha: 0.03),
              ),
              child: Text(
                _province.isEmpty
                    ? '问事地点（用于真太阳时校正）'
                    : '$_province · $_city · ${_longitude?.toStringAsFixed(1)}°E',
                style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 14,
                    color: _province.isEmpty
                        ? MjColors.textMuted
                        : MjColors.textPrimary),
              ),
            ),
          ),
          const SizedBox(height: MjGrid.s4),

          // ── 起卦 ──
          MjPillButton(
            label: _casting ? '起盘中…' : '起卦',
            onPressed: _casting ? null : _cast,
            expand: true,
          ),
          if (_error != null) ...[
            const SizedBox(height: MjGrid.s3),
            MjNotice(text: _error!, tone: MjNoticeTone.error),
          ],

          // ── 结果 ──
          if (_chart != null && _castMeta != null) ...[
            const SizedBox(height: MjGrid.s5),
            _focusSection(category),
            const SizedBox(height: MjGrid.s4),
            InterpretModeBar(
              mode: _mode,
              onChanged: (m) => _switchMode(m),
              system: 'standard',
              rewards: AppScope.read(context).rewards,
              fullEnabled: false,
              fullHint: '紫微卜卦暂未收录完整口径资料',
            ),
            const SizedBox(height: MjGrid.s3),
            MjPillButton(
              label: analyzing
                  ? '解卦中…'
                  : (analysisError != null
                      ? '重试解卦 · 不扣积分'
                      : _mode == InterpretMode.local
                          ? '查看本地模板 · 免费'
                          : 'AI 解卦 · ${interpretCostLabel('standard', _mode, AppScope.read(context).rewards)}'),
              onPressed: analyzing
                  ? null
                  : () => _ask(),
              expand: true,
              filled: false,
            ),
            if (analysisError != null) ...[
              const SizedBox(height: MjGrid.s3),
              MjNotice(text: analysisError, tone: MjNoticeTone.error),
            ],
            if (analyzing) ...[
              const SizedBox(height: MjGrid.s3),
              InterpretProgressCard(
                progress: _interp.progressFor(_mode),
                mode: _mode,
                label: '紫微卜卦 · AI 解卦生成中',
              ),
            ],
            if (analysis.isNotEmpty) ...[
              const SizedBox(height: MjGrid.s4),
              InterpretResultCard(
                title: '紫微卜卦 · ${_mode.label}',
                text: analysis,
              ),
              const SizedBox(height: MjGrid.s3),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _followUp,
                      style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 13.5,
                          color: MjColors.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '针对这件事继续追问…',
                        hintStyle: TextStyle(color: MjColors.textMuted),
                        filled: true,
                        fillColor:
                            MjColors.goldBright.withValues(alpha: 0.03),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                              color: MjColors.goldLine
                                  .withValues(alpha: 0.25)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: MjColors.goldLine),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: MjGrid.s2),
                  GestureDetector(
                    onTap: analyzing || _followUp.text.trim().isEmpty
                        ? null
                        : () {
                            final q = _followUp.text.trim();
                            _followUp.clear();
                            _ask(question: q);
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color:
                            MjColors.goldBright.withValues(alpha: 0.14),
                        border: Border.all(
                            color: MjColors.goldLine
                                .withValues(alpha: 0.4)),
                      ),
                      child: Text('追问',
                          style: TextStyle(
                              fontFamily: MjFont.sans,
                              fontSize: 13,
                              color: MjColors.goldBright)),
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: MjGrid.s6),
          Text(
            '【口径】紫微卜卦为新近流行的术数取象，各家用法不一；'
            '本页采用「时间起盘 + 直看用神宫 + 来因宫辅参」。'
            '内容仅供传统文化研究与娱乐参考，不构成任何决策建议。',
            style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 11,
                height: 1.7,
                color: MjColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? MjColors.goldLine.withValues(alpha: 0.55)
                  : MjColors.goldLine.withValues(alpha: 0.2),
            ),
            color: active ? MjColors.goldBright.withValues(alpha: 0.14) : null,
          ),
          child: Text(label,
              style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 12.5,
                  fontWeight:
                      active ? FontWeight.w600 : FontWeight.w400,
                  color: active
                      ? MjColors.goldBright
                      : MjColors.textSecondary)),
        ),
      );

  /// 用神宫 + 三方四正 + 来因宫。
  Widget _focusSection(({String id, String label, String palace, String hint})
      category) {
    final chart = _chart!;
    Palace? focus;
    for (final p in chart.palaces) {
      if (p.name == category.palace) {
        focus = p;
        break;
      }
    }
    if (focus == null) {
      return MjNotice(text: '没有找到用神宫', tone: MjNoticeTone.error);
    }

    Palace? byBranch(int b) {
      final key = ((b % 12) + 12) % 12;
      for (final p in chart.palaces) {
        if (p.branch == key) return p;
      }
      return null;
    }

    final ring = [
      ('对宫', byBranch(focus.branch + 6)),
      ('官禄位', byBranch(focus.branch + 4)),
      ('财帛位', byBranch(focus.branch + 8)),
    ];

    // 来因宫：宫干 == 年干
    Palace? laiYin;
    for (final p in chart.palaces) {
      if (p.stem == chart.lunarInfo.yearStem) {
        laiYin = p;
        break;
      }
    }

    String starsOf(Palace? p) {
      if (p == null) return '—';
      final main = p.stars.where((s) => s.type == 'major').map((s) => s.name);
      return main.isEmpty ? '空宫（借对宫）' : main.join(' · ');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '所问：${_question.text.trim().isEmpty ? '未填写具体问题，按用神宫取象。' : _question.text.trim()}',
          style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              height: 1.6,
              color: MjColors.textSecondary),
        ),
        const SizedBox(height: MjGrid.s2),
        Text(
          '起卦于 ${_castMeta!.at.year}-${_castMeta!.at.month}-${_castMeta!.at.day} '
          '${_castMeta!.at.hour}:${_castMeta!.at.minute.toString().padLeft(2, '0')}',
          style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11,
              color: MjColors.textMuted),
        ),
        const SizedBox(height: MjGrid.s3),
        MjPaperCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('用神宫 · ${focus.name}（${kHeavenlyStems[focus.stem]}）',
                  style: TextStyle(
                      fontFamily: MjFont.serif,
                      fontSize: 16,
                      color: MjColors.goldBright)),
              const SizedBox(height: MjGrid.s2),
              Text(starsOf(focus),
                  style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 14,
                      height: 1.6,
                      color: MjColors.textPrimary)),
              const SizedBox(height: MjGrid.s3),
              for (final (label, p) in ring) ...[
                Text('$label · ${p?.name ?? '—'}',
                    style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        color: MjColors.textMuted)),
                Text(starsOf(p),
                    style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12.5,
                        color: MjColors.textSecondary)),
                const SizedBox(height: MjGrid.s2),
              ],
              Text(
                '来因宫：${laiYin == null ? '未取到' : '${laiYin.name}（${kHeavenlyStems[laiYin.stem]}）'}',
                style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
