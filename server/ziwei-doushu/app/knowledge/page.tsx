/**
 * /knowledge — 墨荆 · 术数总库
 *
 * 这是知识库的唯一总入口：
 *   1. 全部术数体系（东玄/西玄 × 命/相/卜，含开发中与资料收集状态）
 *   2. 全部已有资料（古籍原典 + 五套专题资料 + 紫微 182 专题）
 *
 * 目录只展示真实存在的资料入口；未完成的体系保留登记与状态，不伪造内容。
 */

import Link from 'next/link';
import SiteHeader from '@/components/SiteHeader';
import { ALL_STARS, ALL_TOPICS, getKnowledge, STAR_BRIEF_SEO, STAR_TO_SLUG } from '@/lib/seo/knowledge';
import { TOPIC_LABEL } from '@/lib/ziwei/db-analysis';
import { DATASET_SETS } from '@/lib/knowledge-datasets';
import { ALL_BOOKS, TOTAL_PARAGRAPHS } from '@/lib/classics';
import { STATUS_META, SYSTEMS, type Pillar, type SystemEntry, type Tradition } from '@/lib/catalog';

export const metadata = {
  title: '术数总库 · 墨荆知识库 · 东玄西玄全部术数与资料',
  description: '墨荆知识库：汇总东玄、西玄全部术数体系与已有资料。含紫微斗数 14 主星 × 13 宫位 182 项专题、八字/梅花/皇极/塔罗/面相专题资料，以及紫微斗数全集、全书、骨髓赋古籍原典。',
  keywords: ['术数知识库', '东玄', '西玄', '紫微斗数', '八字', '梅花易数', '塔罗', '面相', '古籍原典'],
};

const GROUPS: { key: string; tradition: Tradition; pillar: Pillar; label: string; en: string; note: string }[] = [
  { key: 'east-ming', tradition: 'east', pillar: 'ming', label: '东玄 · 命', en: 'EAST / NATAL', note: '以出生时间与命定参数推一生' },
  { key: 'east-xiang', tradition: 'east', pillar: 'xiang', label: '东玄 · 相', en: 'EAST / FORM', note: '观形貌、观环境，以象断吉凶' },
  { key: 'east-bu', tradition: 'east', pillar: 'bu', label: '东玄 · 卜', en: 'EAST / DIVINATION', note: '因事起占，问一时之机' },
  { key: 'west-ming', tradition: 'west', pillar: 'ming', label: '西玄 · 命', en: 'WEST / NATAL', note: '本命盘、类型学与灵魂路径' },
  { key: 'west-xiang', tradition: 'west', pillar: 'xiang', label: '西玄 · 相', en: 'WEST / FORM', note: '掌型、颅相、符号与天象征象' },
  { key: 'west-bu', tradition: 'west', pillar: 'bu', label: '西玄 · 卜', en: 'WEST / DIVINATION', note: '牌卡、符文、骰子与择时占' },
];

const TOPIC_COUNT = ALL_STARS.length * ALL_TOPICS.length;
const LIVE_COUNT = SYSTEMS.filter((s) => s.status === 'live').length;
const MATERIAL_COUNT = DATASET_SETS.length + ALL_BOOKS.length;
const KNOWLEDGE_COUNT = SYSTEMS.filter((s) => !!s.knowledge).length;

function SystemCard({ item }: { item: SystemEntry }) {
  const meta = STATUS_META[item.status];
  const href = item.knowledge || (item.status === 'live' ? item.route : undefined);
  const side = item.knowledge ? '资料' : item.status === 'live' && item.route ? '排盘' : '—';

  const body = (
    <>
      <span className="kbv2-kmark" aria-hidden="true">{item.name.slice(0, 1)}</span>
      <span className="kbv2-kbody">
        <span className="kbv2-kname">
          <b>{item.name}</b>
          <small>{item.en || item.group}</small>
          {item.knowledge && <i>有资料</i>}
        </span>
        <span className="kbv2-kdesc">{item.desc}</span>
      </span>
      <span className="kbv2-kside">
        <em data-tone={meta.tone}>{meta.label}</em>
        {side !== '—' && <small>{side} →</small>}
      </span>
    </>
  );

  if (href) {
    return <Link href={href} className={`kbv2-kcard is-live${item.knowledge ? ' has-knowledge' : ''}`}>{body}</Link>;
  }
  return <div className="kbv2-kcard is-muted">{body}</div>;
}

