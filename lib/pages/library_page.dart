/// 古籍原典库 —— 对齐网页端 `/library`、`/library/[book]`、`/library/[book]/[chapter]`。
///
/// 三部公版古籍随包：紫微斗数全集 / 全书 / 骨髓赋。
/// 这里只做检索与原文展示，不做任何命理推断；所有文字都带书名、章节与段号。
library;

import 'package:flutter/material.dart';

import '../data/classics.dart';
import '../design/tokens.dart';
import '../widgets/page_shell.dart';
import '../widgets/states.dart';
import '../widgets/surface.dart';

// ===========================================================================
// 一、古籍库首页
// ===========================================================================

class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  final TextEditingController _query = TextEditingController();
  late Future<List<MjBook>> _future;

  @override
  void initState() {
    super.initState();
    _future = MjClassics.instance.load();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _search() {
    final q = _query.text.trim();
    if (q.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LibrarySearchPage(query: q)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MjPageShell(
      title: '古籍原典库',
      subtitle: 'CLASSICS · 全文检索',
      child: FutureBuilder<List<MjBook>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: MjGrid.s12),
              child: MjLoading(message: '载入古籍'),
            );
          }
          final books = snap.data ?? const <MjBook>[];
          final paragraphs = books.fold<int>(0, (s, b) => s + b.paragraphCount);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero
              Center(
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _Rule(),
                        const SizedBox(width: MjGrid.s2),
                        // 390 宽下这段英文 + 两条装饰线正好超 13px，
                        // 用 scaleDown 兜住，不改字号（改了层次就断）
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'NI HAI XIA · CURRICULUM',
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: MjFont.mono,
                                fontSize: 9,
                                letterSpacing: 2.6,
                                color: MjColors.goldLine,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: MjGrid.s2),
                        _Rule(reverse: true),
                      ],
                    ),
                    const SizedBox(height: MjGrid.s4),
                    Text(
                      '倪师方法论 · 古籍原典库',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: MjFont.serif,
                        fontSize: 24,
                        height: 1.3,
                        letterSpacing: 2,
                        color: MjColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: MjGrid.s2),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: '紫微斗数权威古籍全文检索\n收录 '),
                          TextSpan(
                            text: '${books.length}',
                            style: TextStyle(color: MjColors.goldBright),
                          ),
                          const TextSpan(text: ' 部古籍 · 共 '),
                          TextSpan(
                            text: '$paragraphs',
                            style: TextStyle(color: MjColors.goldBright),
                          ),
                          const TextSpan(text: ' 段精华'),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 13,
                        height: 1.75,
                        letterSpacing: 0.4,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MjGrid.s6),

              // 搜索
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _query,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _search(),
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 14,
                        color: MjColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: '搜原文，如：七杀朝斗 / 双禄朝垣 / 化忌',
                        hintStyle: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 12,
                          color: MjColors.textMuted,
                        ),
                        filled: true,
                        fillColor: MjColors.inkCard,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: MjGrid.s4,
                          vertical: MjGrid.s3,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(MjRadius.inner),
                          borderSide: BorderSide(
                            color: MjColors.goldLine.withValues(alpha: 0.28),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(MjRadius.inner),
                          borderSide: BorderSide(color: MjColors.goldLine),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: MjGrid.s2),
                  SizedBox(
                    height: 46,
                    child: MjPillButton(
                      label: '搜索',
                      filled: true,
                      onPressed: _search,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MjGrid.s6),

              // 书目
              for (final book in books)
                Padding(
                  padding: const EdgeInsets.only(bottom: MjGrid.s3),
                  child: MjPaperCard(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LibraryBookPage(bookSlug: book.slug),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${book.dynasty} · ${book.author.split(' ').first}',
                          style: TextStyle(
                            fontFamily: MjFont.mono,
                            fontSize: 9.5,
                            letterSpacing: 2,
                            color: MjColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '《${book.title}》',
                          style: TextStyle(
                            fontFamily: MjFont.serif,
                            fontSize: 21,
                            letterSpacing: 1.2,
                            color: MjColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: MjGrid.s2),
                        Text(
                          book.intro,
                          style: TextStyle(
                            fontFamily: MjFont.sans,
                            fontSize: 12.5,
                            height: 1.75,
                            color: MjColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: MjGrid.s3),
                        Row(
                          children: [
                            _Stat('${book.chapters.length} 章节'),
                            const _Dot(),
                            _Stat('${book.paragraphCount} 段精华'),
                            const Spacer(),
                            Text(
                              '进入查阅 →',
                              style: TextStyle(
                                fontFamily: MjFont.sans,
                                fontSize: 11.5,
                                letterSpacing: 1,
                                color: MjColors.goldBright,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: MjGrid.s6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(MjGrid.s5),
                decoration: BoxDecoration(
                  color: MjColors.goldLine.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(MjRadius.inner),
                  border: Border.all(
                    color: MjColors.goldLine.withValues(alpha: 0.16),
                  ),
                ),
                child: Column(
                  children: [
                    Text(
                      '关于本库',
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        letterSpacing: 1.2,
                        color: MjColors.goldLine,
                      ),
                    ),
                    SizedBox(height: MjGrid.s2),
                    Text(
                      '所收录古籍均为公版（明代刊本）。\n'
                      '内容持续完善，未来将补全《紫微斗数全集》全本与倪海厦《天纪》引证目录。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: MjFont.sans,
                        fontSize: 12,
                        height: 1.8,
                        color: MjColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: MjGrid.s8),
            ],
          );
        },
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({this.reverse = false});

  final bool reverse;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: reverse
              ? [Colors.transparent, MjColors.goldLine.withValues(alpha: 0.4)]
              : [MjColors.goldLine.withValues(alpha: 0.4), Colors.transparent],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 11,
          color: MjColors.textMuted,
        ),
      );
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Text(
          '·',
          style: TextStyle(color: MjColors.goldLine.withValues(alpha: 0.5)),
        ),
      );
}

// ===========================================================================
// 二、单部古籍目录
// ===========================================================================

class LibraryBookPage extends StatelessWidget {
  const LibraryBookPage({super.key, required this.bookSlug});

  final String bookSlug;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MjBook>>(
      future: MjClassics.instance.load(),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const MjPageShell(
            title: '古籍',
            child: MjLoading(message: '载入古籍'),
          );
        }
        final book = MjClassics.instance.bySlug(bookSlug);
        if (book == null) {
          return const MjPageShell(
            title: '古籍',
            child: MjEmptyView(message: '未找到这部古籍'),
          );
        }
        return MjPageShell(
          title: '《${book.title}》',
          subtitle: '${book.dynasty} · ${book.author}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: MjGrid.s2),
              Center(
                child: Text(
                  '《${book.title}》',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 28,
                    letterSpacing: 2,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: MjGrid.s3),
              Text(
                book.intro,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: MjFont.sans,
                  fontSize: 13,
                  height: 1.85,
                  color: MjColors.textSecondary,
                ),
              ),
              const SizedBox(height: MjGrid.s6),
              Text(
                'CHAPTERS · 章节目录',
                style: TextStyle(
                  fontFamily: MjFont.mono,
                  fontSize: 9,
                  letterSpacing: 2.4,
                  color: MjColors.textMuted,
                ),
              ),
              const SizedBox(height: MjGrid.s2),
              MjPaperCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < book.chapters.length; i++) ...[
                      InkWell(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => LibraryChapterPage(
                              bookSlug: book.slug,
                              chapterIndex: i,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: MjGrid.s4,
                            vertical: MjGrid.s3,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 26,
                                child: Text(
                                  '${i + 1}'.padLeft(2, '0'),
                                  style: TextStyle(
                                    fontFamily: MjFont.mono,
                                    fontSize: 11,
                                    color: MjColors.goldBright,
                                  ),
                                ),
                              ),
                              const SizedBox(width: MjGrid.s2),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      book.chapters[i].title,
                                      style: TextStyle(
                                        fontFamily: MjFont.serif,
                                        fontSize: 16,
                                        letterSpacing: 0.8,
                                        color: MjColors.textPrimary,
                                      ),
                                    ),
                                    if (book.chapters[i].subtitle != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          book.chapters[i].subtitle!,
                                          style: TextStyle(
                                            fontFamily: MjFont.sans,
                                            fontSize: 11,
                                            color: MjColors.textMuted,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Text(
                                '${book.chapters[i].paragraphs.length} 段',
                                style: TextStyle(
                                  fontFamily: MjFont.sans,
                                  fontSize: 10.5,
                                  color: MjColors.textMuted,
                                ),
                              ),
                              const SizedBox(width: MjGrid.s2),
                              Text(
                                '→',
                                style: TextStyle(color: MjColors.goldLine),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (i != book.chapters.length - 1)
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: MjGrid.s4),
                          child: MjHairLine(opacity: 0.12),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: MjGrid.s8),
            ],
          ),
        );
      },
    );
  }
}

