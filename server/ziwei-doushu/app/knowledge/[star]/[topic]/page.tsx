/**
 * /knowledge/[star]/[topic] — SEO 落地页
 *
 * 14 主星 × 13 topic = 182 个独立 URL
 * 每页含完整的 STAR_DB 4 段论断（一句话定调/核心论断/命盘依据/经典出处）
 *
 * SEO 要点：
 *  - title 含主关键词（如"紫微入命宫·倪海厦体系详解"）
 *  - description 用 dingdiao（一句话定调）
 *  - JSON-LD Article 结构化数据
 *  - 内链：同主星其他 12 宫 + 同宫其他 13 主星
 *  - generateStaticParams 静态生成，零运行时开销
 */

import Link from 'next/link';
import type { TopicKey } from '@/lib/ziwei/db-analysis';
import {
  ALL_STARS,
  ALL_TOPICS,
  getKnowledge,
  getAllKnowledgeRoutes,
  STAR_BRIEF_SEO,
  STAR_TO_SLUG,
  SLUG_TO_STAR,
} from '@/lib/seo/knowledge';
import { SITE_URL } from '@/lib/site';
import { getKnowledgeBookExcerpts, groupKnowledgeExcerpts } from '@/lib/seo/knowledge-books';
import { sanitizeComplianceText } from '@/lib/content/compliance';

// 允许动态参数：如果某个 star/topic 组合不在 generateStaticParams 列表中
// 也允许运行时按需渲染，避免中文 URL 编码问题导致 404
export const dynamicParams = false;

export async function generateStaticParams() {
  const routes = getAllKnowledgeRoutes();
  // URL 用拼音 slug 替代中文，避开 Vercel/CDN 中文路由边界问题
  return routes.map(r => ({ star: r.slug, topic: r.topic }));
}

export async function generateMetadata({ params }: { params: Promise<{ star: string; topic: string }> }) {
  const { star: slug, topic } = await params;
  const star = SLUG_TO_STAR[slug];
  if (!star) return {};
  const data = getKnowledge(star, topic as TopicKey);
  const brief = sanitizeComplianceText(STAR_BRIEF_SEO[star] || '');
  const safeParsed = {
    dingdiao: sanitizeComplianceText(data.parsed.dingdiao),
    lundian: sanitizeComplianceText(data.parsed.lundian),
    yiju: sanitizeComplianceText(data.parsed.yiju),
    chuchu: sanitizeComplianceText(data.parsed.chuchu),
  };

  const title = `${star}入${data.palaceName}宫 · ${data.topicLabel} · 倪海厦体系详解`;
  const description = safeParsed.dingdiao || brief
    || `${star}入${data.palaceName}宫的紫微斗数解读 — 基于倪海厦《天纪》体系与古籍《紫微斗数全集》《骨髓赋》。`;

  return {
    title,
    description,
    openGraph: {
      title,
      description,
      type: 'article',
      url: `${SITE_URL}/knowledge/${slug}/${topic}`,
    },
    alternates: {
      canonical: `${SITE_URL}/knowledge/${slug}/${topic}`,
    },
    keywords: [
      '紫微斗数', '倪海厦', star, data.palaceName, data.topicLabel,
      `${star}${data.palaceName}`, `${star}入${data.palaceName}`,
      `紫微斗数 ${star}`, '倪海厦紫微斗数', '紫微斗数全集',
    ],
  };
}