export default function KnowledgeHomePage() {
  return (
    <div className="atl-page atl-inner kbv2-page">
      <style dangerouslySetInnerHTML={{ __html: KB_STYLE }} />
      <SiteHeader label="知识库" current="knowledge" />

      <main className="atl-shell">
        <section className="kbv2-hero" aria-labelledby="kbv2-title">
          <div className="kbv2-hero__copy">
            <div className="kbv2-kicker">MOJING INDEX · 知识库</div>
            <h1 id="kbv2-title">术数总库<span>。</span></h1>
            <p>
              不只是一座紫微资料库。东玄与西玄、命相卜六门，全部在此编目；
              有资料的直接入卷，未完成的标明状态。先看总目，再入专题。
            </p>
            <div className="kbv2-hero__meta">
              <span>ALL SYSTEMS</span>
              <b>六门 · 全部术数</b>
              <span>ALL MATERIALS</span>
              <b>古籍 · 专题 · 182 页</b>
            </div>
          </div>
          <div className="kbv2-seal" aria-hidden="true">
            <span className="kbv2-seal__ring" />
            <b>藏</b>
            <small>{String(SYSTEMS.length).padStart(2, '0')} SYSTEMS</small>
          </div>
        </section>

        <div className="kbv2-stats" aria-label="知识库统计">
          <div><b>{SYSTEMS.length}</b><span>术数体系</span><small>全部登记</small></div>
          <div><b>{LIVE_COUNT}</b><span>可直接排盘</span><small>已接引擎</small></div>
          <div><b>{MATERIAL_COUNT}</b><span>套文献资料</span><small>古籍与专题</small></div>
          <div><b>{TOPIC_COUNT}</b><span>紫微专题</span><small>14 主星 × 13 宫</small></div>
        </div>

        <nav className="kbv2-jump" aria-label="知识库导航">
          <a href="#systems">术数总目 <b>{SYSTEMS.length}</b></a>
          <a href="#materials">文献资料 <b>{MATERIAL_COUNT}</b></a>
          <a href="#stars">紫微专题 <b>{TOPIC_COUNT}</b></a>
          <a href="/library" className="is-out">古籍原典 <b>{ALL_BOOKS.length}</b> ↗</a>
        </nav>

        <section id="systems" className="kbv2-section" aria-labelledby="kbv2-systems-title">
          <div className="kbv2-sechead">
            <div>
              <div className="kbv2-kicker">01 / ALL SYSTEMS</div>
              <h2 id="kbv2-systems-title">术数总目</h2>
            </div>
            <p>共 {SYSTEMS.length} 门，其中 {LIVE_COUNT} 门可直接排盘；{KNOWLEDGE_COUNT} 门已有知识库资料入口。</p>
          </div>

          {GROUPS.map((group) => {
            const items = SYSTEMS.filter((s) => s.tradition === group.tradition && s.pillar === group.pillar);
            return (
              <section key={group.key} className="kbv2-group" aria-label={group.label}>
                <div className="kbv2-grouphead">
                  <div className="kbv2-grouphead__title">
                    <span className="kbv2-grouphead__mark" aria-hidden="true" />
                    <h3>{group.label}</h3>
                    <small>{group.en}</small>
                  </div>
                  <div className="kbv2-grouphead__meta">
                    <span>{group.note}</span>
                    <b>{String(items.length).padStart(2, '0')}<small>门</small></b>
                  </div>
                </div>
                <div className="kbv2-kgrid">
                  {items.map((item) => <SystemCard key={item.id} item={item} />)}
                </div>
              </section>
            );
          })}
        </section>

        <section id="materials" className="kbv2-section" aria-labelledby="kbv2-materials-title">
          <div className="kbv2-sechead">
            <div>
              <div className="kbv2-kicker">02 / ALL MATERIALS</div>
              <h2 id="kbv2-materials-title">文献与资料</h2>
            </div>
            <p>古籍原典 {ALL_BOOKS.length} 部、专题资料 {DATASET_SETS.length} 套，皆可从这里进入正文。</p>
          </div>

          <div className="kbv2-material-grid">
            <Link href="/library" className="kbv2-library">
              <span className="kbv2-library__seal" aria-hidden="true">藏</span>
              <span className="kbv2-library__body">
                <span className="kbv2-kicker">CLASSICS / 古籍原典</span>
                <b>古籍原典库</b>
                <small>紫微斗数全集 · 全书 · 骨髓赋，全文检索与分段对照。</small>
                <span className="kbv2-library__stats">
                  <em>{ALL_BOOKS.length} 部</em>
                  <em>{TOTAL_PARAGRAPHS} 段精华</em>
                  <em>全文搜索</em>
                </span>
                <span className="kbv2-go">进入古籍库 <i>→</i></span>
              </span>
            </Link>

            {DATASET_SETS.map((set) => (
              <Link key={set.id} href={`/knowledge-datasets?set=${set.id}`} className="kbv2-dcard">
                <span className="kbv2-dcard__top">
                  <span className="kbv2-dcard__icon" aria-hidden="true">{set.icon}</span>
                  <span className="kbv2-dcard__en">{set.en}</span>
                </span>
                <b>{set.name}</b>
                <small>{set.source}</small>
                <p>{set.desc}</p>
                <span className="kbv2-dcard__tags">
                  {set.tags.map((tag) => <em key={tag}>{tag}</em>)}
                </span>
                <span className="kbv2-go">进入资料 <i>→</i></span>
              </Link>
            ))}
          </div>

          <div className="kbv2-books" aria-label="古籍原典书目">
            {ALL_BOOKS.map((book, i) => {
              const paragraphs = book.chapters.reduce((sum, chapter) => sum + chapter.paragraphs.length, 0);
              return (
                <Link key={book.slug} href={`/library/${book.slug}`} className="kbv2-book">
                  <span className="kbv2-book__no">{String(i + 1).padStart(2, '0')}</span>
                  <span className="kbv2-book__body">
                    <b>《{book.title}》</b>
                    <small>{book.dynasty} · {book.author}</small>
                    <em>{book.chapters.length} 章 · {paragraphs} 段</em>
                  </span>
                  <span className="kbv2-book__go">→</span>
                </Link>
              );
            })}
          </div>
        </section>

        <section id="stars" className="kbv2-section kbv2-stars" aria-labelledby="kbv2-stars-title">
          <div className="kbv2-sechead">
            <div>
              <div className="kbv2-kicker">03 / ZIWEI · 182 TOPICS</div>
              <h2 id="kbv2-stars-title">紫微专题</h2>
            </div>
            <p>十四主星 × 十三宫位，一星一页、按宫查义；每页附古籍原文对照。</p>
          </div>

          <div className="kb-star-grid">
            {ALL_STARS.map((star) => (
              <article key={star} className="kb-star">
                <div className="kb-star__head">
                  <b className="kb-star__name">{star}</b>
                  <span className="kb-star__en">{STAR_TO_SLUG[star].toUpperCase()} · 14 STARS</span>
                </div>
                <p className="kb-star__desc">{STAR_BRIEF_SEO[star] || ''}</p>
                <div className="kb-star__topics">
                  {ALL_TOPICS.map((topic) => {
                    const knowledge = getKnowledge(star, topic);
                    return (
                      <Link key={topic} href={`/knowledge/${STAR_TO_SLUG[star]}/${topic}`}>
                        入{knowledge.palaceName} · {TOPIC_LABEL[topic]}
                      </Link>
                    );
                  })}
                </div>
              </article>
            ))}
          </div>
        </section>

        <footer className="kbv2-foot">
          <span>墨荆 · 术数总库</span>
          <p>所有内容仅供传统文化研究与娱乐参考，不构成医疗、法律、投资或人生决策建议。</p>
        </footer>
      </main>
    </div>
  );
}

