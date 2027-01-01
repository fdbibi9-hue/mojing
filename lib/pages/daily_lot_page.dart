/// 每日灵签 · 墨荆一签。
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/daily_lots.dart';
import '../design/tokens.dart';
import '../state/app_state.dart';
import '../widgets/ink_paper.dart';
import '../widgets/page_shell.dart';
import '../engine/local_conclusion.dart';
import '../widgets/local_conclusion_card.dart';
import '../state/copy_text.dart';

class DailyLotPage extends StatefulWidget {
  const DailyLotPage({super.key});

  @override
  State<DailyLotPage> createState() => _DailyLotPageState();
}

class _DailyLotPageState extends State<DailyLotPage>
    with SingleTickerProviderStateMixin {
  DailyLot? _today;
  DailyLot? _asked;
  bool _drawing = false;
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(vsync: this, duration: MjMotion.panel);
    _restore();
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    final n = await readTodayLotNumber();
    if (!mounted) return;
    if (n != null) {
      setState(() => _today = lotByNumber(n));
      _fade.value = 1;
    }
  }

  Future<void> _drawToday() async {
    if (_drawing) return;
    AppScope.maybeRead(context)?.triggerHaptic();
    setState(() => _drawing = true);
    await Future<void>.delayed(MjMotion.panel);
    final n = drawLotNumber();
    await saveTodayLotNumber(n);
    if (!mounted) return;
    setState(() {
      _today = lotByNumber(n);
      _asked = null;
      _drawing = false;
    });
    await _fade.forward(from: 0);
    if (!mounted) return;
    AppScope.maybeRead(context)?.triggerHaptic(medium: true);
  }

  Future<void> _askAgain() async {
    if (_drawing) return;
    AppScope.maybeRead(context)?.triggerHaptic();
    setState(() => _drawing = true);
    await Future<void>.delayed(MjMotion.micro);
    final n = drawLotNumber(avoid: (_asked ?? _today)?.number);
    if (!mounted) return;
    setState(() {
      _asked = lotByNumber(n);
      _drawing = false;
    });
    await _fade.forward(from: 0);
  }

  Future<void> _copy() async {
    final lot = _asked ?? _today;
    if (lot == null) return;
    await copyToClipboard(lot.toPlainText());
    if (!mounted) return;
    AppScope.maybeRead(context)?.triggerHaptic();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('签文已复制')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _asked ?? _today;
    return MjPageShell(
      title: '每日灵签',
      subtitle: '墨荆一签',
      actions: [
        if (shown != null)
          IconButton(
            tooltip: '一键复制签文',
            onPressed: _copy,
            icon: Icon(Icons.copy_rounded, size: 18, color: MjColors.goldBright),
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MjInkPaper(
            child: Column(
              children: [
                Text(
                  '静心片刻，再求一签',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 18,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '一日一签，问事可再求。签文只作省察，不作决断。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12.5,
                    height: 1.7,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          AnimatedScale(
            scale: _drawing ? MjMotion.pressScale : 1,
            duration: MjMotion.micro,
            curve: MjMotion.softOut,
            child: AnimatedOpacity(
              opacity: _drawing ? 0.55 : 1,
              duration: MjMotion.micro,
              child: shown == null
                  ? _DrawPrompt(onDraw: _drawToday)
                  : FadeTransition(
                      opacity: _fade,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LocalConclusionCard(
                            conclusion: concludeDailyLot(
                              number: shown.number,
                              grade: shown.grade,
                              tip: shown.tip,
                              career: shown.career,
                            ),
                          ),
                          const SizedBox(height: MjGrid.s3),
                          _LotCard(lot: shown, asked: _asked != null),
                        ],
                      ),
                    ),
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          if (shown == null)
            _LotButton(label: '静心抽今日一签', onTap: _drawing ? null : _drawToday)
          else ...[
            if (_asked != null)
              Padding(
                padding: const EdgeInsets.only(bottom: MjGrid.s3),
                child: _LotButton(
                  label: '回到今日正签',
                  filled: false,
                  onTap: () => setState(() => _asked = null),
                ),
              ),
            _LotButton(
              label: '问事再求一签',
              filled: false,
              onTap: _drawing ? null : _askAgain,
            ),
          ],
        ],
      ),
    );
  }
}

class _DrawPrompt extends StatelessWidget {
  const _DrawPrompt({required this.onDraw});

  final VoidCallback onDraw;

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      onTap: onDraw,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              border: Border.all(color: MjColors.goldLine),
              color: MjColors.goldBright.withValues(alpha: 0.08),
            ),
            child: Text(
              '签',
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 28,
                color: MjColors.goldBright,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '尚未抽取今日之签',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13,
              color: MjColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LotCard extends StatelessWidget {
  const _LotCard({required this.lot, required this.asked});

  final DailyLot lot;
  final bool asked;

  Color get _gradeTone => switch (lot.grade) {
        '上上' => MjColors.goldBright,
        '上吉' => MjColors.jade,
        '中吉' => MjColors.amber,
        '中平' => MjColors.textSecondary,
        _ => MjColors.error,
      };

  @override
  Widget build(BuildContext context) {
    return MjInkPaper(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '第${lot.numberLabel}签',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 20,
                  color: MjColors.textPrimary,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(MjRadius.pill),
                  border: Border.all(color: _gradeTone),
                  color: _gradeTone.withValues(alpha: 0.10),
                ),
                child: Text(
                  lot.grade,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 13,
                    color: _gradeTone,
                  ),
                ),
              ),
              const Spacer(),
              if (asked)
                Text(
                  '问事签',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.amber,
                  ),
                )
              else
                Text(
                  '今日正签',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    color: MjColors.jade,
                  ),
                ),
            ],
          ),
          const SizedBox(height: MjGrid.s4),
          for (final line in lot.poem)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                line,
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 17,
                  height: 1.7,
                  letterSpacing: 1.2,
                  color: MjColors.textPrimary,
                ),
              ),
            ),
          const SizedBox(height: MjGrid.s3),
          Text(
            lot.allusion,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12.5,
              height: 1.7,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          _block('事业', lot.career),
          _block('感情', lot.love),
          _block('财运', lot.wealth),
          _block('健康', lot.health),
          const SizedBox(height: MjGrid.s2),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(MjRadius.inner),
              color: MjColors.goldBright.withValues(alpha: 0.08),
              border: Border.all(
                color: MjColors.goldLine.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              '今日锦囊  ${lot.tip}',
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.7,
                color: MjColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _block(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              k,
              style: TextStyle(
                fontFamily: MjFont.serif,
                fontSize: 13,
                color: MjColors.goldBright,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              v,
              style: TextStyle(
                fontFamily: MjFont.sans,
                fontSize: 13,
                height: 1.7,
                color: MjColors.textSecondary,
              ),
            ),
          ],
        ),
      );
}

class _LotButton extends StatelessWidget {
  const _LotButton({
    required this.label,
    required this.onTap,
    this.filled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.5 : 1,
        duration: MjMotion.micro,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(MjRadius.pill),
            color: filled
                ? MjColors.goldBright
                : MjColors.goldBright.withValues(alpha: 0.08),
            border: Border.all(color: MjColors.goldBright),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: filled ? MjColors.textOnGold : MjColors.goldBright,
            ),
          ),
        ),
      ),
    );
  }
}