// ===========================================================================
// 三、章节阅读
// ===========================================================================

class LibraryChapterPage extends StatelessWidget {
  const LibraryChapterPage({
    super.key,
    required this.bookSlug,
    required this.chapterIndex,
  });

  final String bookSlug;
  final int chapterIndex;

  @override
  Widget build(BuildContext context) {
    final book = MjClassics.instance.bySlug(bookSlug);
    if (book == null || chapterIndex < 0 || chapterIndex >= book.chapters.length) {
      return const MjPageShell(
        title: '古籍',
        child: MjEmptyView(message: '章节不存在'),
      );
    }
    final chapter = book.chapters[chapterIndex];
    final prev = chapterIndex - 1;
    final next = chapterIndex + 1;

    return MjPageShell(
      title: chapter.title,
      subtitle: '《${book.title}》· ${book.dynasty}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                Text(
                  chapter.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 24,
                    height: 1.35,
                    letterSpacing: 1.6,
                    color: MjColors.textPrimary,
                  ),
                ),
                if (chapter.subtitle != null) ...[
                  const SizedBox(height: MjGrid.s2),
                  Text(
                    chapter.subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: MjFont.sans,
                      fontSize: 12.5,
                      letterSpacing: 0.8,
                      color: MjColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s5),
          MjPaperCard(
            padding: const EdgeInsets.fromLTRB(
              MjGrid.s5,
              MjGrid.s5,
              MjGrid.s5,
              MjGrid.s5,
            ),
            child: Column(
              children: [
                for (var i = 0; i < chapter.paragraphs.length; i++) ...[
                  _ParagraphBlock(
                    paragraph: chapter.paragraphs[i],
                    last: i == chapter.paragraphs.length - 1,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s4),
          Row(
            children: [
              Expanded(
                child: prev >= 0
                    ? _ChapterNav(
                        label: '← 上一章',
                        title: book.chapters[prev].title,
                        onTap: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => LibraryChapterPage(
                              bookSlug: book.slug,
                              chapterIndex: prev,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(width: MjGrid.s3),
              Expanded(
                child: next < book.chapters.length
                    ? _ChapterNav(
                        label: '下一章 →',
                        title: book.chapters[next].title,
                        alignEnd: true,
                        onTap: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => LibraryChapterPage(
                              bookSlug: book.slug,
                              chapterIndex: next,
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: MjGrid.s8),
        ],
      ),
    );
  }
}

class _ParagraphBlock extends StatelessWidget {
  const _ParagraphBlock({required this.paragraph, required this.last});

  final MjParagraph paragraph;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: last ? 0 : MjGrid.s4),
      padding: EdgeInsets.only(bottom: last ? 0 : MjGrid.s4),
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(
                  color: MjColors.goldLine.withValues(alpha: 0.14),
                ),
              ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${paragraph.idx}'.padLeft(2, '0'),
                  style: TextStyle(
                    fontFamily: MjFont.mono,
                    fontSize: 11,
                    height: 2.4,
                    color: MjColors.goldBright,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  paragraph.text,
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 16,
                    height: 2.0,
                    letterSpacing: 0.5,
                    color: MjColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          if (paragraph.translation != null)
            _Note(label: '白话', text: paragraph.translation!, tone: MjColors.jade),
          if (paragraph.niNote != null)
            _Note(label: '倪师注', text: paragraph.niNote!, tone: MjColors.amber),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.label, required this.text, required this.tone});

  final String label;
  final String text;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 26, top: MjGrid.s2),
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s3,
        vertical: MjGrid.s2,
      ),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label ',
              style: TextStyle(fontSize: 11, color: tone),
            ),
            TextSpan(text: text),
          ],
        ),
        style: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: 13.5,
          height: 1.8,
          color: MjColors.textSecondary,
        ),
      ),
    );
  }
}

