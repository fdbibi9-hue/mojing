/// 紫微专题详情 —— 对齐网页端 `/knowledge/[star]/[topic]`（182 个组合）。
///
/// 内容口径与网页端一致：
///   主星简介（STAR_BRIEF_SEO）+ 站内三部公版古籍的「主星 × 宫位」原文对照。
/// 线上专有论断库不在开源范围，这里不伪造断语；每段原文都带书名、章节与段号。
library;

import 'package:flutter/material.dart';

import '../data/classics.dart';
import '../data/knowledge.dart';
import '../design/tokens.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';
import 'chart_page.dart';
import 'library_page.dart';

class KnowledgeStarPage extends StatelessWidget {
  const KnowledgeStarPage({
    super.key,
    required this.star,
    required this.topicKey,
  });

  final String star;
  final String topicKey;

  void _open(BuildContext context, String nextStar, String nextTopic) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => KnowledgeStarPage(
          star: nextStar,
          topicKey: nextTopic,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topic = topicOf(topicKey);
    final brief = kStarBrief[star] ?? '';
    final palace = topic.palaceLabel;

    return FutureBuilder<List<MjBook>>(
      future: MjClassics.instance.load(),
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final groups = loading
            ? const <MjExcerptGroup>[]
            : groupExcerpts(knowledgeExcerpts(star, topic, limit: 60));

        return MjPageShell(
          title: '$star · $palace',
          subtitle: '${topic.label} · 倪海厦体系详解',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 面包屑
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Crumb(
                    text: '知识库',
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  _CrumbSep(),
                  Text(
                    star,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.textMuted,
                    ),
                  ),
                  _CrumbSep(),
                  Text(
                    palace,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 11,
                      color: MjColors.goldBright,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s4),

              // 标题区
              Text(
                '${topic.label} · 倪海厦体系详解',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 9,
                  letterSpacing: 2,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: MjGrid.s2),
              Text(
                '$star入$palace',
                style: TextStyle(
                  fontFamily: MjFont.serif,
                  fontSize: 30,
                  height: 1.25,
                  letterSpacing: 1.5,
                  color: MjColors.textPrimary,
                ),
              ),
              if (brief.isNotEmpty) ...[
                const SizedBox(height: MjGrid.s3),
                Text(
                  brief,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 14,
                    height: 1.9,
                    color: MjColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: MjGrid.s6),

              // 古籍原文对照
              const _SectionLabel('古籍原文对照（合规整理）'),
              const SizedBox(height: MjGrid.s2),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: MjGrid.s8),
                  child: MjLoading(message: '载入古籍'),
                )
              else if (groups.isEmpty)
                MjPaperCard(
                  child: Text(
                    brief.isEmpty
                        ? '本专题暂无古籍原文对照，可先阅读《骨髓赋》《紫微斗数全集》《紫微斗数全书》中的总论章节。'
                        : '$brief\n\n本专题暂无直接对应的古籍段落，可先阅读三本古籍的总论章节。',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 14,
                      height: 1.95,
                      color: MjColors.textPrimary,
                    ),
                  ),
                )
              else
                for (final group in groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: MjGrid.s5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            GestureDetector(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => LibraryBookPage(
                                    bookSlug: group.bookSlug,
                                  ),
                                ),
                              ),
                              child: Text(
                                '《${group.bookTitle}》',
                                style: TextStyle(
                                  fontFamily: MjFont.serif,
                                  fontSize: 15,
                                  letterSpacing: 0.8,
                                  color: MjColors.goldBright,
                                ),
                              ),
                            ),
                            const SizedBox(width: MjGrid.s2),
                            Text(
                              '${group.items.length} 段原文',
                              style: TextStyle(
                                fontFamily: MjFont.mono,
                                fontSize: 9,
                                letterSpacing: 1.2,
                                color: MjColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: MjGrid.s2),
                        for (final item in group.items)
                          _ExcerptCard(
                            chapterTitle: item.chapterTitle,
                            text: item.text,
                          ),
                      ],
                    ),
                  ),

              if (groups.isNotEmpty) ...[
                Text(
                  '为符合内容规范，原文中涉及健康、法律、婚配等过度断言已作中性化整理，'
                  '仅作传统文化研究，不构成现实判断。',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 11,
                    height: 1.8,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LibraryPage()),
                  ),
                  child: Text(
                    '进入古籍原典库，按书 / 章节查看资料 →',
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12,
                      color: MjColors.goldLine,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: MjGrid.s6),

              // CTA
              _Cta(topicLabel: topic.label, star: star),

              const SizedBox(height: MjGrid.s6),

              _SectionLabel('$star星的其他宫位解读'),
              const SizedBox(height: MjGrid.s2),
              Wrap(
                spacing: MjGrid.s2,
                runSpacing: MjGrid.s2,
                children: [
                  for (final t in kTopics)
                    if (t.key != topic.key)
                      _Chip(
                        label: '$star入${t.palaceLabel}',
                        onTap: () => _open(context, star, t.key),
                      ),
                ],
              ),
              const SizedBox(height: MjGrid.s5),

              _SectionLabel('其他主星入$palace的解读'),
              const SizedBox(height: MjGrid.s2),
              Wrap(
                spacing: MjGrid.s2,
                runSpacing: MjGrid.s2,
                children: [
                  for (final s in kAllStars)
                    if (s != star)
                      _Chip(
                        label: '$s入$palace',
                        onTap: () => _open(context, s, topic.key),
                      ),
                ],
              ),

              const SizedBox(height: MjGrid.s8),

              // 页脚
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: MjGrid.s4),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: MjColors.goldLine.withValues(alpha: 0.16),
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      '紫微研究 · 基于倪海厦体系研究整理 · 仅供传统文化学习与娱乐参考',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10.5,
                        height: 1.7,
                        color: MjColors.textMuted,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      '本平台不构成任何医疗、投资、法律或重大决策建议',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 10.5,
                        color: MjColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Crumb extends StatelessWidget {
  const _Crumb({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        text,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 11,
          color: MjColors.goldLine,
        ),
      ),
    );
  }
}

