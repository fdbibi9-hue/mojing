'use client';

/**
 * / — 墨荆 · 月衡档案
 * 冷月灰的纸面、星雪银的卡片、极夜蓝的装订线。
 * 四盘立命，目录分命相卜；人生 K 线等综合入口统一收进 /comprehensive。
 */
import { useEffect, useMemo, useState } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import SiteHeader from '@/components/SiteHeader';
import { usePointRules } from '@/lib/client/pricing';
import { describeCosts } from '@/lib/purchase/shared';
import { useHistory } from '@/lib/ziwei/history';
import { PILLARS, getSystems, type Tradition } from '@/lib/catalog';

const P0_SYSTEMS = [
  { href: '/chart', mark: '紫', name: '紫微斗数', en: 'ZIWEI · 12 PALACES', desc: '十四主星与十二宫位。先把盘算准，再谈解读。' },
  { href: '/bazi', mark: '八', name: '子平八字', en: 'BAZI · FOUR PILLARS', desc: '四柱、十神、藏干、真太阳时与大运流年。' },
  { href: '/vedic', mark: '梵', name: '吠陀占星', en: 'VEDIC · TRUE EPHEMERIS', desc: '上升、二十七宿与 Vimshottari 大运。' },
];

const MODEL_ROWS = [
  { name: 'Claude', list: 'OPUS 4.5 / SONNET 4.5 / HAIKU 5.5' },
  { name: 'Gemini', list: '4 HYDROGEN / 3.8 FLASH / 3.6 FLASH' },
  { name: '国产通用', list: 'GLM-5.4 / Qwen 3.8 / Kimi K3 / DeepSeek V4.1' },
  { name: '专用补充', list: 'GPT-6 LUNA / SPARK X2.6 / XING 4.1' },
];

