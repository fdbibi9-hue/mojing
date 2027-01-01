/// AI 解读下方的「命盘知识库速查」。
///
/// 自动从当前命盘提取可解释的术语，点一下直接跳到对应的紫微专题或典籍检索，
/// 让用户看完解读可以顺手查原文，不额外占页面主视觉。
library;

import '../ui_kit.dart';

import '../data/chart_knowledge.dart';
import '../design/tokens.dart';
import 'ink_paper.dart';

class ChartKnowledgeLinks extends StatelessWidget {
  const ChartKnowledgeLinks({
    super.key,
    required this.terms,
    required this.onTap,
  });

  final List<ChartKnowledgeTerm> terms;
  final void Function(ChartKnowledgeTerm term) onTap;

  @override
  Widget build(BuildContext context) {
    if (terms.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('chart-knowledge-links'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MjRadius.inner + 2),
        color: MjColors.inkRaised.withValues(alpha: 0.72),
        border: Border.all(
          color: MjColors.goldLine.withValues(alpha: 0.28),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_stories_outlined,
                size: 16,
                color: MjColors.goldBright,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '知识库速查 · 盘面关键词',
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 14,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              Text(
                '自动识别',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 9,
                  letterSpacing: 0.8,
                  color: MjColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '从这张命盘里认出的术语，点击直接打开知识库里的对应条目。',
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 11.5,
              height: 1.55,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in terms)
                _KnowledgeChip(term: t, onTap: () => onTap(t)),
            ],
          ),
        ],
      ),
    );
  }
}

class _KnowledgeChip extends StatelessWidget {
  const _KnowledgeChip({required this.term, required this.onTap});
  final ChartKnowledgeTerm term;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      key: ValueKey('chart-knowledge-${term.label}-${term.query ?? term.star ?? ''}'),
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          color: MjColors.goldBright.withValues(alpha: 0.09),
          border: Border.all(
            color: MjColors.goldBright.withValues(alpha: 0.42),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    term.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: MjColors.goldBright,
                    ),
                  ),
                  Text(
                    term.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 9,
                      height: 1.35,
                      color: MjColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 10,
              color: MjColors.goldBright.withValues(alpha: 0.8),
            ),
          ],
        ),
      ),
    );
  }
}