class _ChapterNav extends StatelessWidget {
  const _ChapterNav({
    required this.label,
    required this.title,
    required this.onTap,
    this.alignEnd = false,
  });

  final String label;
  final String title;
  final VoidCallback onTap;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return MjPaperCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: MjGrid.s3,
        vertical: MjGrid.s3,
      ),
      child: Column(
        crossAxisAlignment:
            alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontFamily: MjFont.mono,
              fontSize: 9,
              letterSpacing: 1.6,
              color: MjColors.textMuted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.right : TextAlign.left,
            style: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: 13.5,
              color: MjColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

// ===========================================================================
// 四、全文检索结果
// ===========================================================================

class LibrarySearchPage extends StatelessWidget {
  const LibrarySearchPage({super.key, required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final hits = searchClassics(query, limit: 50);
    return MjPageShell(
      title: '搜索结果',
      subtitle: '「$query」',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                Text(
                  '搜索关键词',
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    letterSpacing: 1.2,
                    color: MjColors.textMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '「$query」',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: MjFont.serif,
                    fontSize: 24,
                    letterSpacing: 1.2,
                    color: MjColors.textPrimary,
                  ),
                ),
                const SizedBox(height: MjGrid.s2),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: '共找到 '),
                      TextSpan(
                        text: '${hits.length}',
                        style: TextStyle(color: MjColors.goldBright),
                      ),
                      const TextSpan(text: ' 条古籍原文匹配'),
                    ],
                  ),
                  style: TextStyle(
                    fontFamily: MjFont.sans,
                    fontSize: 12,
                    color: MjColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: MjGrid.s6),
          if (hits.isEmpty)
            MjEmptyView(
              message: '暂未在已收录古籍中找到这个关键词',
              hint: '可尝试：七杀朝斗 / 双禄朝垣 / 化忌 / 紫微 / 命宫 / 机月同梁',
            )
          else
            for (final hit in hits)
              Padding(
                padding: const EdgeInsets.only(bottom: MjGrid.s3),
                child: MjPaperCard(
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => LibraryChapterPage(
                        bookSlug: hit.book.slug,
                        chapterIndex: hit.chapterIndex,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '《${hit.book.title}》',
                              style: TextStyle(
                                color: MjColors.goldBright,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(text: '  ·  ${hit.chapter.displayTitle}'),
                          ],
                        ),
                        style: TextStyle(
                          fontFamily: MjFont.sans,
                          fontSize: 11,
                          letterSpacing: 0.6,
                          color: MjColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: MjGrid.s2),
                      _Highlighted(
                        text: hit.paragraph.displayText,
                        keyword: query,
                      ),
                    ],
                  ),
                ),
              ),
          const SizedBox(height: MjGrid.s8),
        ],
      ),
    );
  }
}

/// 关键词高亮（对应网页端 `<mark>`）。
class _Highlighted extends StatelessWidget {
  const _Highlighted({required this.text, required this.keyword});

  final String text;
  final String keyword;

  @override
  Widget build(BuildContext context) {
    final key = keyword.trim();
    if (key.isEmpty || !text.contains(key)) {
      return Text(text, style: _style);
    }
    final spans = <TextSpan>[];
    var index = 0;
    while (true) {
      final hit = text.indexOf(key, index);
      if (hit < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (hit > index) spans.add(TextSpan(text: text.substring(index, hit)));
      spans.add(TextSpan(
        text: key,
        style: TextStyle(
          color: MjColors.goldBright,
          fontWeight: FontWeight.w600,
        ),
      ));
      index = hit + key.length;
    }
    return Text.rich(TextSpan(children: spans), style: _style);
  }

  static TextStyle get _style => TextStyle(
        fontFamily: MjFont.sans,
        fontSize: 14.5,
        height: 1.9,
        letterSpacing: 0.3,
        color: MjColors.textPrimary,
      );
}
