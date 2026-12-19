/// 古籍原典：随包的公版古籍（紫微斗数全集 / 全书 / 骨髓赋）。
///
/// 数据由 `tools/gen_classics.mjs` 从网页端 `lib/classics/data/*.ts` 生成，
/// 落到 `assets/data/classics.json`（75 段、约 18KB）。这三本书是公版，
/// 体量又极小，所以直接进包：知识库、专题对照、古籍库全部离线可读。
///
/// 与网页端一致：段落原文只做**展示层合规改写**，不改数据本身。
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'compliance.dart';
import 'knowledge.dart';

/// 古籍段落。
class MjParagraph {
  const MjParagraph({
    required this.id,
    required this.idx,
    required this.text,
    this.translation,
    this.niNote,
  });

  final String id;
  final int idx;
  final String text;
  final String? translation;
  final String? niNote;

  factory MjParagraph.fromJson(Map<String, dynamic> json) => MjParagraph(
        id: (json['id'] ?? '') as String,
        idx: (json['idx'] as num?)?.toInt() ?? 0,
        text: (json['text'] ?? '') as String,
        translation: json['translation'] as String?,
        niNote: json['niNote'] as String?,
      );

  /// 合规改写后的正文（展示用）。
  String get displayText => sanitize(text);
}

/// 古籍章节。
class MjChapter {
  const MjChapter({
    required this.title,
    required this.paragraphs,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<MjParagraph> paragraphs;

  factory MjChapter.fromJson(Map<String, dynamic> json) => MjChapter(
        title: (json['title'] ?? '') as String,
        subtitle: json['subtitle'] as String?,
        paragraphs: [
          for (final p in (json['paragraphs'] as List? ?? const []))
            MjParagraph.fromJson(p as Map<String, dynamic>),
        ],
      );

  String get displayTitle => sanitize(title);
}

/// 一部古籍。
class MjBook {
  const MjBook({
    required this.title,
    required this.slug,
    required this.dynasty,
    required this.author,
    required this.intro,
    required this.wordCount,
    required this.chapters,
  });

  final String title;
  final String slug;
  final String dynasty;
  final String author;
  final String intro;
  final int wordCount;
  final List<MjChapter> chapters;

  factory MjBook.fromJson(Map<String, dynamic> json) => MjBook(
        title: (json['title'] ?? '') as String,
        slug: (json['slug'] ?? '') as String,
        dynasty: (json['dynasty'] ?? '') as String,
        author: (json['author'] ?? '') as String,
        intro: (json['intro'] ?? '') as String,
        wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
        chapters: [
          for (final c in (json['chapters'] as List? ?? const []))
            MjChapter.fromJson(c as Map<String, dynamic>),
        ],
      );

  int get paragraphCount =>
      chapters.fold(0, (sum, c) => sum + c.paragraphs.length);
}

/// 古籍库单例：只解析一次，之后同步取用。
class MjClassics {
  MjClassics._();

  static final MjClassics instance = MjClassics._();

  List<MjBook>? _books;

  /// 是否已加载（用于首帧判断要不要显示加载态）。
  bool get isLoaded => _books != null;

  List<MjBook> get books => _books ?? const [];

  int get totalParagraphs =>
      books.fold(0, (sum, b) => sum + b.paragraphCount);

  Future<List<MjBook>> load({bool force = false}) async {
    if (_books != null && !force) return _books!;
    final raw = await rootBundle.loadString('assets/data/classics.json');
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final list = [
      for (final b in (json['books'] as List? ?? const []))
        MjBook.fromJson(b as Map<String, dynamic>),
    ];
    _books = list;
    return list;
  }

  MjBook? bySlug(String slug) {
    for (final b in books) {
      if (b.slug == slug) return b;
    }
    return null;
  }
}

/// 一条古籍对照（带出处与排序分）。
class MjExcerpt {
  const MjExcerpt({
    required this.bookTitle,
    required this.bookSlug,
    required this.chapterTitle,
    required this.chapterIndex,
    required this.paragraph,
    required this.score,
  });

  final String bookTitle;
  final String bookSlug;
  final String chapterTitle;
  final int chapterIndex;
  final MjParagraph paragraph;
  final int score;

  String get text => paragraph.displayText;
}

/// 按书分组的对照。
class MjExcerptGroup {
  const MjExcerptGroup({
    required this.bookTitle,
    required this.bookSlug,
    required this.items,
  });

  final String bookTitle;
  final String bookSlug;
  final List<MjExcerpt> items;
}

final RegExp _punct = RegExp(r'[\s，。；：、！？「」『』（）()“”‘’·]');

/// 取与「某主星入某宫」相关的古籍段落。
///
/// 排序：同时命中主星与宫位 > 只命中主星 > 只命中宫位；同分保持原书顺序。
/// 与网页端 `getKnowledgeBookExcerpts` 同一算法。
List<MjExcerpt> knowledgeExcerpts(String star, MjTopic topic, {int limit = 60}) {
  final palace = topic.palace;
  final topicLabel = topic.label;
  final rows = <MjExcerpt>[];
  var order = 0;
  final orderOf = <MjExcerpt, int>{};

  for (final book in MjClassics.instance.books) {
    for (var ci = 0; ci < book.chapters.length; ci++) {
      final chapter = book.chapters[ci];
      for (final p in chapter.paragraphs) {
        final text = p.text.trim();
        if (text.isEmpty) continue;
        final starHit = text.contains(star);
        final palaceHit = text.contains(palace) ||
            (topic.key == 'overview' && text.contains('命宫')) ||
            (topic.key == 'personality' && text.contains('性格'));
        if (!starHit && !palaceHit) continue;

        var score = 0;
        if (starHit) score += 3;
        if (palaceHit) score += 2;
        if (text.contains(topicLabel)) score += 1;
        if (chapter.title.contains(star)) score += 2;

        final row = MjExcerpt(
          bookTitle: book.title,
          bookSlug: book.slug,
          chapterTitle: chapter.displayTitle,
          chapterIndex: ci,
          paragraph: p,
          score: score,
        );
        rows.add(row);
        orderOf[row] = order++;
      }
    }
  }

  rows.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    return orderOf[a]!.compareTo(orderOf[b]!);
  });