export default async function KnowledgePage({ params }: { params: Promise<{ star: string; topic: string }> }) {
  const { star: slug, topic } = await params;
  const star = SLUG_TO_STAR[slug];
  if (!star) return <div style={{padding:40,textAlign:'center',color:'var(--tx-3)'}}>未找到该星曜，请返回 <Link href="/knowledge">知识库</Link></div>;
  const data = getKnowledge(star, topic as TopicKey);
  const brief = sanitizeComplianceText(STAR_BRIEF_SEO[star] || '');
  const safeParsed = {
    dingdiao: sanitizeComplianceText(data.parsed.dingdiao),
    lundian: sanitizeComplianceText(data.parsed.lundian),
    yiju: sanitizeComplianceText(data.parsed.yiju),
    chuchu: sanitizeComplianceText(data.parsed.chuchu),
  };
  // STAR_DB 为空时用 STAR_BRIEF_SEO + 古籍原文对照兜底
  const excerpts = getKnowledgeBookExcerpts(star, topic as TopicKey, 60);
  const excerptGroups = groupKnowledgeExcerpts(excerpts);

  // 同主星其他 topic（182 条路由全部存在）
  const otherTopicsForStar = ALL_TOPICS.filter(t => t !== topic);
  // 同 topic 其他主星（182 条路由全部存在）
  const otherStarsForTopic = ALL_STARS.filter(s => s !== star);

  // JSON-LD
  const jsonLd = {
    '@context': 'https://schema.org',
    '@type': 'Article',
    headline: `${star}入${data.palaceName}宫 · ${data.topicLabel}`,
    description: safeParsed.dingdiao || brief,
    author: { '@type': 'Organization', name: '紫微研究 · 传统术数文化整理' },
    publisher: {
      '@type': 'Organization',
      name: '紫微研究',
      url: SITE_URL,
    },
    datePublished: '2026-04-28',
    dateModified: '2026-04-28',
    mainEntityOfPage: `${SITE_URL}/knowledge/${slug}/${topic}`,
    articleSection: '紫微斗数 · 倪海厦体系',
    keywords: [`紫微斗数`, star, data.palaceName, data.topicLabel].join(', '),
  };

  return (
    <>
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: JSON.stringify(jsonLd) }} />

      {/* 顶栏 */}
      <div className="glass-header px-6 py-4 flex items-center justify-between sticky top-0 z-50"
        style={{ borderBottom: '1px solid rgba(184,146,42,0.15)', background: 'var(--bg-page)' }}>
        <Link href="/" style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.3em', textDecoration: 'none' }}>
          ← 首页
        </Link>
        <div style={{ fontSize: '14px', color: 'var(--tx-3)', letterSpacing: '0.2em' }}>
          倪师方法论 · 知识库
        </div>
        <Link href="/chart" style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.2em', textDecoration: 'none' }}>
          起盘 →
        </Link>
      </div>

      <article className="zg-container zg-container--reading">
        {/* 面包屑 */}
        <nav style={{ fontSize: '13px', color: 'var(--tx-3)', letterSpacing: '0.1em', marginBottom: '16px' }}>
          <Link href="/" style={{ color: 'var(--tx-3)', textDecoration: 'none' }}>首页</Link>
          <span style={{ margin: '0 8px' }}>/</span>
          <Link href="/knowledge" style={{ color: 'var(--tx-3)', textDecoration: 'none' }}>知识库</Link>
          <span style={{ margin: '0 8px' }}>/</span>
          <span>{star}</span>
          <span style={{ margin: '0 8px' }}>·</span>
          <span style={{ color: 'var(--ac)' }}>{data.palaceName}宫</span>
        </nav>

        {/* 标题区 */}
        <header style={{ marginBottom: '36px' }}>
          <div style={{ fontSize: '13px', color: 'var(--tx-3)', letterSpacing: '0.25em', marginBottom: '8px' }}>
            {data.topicLabel} · 倪海厦体系详解
          </div>
          <h1 style={{ fontSize: 'clamp(28px, 5vw, 44px)', fontWeight: 700, color: 'var(--tx-0)', letterSpacing: '0.1em', lineHeight: 1.2 }}>
            {star}入{data.palaceName}宫
          </h1>
          {brief && (
            <p style={{ fontSize: '15px', color: 'var(--tx-2)', marginTop: '14px', lineHeight: 1.8 }}>
              {brief}
            </p>
          )}
        </header>

        {/* 内容 4 段 */}
        {safeParsed.dingdiao && (
          <Section title="一句话定调" gradient>
            <p style={{ fontSize: '19px', color: 'var(--tx-0)', lineHeight: 1.9, fontWeight: 500, letterSpacing: '0.04em' }}>
              {safeParsed.dingdiao}
            </p>
          </Section>
        )}

        {safeParsed.lundian && (
          <Section title="核心论断">
            <div style={{ fontSize: '17px', color: 'var(--tx-0)', lineHeight: 2, letterSpacing: '0.02em', whiteSpace: 'pre-wrap' }}>
              {safeParsed.lundian}
            </div>
          </Section>
        )}

        {safeParsed.yiju && (
          <Section title="命盘依据">
            <div style={{ fontSize: '16px', color: 'var(--tx-0)', lineHeight: 2, letterSpacing: '0.02em', whiteSpace: 'pre-wrap' }}>
              {safeParsed.yiju}
            </div>
          </Section>
        )}

        {safeParsed.chuchu && (
          <Section title="经典出处" minimal>
            <div style={{ fontSize: '15px', color: 'var(--tx-2)', lineHeight: 2, letterSpacing: '0.02em', whiteSpace: 'pre-wrap' }}>
              {safeParsed.chuchu}
            </div>
          </Section>
        )}

        {/* 古籍原文对照：每个专题都至少能读到站内原典，不再出现空页 */}
        <Section title="古籍原文对照（合规整理）" minimal>
          {excerptGroups.length > 0 ? (
            <div style={{ display: 'flex', flexDirection: 'column', gap: '22px' }}>
              {excerptGroups.map(group => (
                <div key={group.bookSlug}>
                  <div style={{ display: 'flex', alignItems: 'baseline', gap: 10, marginBottom: 10 }}>
                    <Link href={`/library/${group.bookSlug}`} style={{ fontSize: 15, color: 'var(--ac)', textDecoration: 'none', fontWeight: 600, letterSpacing: '0.08em' }}>
                      《{group.bookTitle}》
                    </Link>
                    <span style={{ fontSize: 11, color: 'var(--tx-3)', letterSpacing: '0.12em' }}>
                      {group.items.length} 段原文
                    </span>
                  </div>
                  <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                    {group.items.map(item => (
                      <blockquote key={item.paragraphId} style={{
                        margin: 0,
                        padding: '12px 16px',
                        borderLeft: '2px solid var(--ac-bdr)',
                        background: 'var(--bg-card)',
                        borderRadius: '0 8px 8px 0',
                      }}>
                        <div style={{ fontSize: 11.5, color: 'var(--tx-3)', letterSpacing: '0.08em', marginBottom: 6 }}>
                          {item.chapterTitle}
                        </div>
                        <div style={{ fontSize: 14.5, color: 'var(--tx-1)', lineHeight: 1.95, letterSpacing: '0.02em' }}>
                          {item.text}
                        </div>
                      </blockquote>
                    ))}
                  </div>
                </div>
              ))}
              <p style={{ fontSize: 12.5, color: 'var(--tx-3)', lineHeight: 1.8, margin: 0 }}>
                为符合内容规范，原文中涉及健康、法律、婚配等过度断言已作中性化整理，仅作传统文化研究，不构成现实判断。
              </p>
              <Link href="/library" style={{ fontSize: 13, color: 'var(--ac)', textDecoration: 'none', letterSpacing: '0.08em' }}>
                进入古籍原典库，按书/章节查看资料 →
              </Link>
            </div>
          ) : (
            <p style={{ fontSize: 15, color: 'var(--tx-2)', lineHeight: 1.9 }}>
              {brief || '本专题暂无古籍原文对照，可先阅读《骨髓赋》《紫微斗数全集》《紫微斗数全书》中的总论章节。'}
            </p>
          )}
        </Section>

        {/* CTA */}
        <div style={{
          margin: '40px 0 30px',
          padding: '24px',
          background: 'linear-gradient(135deg, rgba(212,169,72,0.15) 0%, rgba(184,146,42,0.06) 100%)',
          borderRadius: '14px',
          border: '1px solid rgba(184,146,42,0.3)',
          textAlign: 'center',
        }}>
          <div style={{ fontSize: '16px', color: 'var(--tx-0)', fontWeight: 600, letterSpacing: '0.1em', marginBottom: '6px' }}>
            想看你自己命盘的{data.topicLabel}？
          </div>
          <div style={{ fontSize: '14px', color: 'var(--tx-2)', marginBottom: '16px' }}>
            输入生辰起盘 · 倪师体系解读 · AI 答疑伴学
          </div>
          <Link href="/chart" style={{
            display: 'inline-block',
            padding: '12px 28px',
            background: 'linear-gradient(135deg, #d4a948 0%, #b8922a 100%)',
            color: 'white',
            borderRadius: '999px',
            fontSize: '16px',
            fontWeight: 600,
            letterSpacing: '0.15em',
            textDecoration: 'none',
            boxShadow: '0 4px 12px rgba(184,146,42,0.3)',
          }}>
            立即起盘 →
          </Link>
        </div>

        {/* 内链：同主星其他 topic */}
        <Section title={`${star}星的其他宫位解读`} minimal>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: '8px' }}>
            {otherTopicsForStar.map(t => {
              const d = getKnowledge(star, t);
              return (
                <Link
                  key={t}
                  href={`/knowledge/${slug}/${t}`}
                  style={{
                    fontSize: '14px',
                    padding: '6px 12px',
                    background: 'var(--bg-card)',
                    border: '1px solid rgba(184,146,42,0.25)',
                    borderRadius: '999px',
                    color: 'var(--tx-2)',
                    textDecoration: 'none',
                  }}
                >
                  {star}入{d.palaceName}
                </Link>
              );
            })}
          </div>
        </Section>

        {/* 内链：同 topic 其他主星 */}
        <Section title={`其他主星入${data.palaceName}宫的解读`} minimal>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: '8px' }}>
            {otherStarsForTopic.slice(0, 13).map(s => (
              <Link
                key={s}
                href={`/knowledge/${STAR_TO_SLUG[s]}/${topic}`}
                style={{
                  fontSize: '14px',
                  padding: '6px 12px',
                  background: 'var(--bg-card)',
                  border: '1px solid rgba(184,146,42,0.25)',
                  borderRadius: '999px',
                  color: 'var(--tx-2)',
                  textDecoration: 'none',
                }}
              >
                {s}入{data.palaceName}
              </Link>
            ))}
          </div>
        </Section>

        {/* 古籍库链接 */}
        <div style={{
          marginTop: '40px',
          padding: '16px 20px',
          background: 'rgba(184,146,42,0.04)',
          border: '1px dashed rgba(184,146,42,0.25)',
          borderRadius: '10px',
          textAlign: 'center',
        }}>
          <div style={{ fontSize: '13px', color: 'var(--ac-dim)', letterSpacing: '0.15em', marginBottom: '6px' }}>
            想读原典？
          </div>
          <Link href="/library" style={{ fontSize: '15px', color: 'var(--ac)', fontWeight: 500, letterSpacing: '0.1em', textDecoration: 'none' }}>
            📜 查阅古籍原典库 — 紫微斗数全集 / 全书 / 骨髓赋 →
          </Link>
        </div>
      </article>

      {/* 页脚 */}
      <footer style={{ borderTop: '1px solid rgba(184,146,42,0.15)', padding: '20px 24px', textAlign: 'center', fontSize: '13px', color: 'var(--tx-3)', letterSpacing: '0.1em' }}>
        <div style={{ marginBottom: '6px' }}>紫微研究 · 基于倪海厦体系研究整理 · 仅供传统文化学习与娱乐参考</div>
        <div style={{ opacity: 0.85 }}>本平台不构成任何医疗、投资、法律或重大决策建议</div>
      </footer>
    </div>
    </>
  );
}

function Section({ title, children, gradient, minimal }: { title: string; children: React.ReactNode; gradient?: boolean; minimal?: boolean }) {
  return (
    <section style={{ marginBottom: minimal ? '24px' : '32px' }}>
      <h2 style={{
        display: 'inline-flex',
        alignItems: 'center',
        gap: '8px',
        fontSize: '15px',
        color: 'var(--ac)',
        fontWeight: 600,
        letterSpacing: '0.2em',
        marginBottom: '12px',
      }}>
        <span style={{ width: '4px', height: '14px', background: 'var(--ac)', borderRadius: '2px' }} />
        {title}
      </h2>
      <div style={{
        background: gradient
          ? 'linear-gradient(135deg, rgba(212,169,72,0.12) 0%, rgba(184,146,42,0.04) 100%)'
          : 'var(--bg-card)',
        border: '1px solid rgba(184,146,42,0.15)',
        borderRadius: '10px',
        padding: minimal ? '14px 18px' : '20px 22px',
      }}>
        {children}
      </div>
    </section>
  );
}