export default function HomePage() {
  const [picker, setPicker] = useState(false);
  const [flight, setFlight] = useState<{ id: number; x: number; y: number } | null>(null);
  const [tradition, setTradition] = useState<Tradition>('east');
  const router = useRouter();
  const pointRules = usePointRules(!!picker);
  const { history, ready } = useHistory();
  const lastChart = ready ? history[0] : null;

  useEffect(() => {
    if (!picker) return;
    const onKey = (e: KeyboardEvent) => { if (e.key === 'Escape') setPicker(false); };
    const prev = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    window.addEventListener('keydown', onKey);
    return () => { document.body.style.overflow = prev; window.removeEventListener('keydown', onKey); };
  }, [picker]);

  const pillars = useMemo(() => PILLARS.map((pillar) => {
    const list = getSystems(tradition, pillar.id);
    return { ...pillar, list, live: list.filter((x) => x.status === 'live') };
  }), [tradition]);

  const openLast = () => {
    if (!lastChart) return;
    try {
      sessionStorage.setItem('zwOpenChart', 'last');
      sessionStorage.setItem('zwOpenChartEntry', JSON.stringify(lastChart));
    } catch { /* ignore */ }
    router.push('/chart');
  };

  return (
    <div className="atl-page moon-home">
      <SiteHeader label="主页" />

      <main>
        <div className="moon-shell">
          <section className="moon-hero" aria-labelledby="moon-home-title">
            <div className="moon-hero__paper atl-rise">
              <div className="moon-eyebrow">
                <span>SHUSHU STUDIO / 墨荆</span>
                <span className="moon-eyebrow__vol"><i /> MOON LEDGER · VOL.15</span>
              </div>

              <h1 id="moon-home-title" className="moon-title">
                <span>术数</span>
                <em>研习</em>
              </h1>
              <div className="moon-hero__en">A LEDGER OF TIME<br />EAST &amp; WEST · SINCE 2024</div>
              <p className="moon-lede">
                天地有常，术数有衡。我们把历法、星曜、宫位与象意拆成可推演的秩序，<br />
                把散落在古籍里的经验整理成<b>可检索、可复核</b>的文本。
              </p>

              <div className="moon-hero__actions">
                <button type="button" className="atl-btn atl-btn--jade" onClick={(e) => { const r = e.currentTarget.getBoundingClientRect(); setFlight({ id: Date.now(), x: Math.round(r.left + r.width / 2), y: Math.round(r.top + r.height / 2) }); setPicker(true); window.setTimeout(() => setFlight(null), 760); }} aria-haspopup="dialog" aria-controls="start-chart-dialog">
                  开始排盘 <span aria-hidden>↗</span>
                </button>
                <Link href="/catalog" className="atl-btn atl-btn--ink">三盘与全部术数 <span aria-hidden>→</span></Link>
              </div>

              <div className="moon-hero__stats" aria-label="站内概览">
                <div className="moon-stat"><b>03</b><span>主盘 / CHARTS</span></div>
                <div className="moon-stat"><b>30+</b><span>术数门类 / SYSTEMS</span></div>
                <div className="moon-stat"><b>LOCAL</b><span>本地排盘 / ENGINE</span></div>
              </div>
            </div>

            <aside className="moon-orbit moon-orbit--index" aria-label="三盘立命入口">
              <div className="moon-orbit__caption" style={{ marginTop: 0 }}>
                <b>三盘立命</b>
                <span>THREE CHARTS / ONE HORIZON</span>
              </div>
              <p className="moon-orbit__intro">紫微看宫位，八字看气运，吠陀看星轨。<br />三张盘，各自回答不同尺度的问题。</p>
              <div className="moon-orbit__links" style={{ gridTemplateColumns: '1fr', gap: 9, marginTop: 22 }}>
                {P0_SYSTEMS.map((p, i) => (
                  <Link key={p.href} href={p.href} className="moon-orbit__link" style={{ borderRadius: 14, padding: '13px 15px' }}>
                    <span>0{i + 1}</span>
                    <b style={{ flex: 1, textAlign: 'left', fontFamily: 'var(--font-serif, serif)', fontWeight: 500, fontSize: 14, letterSpacing: '.06em' }}>{p.name.replace(' · 命盘', '')}</b>
                    <b aria-hidden>↗</b>
                  </Link>
                ))}
              </div>
              <div className="moon-orbit__indexfoot">
                <span>LOCAL ENGINE</span><span>EAST / WEST</span>
              </div>
            </aside>
          </section>

          {lastChart && (
            <button type="button" className="moon-last" onClick={openLast}>
              <span>
                <span className="moon-last__k">CONTINUE · 上次排盘</span>
                <span className="moon-last__t">
                  {lastChart.label} <span>· {new Date(lastChart.usedAt).toLocaleString('zh-CN', { month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })}</span>
                </span>
              </span>
              <span className="moon-last__go" aria-hidden>→</span>
            </button>
          )}

          <section className="moon-thesis" aria-label="墨荆的 AI 观">
            <div className="moon-thesis__label">01 / 术数观<br />THE THESIS</div>
            <div className="moon-thesis__body">
              <p>
                三套主盘，三十余门术数，一座持续生长的知识库。墨荆把散落在古籍、口传与地方经验里的判断，
                收进同一张可检索、可复核的桌面。<b>盘面由本地引擎计算，资料由主库校验，解读由多模型协同完成。</b>
                我们不把命理包装成一句不可追问的断言，而是把时间、关系与阶段摊开，让每一个判断都能回到盘面、原文与出处。
              </p>
              <p>
                AI 不是替天行道的签筒，而是一盏照进档案库的灯。它读原典、对宫位、标出证据，
                把一条判断的来路与边界写清楚；它不替你决定，只让你在看清之后，仍然愿意走自己的路。
              </p>
            </div>
          </section>

          <section className="moon-section" aria-labelledby="moon-charts-title">
            <div className="moon-section__head">
              <div>
                <div className="moon-section__no">02 / THREE CHARTS</div>
                <h2 id="moon-charts-title">三盘立命，<em>各观其象</em></h2>
              </div>
              <p>紫微看宫位，八字看气运，吠陀看星轨。先选一张盘，再把问题放回它自己的尺度。</p>
            </div>
            <div className="moon-chart-list">
              {P0_SYSTEMS.map((p, i) => (
                <Link key={p.href} href={p.href} className="moon-chart-card">
                  <span className="moon-chart-card__mark" aria-hidden>{p.mark}</span>
                  <span className="moon-chart-card__body">
                    <b>{p.name}</b>
                    <small>0{i + 1} / {p.en}</small>
                    <p>{p.desc}</p>
                  </span>
                  <span className="moon-chart-card__go" aria-hidden>↗</span>
                </Link>
              ))}
            </div>
            <p className="moon-chart-note">
              七政四余不列入主盘排序，仍在 <Link href="/qizheng">全部术数</Link> 中保留命盘与卜卦入口。
            </p>
          </section>

          <section className="moon-section" aria-labelledby="moon-catalog-title">
            <div className="moon-section__head">
              <div>
                <div className="moon-section__no">03 / CATALOG</div>
                <h2 id="moon-catalog-title">命 · 相 · 卜，<em>各有其位</em></h2>
              </div>
              <div className="moon-tabs" role="group" aria-label="选择东玄或西玄">
                {(['east', 'west'] as Tradition[]).map((t) => (
                  <button key={t} type="button" className={`moon-tab${tradition === t ? ' is-on' : ''}`} onClick={() => setTradition(t)} aria-pressed={tradition === t}>
                    {t === 'east' ? '东玄 EAST' : '西玄 WEST'}
                  </button>
                ))}
              </div>
            </div>

            <div className="moon-pillars">
              {pillars.map((pillar, i) => (
                <Link key={pillar.id} href={`/catalog?tradition=${tradition}&pillar=${pillar.id}`} className="moon-pillar">
                  <span className="moon-pillar__no">0{i + 1} / {tradition === 'east' ? 'EAST' : 'WEST'}</span>
                  <span className="moon-pillar__mark" aria-hidden>{pillar.name.slice(0, 1)}</span>
                  <h3>{pillar.name}</h3>
                  <small>{pillar.en}</small>
                  <p>{pillar.note}</p>
                  <span className="moon-pillar__foot">
                    <b>{pillar.live.length}</b>
                    <span>已接 / {pillar.list.length} · 查看目录 →</span>
                  </span>
                </Link>
              ))}
            </div>

            <div className="moon-models" aria-label="站内模型">
              {MODEL_ROWS.map((m) => (
                <div key={m.name} className="moon-model">
                  <b><i />{m.name}</b>
                  <span>{m.list}</span>
                </div>
              ))}
            </div>
            <Link href="/models" className="moon-models__more">
              各模型能做什么、什么场景该选谁 <span aria-hidden>→</span>
            </Link>
          </section>

          <footer className="moon-foot">
            <div className="moon-foot__row">
              <div className="moon-foot__brand">墨荆<small>SHUSHU STUDIO · MOON LEDGER 16 · V1.0.18</small></div>
              <div className="moon-foot__links">
                <Link href="/terms">服务条款</Link>
                <Link href="/privacy">隐私政策</Link>
                <a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener noreferrer">工信部备案查询</a>
              </div>
            </div>
            <p>紫微 / 八字 / 吠陀 / 七政四余 / 诸家术数。盘面由本地算法计算，AI 生成内容仅供传统文化研究与娱乐参考，不具预测效力，不构成医疗、投资、法律或重大决策建议。</p>
          </footer>
        </div>
      </main>

      {picker && flight && (
        <span key={flight.id} className="moon-flight" style={{ left: flight.x, top: flight.y, '--fx': `${flight.x}px`, '--fy': `${flight.y}px` } as React.CSSProperties} aria-hidden />
      )}
      {picker && (
        <div id="start-chart-dialog" className="atl-modal-mask" role="dialog" aria-modal="true" aria-labelledby="start-chart-title" onClick={() => setPicker(false)}>
          <div onClick={(e) => e.stopPropagation()} className="atl-modal">
            <div className="atl-modal__head">
              <div>
                <div className="atl-kicker">START · CHART</div>
                <h2 id="start-chart-title">开始排盘</h2>
                <p>三套主盘，选一套开始；资料在盘面内填写。</p>
              </div>
              <button type="button" onClick={() => setPicker(false)} className="atl-modal__close" aria-label="关闭开始排盘">关闭</button>
            </div>

            <div className="atl-modal__grid">
              {P0_SYSTEMS.map((p, i) => (
                <Link key={p.href} href={p.href} className="atl-modal__item">
                  <b>{p.mark} · {p.name}</b>
                  <small>0{i + 1} / {p.en}</small>
                  <span>{p.desc}</span>
                </Link>
              ))}
            </div>

            <Link href="/buqua" onClick={() => setPicker(false)} className="atl-modal__item" style={{ display: 'block', marginTop: 8 }}>
              <b>紫微卜卦 · 问事盘</b>
              <small>HORARY / ZIWEI</small>
              <span>以问事当下起盘，不推大限流年。</span>
            </Link>
            <p className="atl-modal__hint">{pointRules ? `${describeCosts(pointRules)}；` : ''}登录后使用。内容仅供传统文化研究与娱乐参考。</p>
          </div>
        </div>
      )}
    </div>
  );
}
