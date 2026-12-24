/**
 * 知识库详情页的古籍原文对照。
 *
 * 线上完整版原有 14 主星 × 13 宫位的专有论断库（STAR_DB）不在开源范围内，
 * 开源/离线包中该库为空。为了避免详情页只显示一句简介，这里把站内已收录的
 * 三本公版古籍按「主星 + 宫位」做一次原文检索，作为每个专题页的实读资料。
 *
 * 只做字面匹配与排序，不做任何命理推断；所有文字都带书名、章节和段落锚点。
 */

import { ALL_BOOKS } from '@/lib/classics';
import { TOPIC_LABEL, TOPIC_PALACE_NAME, type TopicKey } from '@/lib/ziwei/db-analysis';
import { sanitizeComplianceText } from '@/lib/content/compliance';

export interface KnowledgeExcerpt {
  bookTitle: string;
  bookSlug: string;
  chapterTitle: string;
  chapterIdx: number;
  paragraphId: string;
  text: string;
  score: number;
}

const PUNCT_RE = /[\s，。；：、！？「」『』（）()“”‘’·]/g;

/**
 * 取与「某主星入某宫」相关的古籍段落。
 *
 * 排序规则：同时命中主星与宫位 > 只命中主星 > 只命中宫位；
 * 同分时保持原书顺序。默认最多 60 段，足够覆盖现有三本精选古籍。
 */
export function getKnowledgeBookExcerpts(
  star: string,
  topic: TopicKey,
  limit = 60,
): KnowledgeExcerpt[] {
  const palace = TOPIC_PALACE_NAME[topic];
  const topicLabel = TOPIC_LABEL[topic];
  const rows: KnowledgeExcerpt[] = [];

  for (const book of ALL_BOOKS) {
    book.chapters.forEach((chapter, chapterIdx) => {
      for (const p of chapter.paragraphs) {
        const text = (p.text || '').trim();
        if (!text) continue;
        const starHit = text.includes(star);
        const palaceHit = text.includes(palace)
          || (topic === 'overview' && text.includes('命宫'))
          || (topic === 'personality' && text.includes('性格'));
        if (!starHit && !palaceHit) continue;

        let score = 0;
        if (starHit) score += 3;
        if (palaceHit) score += 2;
        if (text.includes(topicLabel)) score += 1;
        // 同一本书里专门以该星命名的章节，权重再高一点
        if (chapter.title.includes(star)) score += 2;

        rows.push({
          bookTitle: book.title,
          bookSlug: book.slug,
          chapterTitle: sanitizeComplianceText(chapter.title),
          chapterIdx,
          paragraphId: p.id,
          text: sanitizeComplianceText(text),
          score,
        });
      }
    });
  }

  const seen = new Set<string>();
  return rows
    .sort((a, b) => b.score - a.score)
    .filter((r) => {
      const norm = r.text.replace(PUNCT_RE, '');
      if (seen.has(norm)) return false;
      seen.add(norm);
      return true;
    })
    .slice(0, limit);
}

/** 按书分组，页面渲染时更好读。 */
export function groupKnowledgeExcerpts(excerpts: KnowledgeExcerpt[]) {
  const groups = new Map<string, { bookTitle: string; bookSlug: string; items: KnowledgeExcerpt[] }>();
  for (const e of excerpts) {
    const key = e.bookSlug;
    const group = groups.get(key) ?? { bookTitle: e.bookTitle, bookSlug: e.bookSlug, items: [] };
    group.items.push(e);
    groups.set(key, group);
  }
  return [...groups.values()];
}