const KB_STYLE = `
.kbv2-page { background: transparent !important; min-height: 100vh; padding-bottom: 120px; color: #E9DDC7; }
.kbv2-page .atl-shell { position: relative; }
.kbv2-hero { position: relative; display: grid; grid-template-columns: minmax(0, 1fr) 236px; gap: 30px; align-items: center; margin: 18px 0 0; padding: clamp(24px, 4.2vw, 48px); border: 1px solid rgba(200,169,106,.38); border-radius: 28px; overflow: hidden; background: radial-gradient(500px 330px at 92% 0%, rgba(200,169,106,.20), transparent 68%), radial-gradient(420px 300px at 0% 100%, rgba(151,125,191,.09), transparent 72%), linear-gradient(145deg, #2B1E0E 0%, #1A1209 52%, #140D06 100%); box-shadow: 0 28px 76px rgba(0,0,0,.42), inset 1px 1px 0 rgba(228,196,127,.14); }
.kbv2-hero::before { content: ''; position: absolute; inset: 0; background-image: linear-gradient(rgba(200,169,106,.055) 1px, transparent 1px), linear-gradient(90deg, rgba(200,169,106,.045) 1px, transparent 1px); background-size: 28px 28px; opacity: .55; pointer-events: none; mask-image: linear-gradient(120deg, #000, transparent 72%); }
.kbv2-hero::after { content: ''; position: absolute; left: 0; top: 0; bottom: 0; width: 1px; background: linear-gradient(180deg, transparent, #E4C47F 35%, rgba(228,196,127,.1) 80%); opacity: .8; }
.kbv2-hero__copy { position: relative; z-index: 1; min-width: 0; }
.kbv2-kicker { font-family: var(--font-mono, "JetBrains Mono", monospace); font-size: 9.5px; letter-spacing: .28em; color: #C8A96A; text-transform: uppercase; }
.kbv2-hero h1 { margin: 12px 0 14px; font-family: var(--font-serif, "Songti SC", "STSong", Georgia, serif); font-size: clamp(48px, 7.2vw, 86px); line-height: .98; letter-spacing: .04em; color: #F5E7C8; font-weight: 600; }
.kbv2-hero h1 span { color: #E4C47F; }
.kbv2-hero__copy > p { max-width: 610px; margin: 0; font-size: 13.5px; line-height: 1.95; letter-spacing: .03em; color: rgba(233,221,199,.70); }
.kbv2-hero__meta { display: flex; flex-wrap: wrap; gap: 8px 16px; align-items: baseline; margin-top: 24px; padding-top: 14px; border-top: 1px solid rgba(200,169,106,.20); }
.kbv2-hero__meta span { font-family: var(--font-mono, monospace); font-size: 8px; letter-spacing: .2em; color: rgba(233,221,199,.38); }
.kbv2-hero__meta b { font-size: 12px; font-weight: 600; color: #E4C47F; letter-spacing: .06em; }
.kbv2-seal { position: relative; width: 206px; height: 206px; margin-inline: auto; display: grid; place-items: center; border: 1px solid rgba(200,169,106,.38); border-radius: 50%; background: radial-gradient(circle at 35% 28%, rgba(228,196,127,.12), transparent 55%), rgba(15,10,5,.30); box-shadow: inset 0 0 42px rgba(200,169,106,.08), 0 0 46px rgba(200,169,106,.06); }
.kbv2-seal::before, .kbv2-seal::after { content: ''; position: absolute; border-radius: 50%; border: 1px solid rgba(200,169,106,.18); pointer-events: none; }
.kbv2-seal::before { inset: 10px; }
.kbv2-seal::after { inset: 26px; border-style: dashed; opacity: .65; }
.kbv2-seal__ring { position: absolute; inset: -1px; border-radius: 50%; border: 1px solid transparent; border-top-color: rgba(228,196,127,.55); border-right-color: rgba(228,196,127,.12); transform: rotate(-28deg); }
.kbv2-seal b { position: relative; z-index: 1; font-family: var(--font-serif, "Songti SC", serif); font-size: 94px; line-height: 1; font-weight: 500; color: #E4C47F; text-shadow: 0 0 34px rgba(228,196,127,.18); }
.kbv2-seal small { position: absolute; bottom: 34px; font-family: var(--font-mono, monospace); font-size: 8px; letter-spacing: .24em; color: rgba(233,221,199,.44); }
.kbv2-stats { display: grid; grid-template-columns: repeat(4, minmax(0,1fr)); margin-top: 10px; border: 1px solid rgba(200,169,106,.22); border-radius: 18px; overflow: hidden; background: rgba(29,20,9,.46); }
.kbv2-stats > div { min-height: 92px; padding: 16px 18px; border-left: 1px solid rgba(200,169,106,.16); }
.kbv2-stats > div:first-child { border-left: 0; }
.kbv2-stats b { display: block; font-family: var(--font-serif, serif); font-size: 30px; line-height: 1; font-weight: 600; color: #E4C47F; letter-spacing: .02em; }
.kbv2-stats span { display: block; margin-top: 8px; font-size: 11.5px; color: #F5E7C8; letter-spacing: .08em; }
.kbv2-stats small { display: block; margin-top: 4px; font-size: 9px; color: rgba(233,221,199,.40); letter-spacing: .05em; }
.kbv2-jump { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 14px; }
.kbv2-jump a { display: inline-flex; align-items: center; gap: 8px; min-height: 34px; padding: 0 13px; border-radius: 999px; border: 1px solid rgba(200,169,106,.24); background: rgba(200,169,106,.055); color: rgba(233,221,199,.72); text-decoration: none; font-size: 11px; letter-spacing: .06em; transition: .2s ease; }
.kbv2-jump a:hover { color: #F5E7C8; border-color: rgba(228,196,127,.52); background: rgba(200,169,106,.12); }
.kbv2-jump a b { color: #E4C47F; font-family: var(--font-mono, monospace); font-size: 10px; }
.kbv2-jump a.is-out { margin-left: auto; color: #E4C47F; }
.kbv2-section { margin-top: 52px; scroll-margin-top: 92px; }
.kbv2-sechead { display: flex; align-items: flex-end; justify-content: space-between; gap: 22px; flex-wrap: wrap; padding-bottom: 18px; border-bottom: 1px solid rgba(200,169,106,.24); }
.kbv2-sechead h2 { margin: 9px 0 0; font-family: var(--font-serif, "Songti SC", serif); font-size: clamp(30px, 4vw, 46px); line-height: 1; font-weight: 600; color: #F5E7C8; letter-spacing: .06em; }
.kbv2-sechead p { max-width: 430px; margin: 0; font-size: 11.5px; line-height: 1.8; color: rgba(233,221,199,.52); }
.kbv2-group { padding-top: 28px; }
.kbv2-grouphead { display: flex; align-items: flex-end; justify-content: space-between; gap: 14px; margin-bottom: 11px; }
.kbv2-grouphead__title { display: flex; align-items: baseline; gap: 9px; flex-wrap: wrap; }
.kbv2-grouphead__mark { width: 14px; height: 2px; display: inline-block; background: linear-gradient(90deg,#E4C47F,rgba(228,196,127,.1)); }
.kbv2-grouphead h3 { margin: 0; font-family: var(--font-serif, serif); font-size: 20px; font-weight: 600; color: #F5E7C8; letter-spacing: .12em; }
.kbv2-grouphead__title small { font-family: var(--font-mono, monospace); font-size: 8px; letter-spacing: .17em; color: rgba(233,221,199,.36); }
.kbv2-grouphead__meta { display: flex; align-items: baseline; gap: 14px; }
.kbv2-grouphead__meta span { font-size: 10px; color: rgba(233,221,199,.42); }
.kbv2-grouphead__meta b { font-family: var(--font-serif, serif); font-size: 18px; color: #C8A96A; font-weight: 500; }
.kbv2-grouphead__meta b small { margin-left: 2px; font-family: inherit; font-size: 9px; color: rgba(233,221,199,.38); }
.kbv2-kgrid { display: grid; grid-template-columns: repeat(auto-fit, minmax(290px, 1fr)); gap: 8px; }
.kbv2-kcard { display: flex; align-items: flex-start; gap: 11px; min-height: 108px; padding: 14px; border: 1px solid rgba(200,169,106,.20); border-radius: 16px; background: radial-gradient(190px 130px at 100% 0%, rgba(200,169,106,.07), transparent 70%), linear-gradient(145deg, rgba(43,30,14,.82), rgba(24,16,8,.86)); color: #E9DDC7; text-decoration: none; box-shadow: inset 1px 1px 0 rgba(228,196,127,.05); transition: border-color .2s ease, background .2s ease, transform .2s ease; }
.kbv2-kcard.is-live:hover { border-color: rgba(228,196,127,.54); background: radial-gradient(210px 150px at 100% 0%, rgba(200,169,106,.14), transparent 70%), linear-gradient(145deg, rgba(55,39,18,.94), rgba(30,20,10,.94)); transform: translateY(-1px); }
.kbv2-kcard.is-muted { opacity: .60; }
.kbv2-kmark { flex: 0 0 36px; width: 36px; height: 36px; display: grid; place-items: center; border-radius: 10px; border: 1px solid rgba(200,169,106,.28); background: rgba(200,169,106,.10); color: #E4C47F; font-family: var(--font-serif, serif); font-size: 17px; }
.kbv2-kbody { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 5px; }
.kbv2-kname { display: flex; align-items: baseline; gap: 7px; flex-wrap: wrap; }
.kbv2-kname b { font-size: 13.5px; font-weight: 600; color: #F5E7C8; letter-spacing: .04em; }
.kbv2-kname small { font-family: var(--font-mono, monospace); font-size: 7.5px; letter-spacing: .10em; color: rgba(233,221,199,.34); }
.kbv2-kname i { font-style: normal; padding: 2px 5px; border-radius: 999px; border: 1px solid rgba(200,169,106,.26); background: rgba(200,169,106,.08); color: #E4C47F; font-size: 8px; letter-spacing: .03em; }
.kbv2-kdesc { display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; font-size: 10.5px; line-height: 1.65; color: rgba(233,221,199,.53); }
.kbv2-kside { flex: 0 0 48px; padding-top: 2px; text-align: right; }
.kbv2-kside em { display: inline-block; padding: 3px 6px; border-radius: 999px; border: 1px solid rgba(200,169,106,.20); color: rgba(233,221,199,.48); font-size: 8px; font-style: normal; white-space: nowrap; }
.kbv2-kside em[data-tone="live"] { color: #E4C47F; border-color: rgba(200,169,106,.44); background: rgba(200,169,106,.09); }
.kbv2-kside em[data-tone="collecting"] { color: #C8A6D6; border-color: rgba(151,125,191,.30); background: rgba(151,125,191,.08); }
.kbv2-kside em[data-tone="closed"] { opacity: .62; }
.kbv2-kside small { display: block; margin-top: 6px; color: #C8A96A; font-size: 8.5px; white-space: nowrap; }
.kbv2-material-grid { display: grid; grid-template-columns: repeat(12, minmax(0,1fr)); gap: 10px; margin-top: 18px; }
.kbv2-library, .kbv2-dcard { border: 1px solid rgba(200,169,106,.24); border-radius: 20px; background: radial-gradient(220px 160px at 100% 0%, rgba(200,169,106,.10), transparent 70%), linear-gradient(145deg, rgba(43,30,14,.86), rgba(24,16,8,.90)); text-decoration: none; color: #E9DDC7; box-shadow: inset 1px 1px 0 rgba(228,196,127,.06); transition: border-color .2s ease, transform .2s ease, background .2s ease; }
.kbv2-library:hover, .kbv2-dcard:hover { border-color: rgba(228,196,127,.54); background: radial-gradient(240px 180px at 100% 0%, rgba(200,169,106,.16), transparent 70%), linear-gradient(145deg, rgba(55,39,18,.96), rgba(30,20,10,.94)); transform: translateY(-1px); }
.kbv2-library { grid-column: span 6; position: relative; display: flex; gap: 18px; padding: 24px; overflow: hidden; }
.kbv2-library::after { content: ''; position: absolute; right: -42px; bottom: -58px; width: 180px; height: 180px; border: 1px solid rgba(200,169,106,.18); border-radius: 50%; box-shadow: 0 0 0 18px rgba(200,169,106,.025), 0 0 0 36px rgba(200,169,106,.018); pointer-events: none; }
.kbv2-library__seal { flex: 0 0 82px; width: 82px; height: 82px; display: grid; place-items: center; border-radius: 50%; border: 1px solid rgba(200,169,106,.42); background: rgba(200,169,106,.08); font-family: var(--font-serif, serif); font-size: 39px; color: #E4C47F; }
.kbv2-library__body { position: relative; z-index: 1; display: flex; flex-direction: column; align-items: flex-start; min-width: 0; }
.kbv2-library__body > b { margin-top: 8px; font-family: var(--font-serif, serif); font-size: 28px; font-weight: 600; letter-spacing: .08em; color: #F5E7C8; }
.kbv2-library__body > small { margin-top: 6px; font-size: 11px; line-height: 1.7; color: rgba(233,221,199,.56); }
.kbv2-library__stats { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 13px; }
.kbv2-library__stats em { font-style: normal; padding: 3px 7px; border-radius: 999px; border: 1px solid rgba(200,169,106,.22); color: #C8A96A; font-size: 9px; }
.kbv2-go { display: inline-flex; gap: 6px; align-items: center; margin-top: 15px; color: #E4C47F; font-size: 10.5px; letter-spacing: .08em; }
.kbv2-go i { font-style: normal; transition: transform .2s ease; }
.kbv2-library:hover .kbv2-go i, .kbv2-dcard:hover .kbv2-go i { transform: translateX(3px); }
.kbv2-dcard { grid-column: span 3; display: flex; flex-direction: column; align-items: flex-start; padding: 17px; min-height: 230px; }
.kbv2-dcard__top { display: flex; align-items: center; justify-content: space-between; gap: 8px; width: 100%; }
.kbv2-dcard__icon { width: 34px; height: 34px; display: grid; place-items: center; border: 1px solid rgba(200,169,106,.30); border-radius: 10px; background: rgba(200,169,106,.09); color: #E4C47F; font-family: var(--font-serif, serif); font-size: 16px; }
.kbv2-dcard__en { font-family: var(--font-mono, monospace); font-size: 7px; letter-spacing: .12em; color: rgba(233,221,199,.32); text-align: right; }
.kbv2-dcard > b { margin-top: 13px; font-size: 15px; color: #F5E7C8; letter-spacing: .05em; }
.kbv2-dcard > small { margin-top: 4px; font-size: 9.5px; line-height: 1.5; color: rgba(233,221,199,.45); }
.kbv2-dcard > p { margin: 9px 0 0; font-size: 10px; line-height: 1.7; color: rgba(233,221,199,.55); display: -webkit-box; -webkit-line-clamp: 3; -webkit-box-orient: vertical; overflow: hidden; }
.kbv2-dcard__tags { display: flex; flex-wrap: wrap; gap: 4px; margin-top: 10px; }
.kbv2-dcard__tags em { font-style: normal; font-size: 8px; padding: 2px 5px; border-radius: 999px; border: 1px solid rgba(200,169,106,.17); color: rgba(200,169,106,.82); }
.kbv2-dcard .kbv2-go { margin-top: auto; padding-top: 13px; }
.kbv2-books { display: grid; grid-template-columns: repeat(3, minmax(0,1fr)); gap: 8px; margin-top: 10px; }
.kbv2-book { display: flex; align-items: center; gap: 11px; min-height: 76px; padding: 13px 14px; border: 1px solid rgba(200,169,106,.18); border-radius: 15px; background: rgba(43,30,14,.44); color: #E9DDC7; text-decoration: none; transition: .2s ease; }
.kbv2-book:hover { border-color: rgba(228,196,127,.42); background: rgba(200,169,106,.08); }
.kbv2-book__no { flex: 0 0 24px; font-family: var(--font-mono, monospace); font-size: 9px; color: #C8A96A; }
.kbv2-book__body { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 2px; }
.kbv2-book__body b { font-family: var(--font-serif, serif); font-size: 14px; font-weight: 600; color: #F5E7C8; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.kbv2-book__body small { font-size: 9px; color: rgba(233,221,199,.44); }
.kbv2-book__body em { font-style: normal; font-size: 9px; color: rgba(200,169,106,.74); }
.kbv2-book__go { color: #C8A96A; font-size: 13px; }
.kbv2-stars .kb-star { border-radius: 18px; transition: border-color .2s ease, transform .2s ease; }
.kbv2-stars .kb-star:hover { border-color: rgba(228,196,127,.48); transform: translateY(-1px); }
.kbv2-foot { display: flex; align-items: center; justify-content: space-between; gap: 16px; flex-wrap: wrap; margin-top: 56px; padding-top: 18px; border-top: 1px solid rgba(200,169,106,.18); }
.kbv2-foot span { font-family: var(--font-mono, monospace); font-size: 9px; letter-spacing: .18em; color: #C8A96A; }
.kbv2-foot p { margin: 0; font-size: 9.5px; color: rgba(233,221,199,.36); }
@media (max-width: 980px) {
  .kbv2-hero { grid-template-columns: 1fr; }
  .kbv2-seal { display: none; }
  .kbv2-library { grid-column: span 12; }
  .kbv2-dcard { grid-column: span 4; }
  .kbv2-books { grid-template-columns: 1fr 1fr; }
}
@media (max-width: 700px) {
  .kbv2-page { padding-bottom: 118px; }
  .kbv2-hero { border-radius: 24px; padding: 23px 19px 20px; margin-top: 10px; }
  .kbv2-hero h1 { font-size: clamp(44px, 13vw, 62px); }
  .kbv2-hero__copy > p { font-size: 12px; line-height: 1.85; }
  .kbv2-hero__meta { gap: 7px 12px; margin-top: 18px; }
  .kbv2-hero__meta span { width: 100%; margin-top: 3px; }
  .kbv2-stats { grid-template-columns: 1fr 1fr; }
  .kbv2-stats > div { min-height: 78px; padding: 13px 14px; border-left: 0; border-top: 1px solid rgba(200,169,106,.16); }
  .kbv2-stats > div:nth-child(odd) { border-right: 1px solid rgba(200,169,106,.16); }
  .kbv2-stats > div:nth-child(-n+2) { border-top: 0; }
  .kbv2-stats b { font-size: 25px; }
  .kbv2-jump { gap: 6px; }
  .kbv2-jump a { min-height: 31px; padding: 0 10px; font-size: 10px; }
  .kbv2-jump a.is-out { margin-left: 0; }
  .kbv2-section { margin-top: 38px; }
  .kbv2-sechead { display: block; padding-bottom: 14px; }
  .kbv2-sechead h2 { font-size: 34px; }
  .kbv2-sechead p { margin-top: 9px; font-size: 10.5px; }
  .kbv2-group { padding-top: 22px; }
  .kbv2-grouphead { align-items: flex-start; }
  .kbv2-grouphead__meta span { display: none; }
  .kbv2-kgrid { grid-template-columns: 1fr; }
  .kbv2-kcard { min-height: 94px; padding: 12px; }
  .kbv2-kdesc { font-size: 10px; }
  .kbv2-material-grid { display: flex; flex-direction: column; }
  .kbv2-library { padding: 18px; gap: 13px; }
  .kbv2-library__seal { flex-basis: 59px; width: 59px; height: 59px; font-size: 29px; }
  .kbv2-library__body > b { font-size: 23px; }
  .kbv2-dcard { min-height: 0; padding: 15px; }
  .kbv2-dcard > p { -webkit-line-clamp: 4; }
  .kbv2-books { grid-template-columns: 1fr; }
  .kbv2-stars .kb-star { padding: 15px 15px 14px; }
  .kbv2-foot { display: block; margin-top: 38px; }
  .kbv2-foot p { margin-top: 7px; line-height: 1.7; }
}
`;