  final seen = <String>{};
  final out = <MjExcerpt>[];
  for (final row in rows) {
    final norm = row.paragraph.text.replaceAll(_punct, '');
    if (seen.add(norm)) out.add(row);
    if (out.length >= limit) break;
  }
  return out;
}

/// 按书分组，保持首次出现顺序。
List<MjExcerptGroup> groupExcerpts(List<MjExcerpt> excerpts) {
  final map = <String, List<MjExcerpt>>{};
  final titles = <String, String>{};
  for (final e in excerpts) {
    map.putIfAbsent(e.bookSlug, () => []).add(e);
    titles[e.bookSlug] = e.bookTitle;
  }
  return [
    for (final entry in map.entries)
      MjExcerptGroup(
        bookTitle: titles[entry.key]!,
        bookSlug: entry.key,
        items: entry.value,
      ),
  ];
}

/// 古籍全文检索结果。
class MjSearchHit {
  const MjSearchHit({
    required this.book,
    required this.chapter,
    required this.chapterIndex,
    required this.paragraph,
  });

  final MjBook book;
  final MjChapter chapter;
  final int chapterIndex;
  final MjParagraph paragraph;
}

/// 全文检索：简单子串匹配（中文不分词），标题与正文都查。
List<MjSearchHit> searchClassics(String query, {int limit = 40}) {
  final key = query.trim();
  if (key.isEmpty) return const [];
  final lower = key.toLowerCase();
  final out = <MjSearchHit>[];
  for (final book in MjClassics.instance.books) {
    for (var ci = 0; ci < book.chapters.length; ci++) {
      final chapter = book.chapters[ci];
      final chapterHit = chapter.title.toLowerCase().contains(lower);
      for (final p in chapter.paragraphs) {
        final hit = chapterHit ||
            p.text.toLowerCase().contains(lower) ||
            book.title.toLowerCase().contains(lower);
        if (!hit) continue;
        out.add(MjSearchHit(
          book: book,
          chapter: chapter,
          chapterIndex: ci,
          paragraph: p,
        ));
        if (out.length >= limit) return out;
      }
    }
  }
  return out;
}