class _CrumbSep extends StatelessWidget {
  const _CrumbSep();

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          '/',
          style: TextStyle(fontSize: 10, color: MjColors.textMuted),
        ),
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 13,
          decoration: BoxDecoration(
            color: MjColors.goldLine,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: MjGrid.s2),
        Text(
          text,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: 2,
            color: MjColors.goldLine,
          ),
        ),
      ],
    );
  }
}

class _ExcerptCard extends StatelessWidget {
  const _ExcerptCard({required this.chapterTitle, required this.text});

  final String chapterTitle;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: MjGrid.s2),
      padding: const EdgeInsets.fromLTRB(MjGrid.s3, MjGrid.s3, MjGrid.s3, MjGrid.s3),
      decoration: BoxDecoration(
        color: MjColors.inkCard.withValues(alpha: 0.68),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(8),
          bottomRight: Radius.circular(8),
        ),
        border: Border(
          left: BorderSide(
            color: MjColors.goldLine.withValues(alpha: 0.55),
            width: 2,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            chapterTitle,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 10,
              letterSpacing: 0.8,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            text,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 13.5,
              height: 1.95,
              letterSpacing: 0.3,
              color: MjColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s3,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: MjColors.inkCard,
          borderRadius: BorderRadius.circular(MjRadius.pill),
          border: Border.all(
            color: MjColors.goldLine.withValues(alpha: 0.25),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: MjFont.sans,
            fontSize: 12,
            color: MjColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _Cta extends StatelessWidget {
  const _Cta({required this.topicLabel, required this.star});

  final String topicLabel;
  final String star;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(MjGrid.s5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            MjColors.goldLine.withValues(alpha: 0.16),
            MjColors.goldLine.withValues(alpha: 0.05),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(MjRadius.inner),
        border: Border.all(color: MjColors.goldLine.withValues(alpha: 0.32)),
      ),
      child: Column(
        children: [
          Text(
            '想看你自己命盘的$topicLabel？',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 16,
              letterSpacing: 1,
              color: MjColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '输入生辰起盘 · 倪师体系解读 · AI 答疑伴学',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: 12,
              color: MjColors.textSecondary,
            ),
          ),
          const SizedBox(height: MjGrid.s3),
          MjPillButton(
            label: '立即起盘 →',
            filled: true,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ChartPage()),
            ),
          ),
        ],
      ),
    );
  }
}
