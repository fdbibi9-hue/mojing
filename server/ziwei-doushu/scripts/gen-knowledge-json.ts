/**
 * 生成知识库静态 JSON（Flutter 端读取用）。
 *
 * 为什么要静态 JSON：网页端 /knowledge 的 182 专题与古籍正文是服务端渲染
 * （直接 import lib/seo/knowledge、lib/classics），客户端拿不到。给 Flutter
 * 加 App Router 接口要整站 rebuild（有风险、耗时长）；改为把同一份数据导出成
 * 静态 JSON 放到 public/knowledge/，nginx 直接按静态文件服务——零构建、零重启、
 * 不动任何现有页面。
 *
 * 产物：
 *   public/knowledge/index.json                → { stars, topics, books, datasets, counts }
 *   public/knowledge/topics/{slug}-{topic}.json → 单篇专题（含 parsed 分节）
 *   public/knowledge/books/{slug}.json          → 单本古籍（章 → 段）
 *
 * 运行：npx tsx scripts/gen-knowledge-json.ts
 */
import { mkdir, writeFile, rm } from 'node:fs/promises';
import path from 'node:path';

import {
  ALL_STARS,
  ALL_TOPICS,
  STAR_TO_SLUG,
  getKnowledge,
} from '../lib/seo/knowledge';
import { TOPIC_LABEL } from '../lib/ziwei/db-analysis';
import { DATASET_SETS } from '../lib/knowledge-datasets';
import { ALL_BOOKS, TOTAL_PARAGRAPHS } from '../lib/classics';

const OUT = path.join(process.cwd(), 'public', 'knowledge');

async function main() {
  await rm(OUT, { recursive: true, force: true });
  await mkdir(path.join(OUT, 'topics'), { recursive: true });
  await mkdir(path.join(OUT, 'books'), { recursive: true });

  // 1) 星 × 题矩阵（宫名 + 是否存在内容）
  const matrix = ALL_STARS.map((star) => ({
    star,
    slug: STAR_TO_SLUG[star],
    topics: ALL_TOPICS.map((topic) => {
      const k = getKnowledge(star, topic);
      return {
        key: topic,
        label: k.topicLabel,
        palace: k.palaceName,
        exists: k.exists,
      };
    }),
  }));

  // 2) 古籍书目（章数、段数）
  const books = ALL_BOOKS.map((b) => {
    const paragraphs = b.chapters.reduce(
      (sum: number, c: { paragraphs: unknown[] }) => sum + c.paragraphs.length,
      0,
    );
    return {
      slug: b.slug,
      title: b.title,
      dynasty: b.dynasty,
      author: b.author,
      chapters: b.chapters.length,
      paragraphs,
    };
  });

  // 3) 资料集（五套白名单）
  const datasets = DATASET_SETS.map((s) => ({
    id: s.id,
    name: s.name,
    en: s.en,
    icon: s.icon,
    source: s.source,
    desc: s.desc,
    tags: s.tags,
  }));

  const index = {
    generatedAt: new Date().toISOString(),
    counts: {
      systems: null, // 目录以客户端 catalog.dart 为准
      stars: ALL_STARS.length,
      topics: ALL_STARS.length * ALL_TOPICS.length,
      books: books.length,
      paragraphs: TOTAL_PARAGRAPHS,
      datasets: datasets.length,
    },
    topicLabels: TOPIC_LABEL,
    matrix,
    books,
    datasets,
  };
  await writeFile(
    path.join(OUT, 'index.json'),
    JSON.stringify(index),
    'utf8',
  );

  // 4) 单篇专题
  let written = 0;
  for (const star of ALL_STARS) {
    const slug = STAR_TO_SLUG[star];
    for (const topic of ALL_TOPICS) {
      const k = getKnowledge(star, topic);
      if (!k.exists) continue;
      await writeFile(
        path.join(OUT, 'topics', `${slug}-${topic}.json`),
        JSON.stringify({
          star,
          slug,
          topic,
          topicLabel: k.topicLabel,
          palace: k.palaceName,
          parsed: k.parsed,
        }),
        'utf8',
      );
      written += 1;
    }
  }

  // 5) 单本古籍
  for (const b of ALL_BOOKS) {
    await writeFile(
      path.join(OUT, 'books', `${b.slug}.json`),
      JSON.stringify({
        slug: b.slug,
        title: b.title,
        dynasty: b.dynasty,
        author: b.author,
        chapters: b.chapters.map((c) => ({
          title: c.title,
          paragraphs: c.paragraphs,
        })),
      }),
      'utf8',
    );
  }

  console.log(
    `完成：${written} 篇专题、${books.length} 本古籍、${datasets.length} 套资料、index.json`,
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
