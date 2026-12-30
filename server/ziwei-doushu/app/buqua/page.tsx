'use client';
/**
 * /buqua — 紫微斗数 · 卜卦盘（紫占）
 *
 * 以问事当下的时间起一张紫微盘，按所问之事取用神宫，直看用神宫与三方四正；
 * 不推大限、流年。盘面由本地算法生成，断网也能起盘。
 */
import { useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import ChartBoard from '@/components/ChartBoard';
import ReadingChat from '@/components/ReadingChat';
import SiteHeader from '@/components/SiteHeader';
import AgreementModal from '@/components/AgreementModal';
import PlacePicker from '@/components/ui/PlacePicker';
import { chargePoints } from '@/lib/client/points';
import { usePointRules } from '@/lib/client/pricing';
import { formatRule, pointCost } from '@/lib/purchase/shared';
import {
  buildHoraryResult,
  HORARY_CATEGORIES,
  type HoraryCategory,
  type HoraryResult,
} from '@/lib/ziwei/horary';

function pad(n: number): string {
  return String(n).padStart(2, '0');
}

function nowLocalInput(): string {
  const d = new Date();
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function parseLocalInput(value: string): { year: number; month: number; day: number; clockHour: number; clockMinute: number } | null {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/.exec(value);
  if (!m) return null;
  return {
    year: Number(m[1]), month: Number(m[2]), day: Number(m[3]),
    clockHour: Number(m[4]), clockMinute: Number(m[5]),
  };
}

export default function BuquaPage() {
  const [question, setQuestion] = useState('');
  const pointRules = usePointRules();
  const castCost = pointRules ? pointCost(pointRules.chart, pointRules.ziweiSurcharge) : null;
  const [category, setCategory] = useState<HoraryCategory>('career');
  const [timeMode, setTimeMode] = useState<'now' | 'custom'>('now');
  const [customTime, setCustomTime] = useState('');
  const [gender, setGender] = useState<'male' | 'female'>('male');
  const [province, setProvince] = useState('北京市');
  const [city, setCity] = useState('北京');
  const [longitude, setLongitude] = useState(116.4);
  const [casting, setCasting] = useState(false);
  const [err, setErr] = useState('');
  const [result, setResult] = useState<HoraryResult | null>(null);
  const [castMeta, setCastMeta] = useState<{ datetime: string; longitude: number } | null>(null);

  useEffect(() => setCustomTime(nowLocalInput()), []);

  const selectedCategory = useMemo(
    () => HORARY_CATEGORIES.find((c) => c.id === category) || HORARY_CATEGORIES[0],
    [category],
  );

  const cast = async () => {
    if (casting) return;
    setErr('');
    let when: { year: number; month: number; day: number; clockHour: number; clockMinute: number } | null = null;
    let datetime = '';
    if (timeMode === 'now') {
      const d = new Date();
      when = { year: d.getFullYear(), month: d.getMonth() + 1, day: d.getDate(), clockHour: d.getHours(), clockMinute: d.getMinutes() };
      datetime = `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
    } else {
      when = parseLocalInput(customTime);
      datetime = customTime;
    }
    if (!when) { setErr('请选择有效的问事时间。'); return; }
    if (!city) { setErr('请选择问事地点，用于真太阳时校正。'); return; }

    const charged = await chargePoints('chart', 'ziwei');
    if (!charged.ok) return;
    setCasting(true);
    try {
      const next = buildHoraryResult({
        question: question.trim().slice(0, 240),
        category,
        ...when,
        province,
        city,
        longitude,
        gender,
      });
      setResult(next);
      setCastMeta({ datetime, longitude });
      window.setTimeout(() => {
        document.getElementById('buqua-result')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
      }, 40);
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setCasting(false);
    }
  };

  const reset = () => {
    setResult(null);
    setCastMeta(null);
    window.scrollTo({ top: 0, behavior: 'smooth' });
  };

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      <AgreementModal />
      <SiteHeader label="紫微 · 卜卦" current="buqua" />

      <main className="zg-container" style={{ paddingTop: 28, paddingBottom: 64 }}>
        <div className="text-center mb-7">
          <div style={{ fontSize: 10.5, letterSpacing: '0.45em', color: 'var(--tx-3)' }}>ZI WEI · HORARY</div>
          <h1 style={{ fontSize: 'clamp(26px, 4.4vw, 38px)', color: 'var(--tx-0)', letterSpacing: '0.16em', fontWeight: 700, marginTop: 8 }}>
            紫微卜卦
          </h1>
          <p style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 8, lineHeight: 1.9, letterSpacing: '0.04em' }}>
            以问事当下的时间起一张紫微盘，不推大限流年；取用神宫直看，来因宫辅参。
          </p>
          <p style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 4 }}>
            真太阳时 · 本地起盘 · 仅供传统文化研究与娱乐参考
          </p>
        </div>

        <section className="ui-card ui-card--paper" style={{ padding: 18, borderRadius: 18, maxWidth: 880, margin: '0 auto' }}>
          <div className="flex items-center justify-between gap-3 mb-3">
            <div>
              <div style={{ fontSize: 11, letterSpacing: '0.28em', color: 'var(--tx-3)' }}>ASK · ONE THING</div>
              <div style={{ fontSize: 16, color: 'var(--tx-0)', letterSpacing: '0.08em', marginTop: 2 }}>把要问的事收成一句话</div>
            </div>
            <div className="ui-chip">时间起盘</div>
          </div>

          <label style={{ display: 'block', fontSize: 12, color: 'var(--tx-2)', marginBottom: 6 }}>所问之事</label>
          <textarea
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
            maxLength={240}
            rows={3}
            placeholder="例如：这次换工作，接下来三个月该注意什么？"
            style={{
              width: '100%', resize: 'vertical', minHeight: 78, boxSizing: 'border-box',
              background: 'var(--bg-1)', border: '1px solid var(--bdr)', borderRadius: 12,
              color: 'var(--tx-0)', padding: '11px 12px', fontSize: 14, lineHeight: 1.7, outline: 'none',
            }}
          />
          <div className="text-right" style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 3 }}>{question.length}/240</div>

          <div style={{ marginTop: 14 }}>
            <div style={{ fontSize: 12, color: 'var(--tx-2)', marginBottom: 7 }}>问事类别 <span style={{ color: 'var(--tx-3)' }}>· 决定用神宫</span></div>
            <div className="flex flex-wrap gap-2">
              {HORARY_CATEGORIES.map((c) => {
                const active = c.id === category;
                return (
                  <button
                    key={c.id}
                    type="button"
                    onClick={() => setCategory(c.id)}
                    title={c.hint}
                    style={{
                      border: `1px solid ${active ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
                      background: active ? 'var(--ac-bg)' : 'transparent',
                      color: active ? 'var(--ac)' : 'var(--tx-2)',
                      borderRadius: 999, padding: '6px 12px', fontSize: 12, cursor: 'pointer',
                      transition: 'all .16s ease', whiteSpace: 'nowrap',
                    }}
                  >
                    {c.label}
                  </button>
                );
              })}
            </div>
            <div style={{ fontSize: 11, color: 'var(--tx-3)', marginTop: 6 }}>用神宫：{selectedCategory.palace.endsWith('宫') ? selectedCategory.palace : `${selectedCategory.palace}宫`} · {selectedCategory.hint}</div>
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 gap-4" style={{ marginTop: 16 }}>
            <div>
              <div style={{ fontSize: 12, color: 'var(--tx-2)', marginBottom: 6 }}>起盘时间</div>
              <div className="flex gap-2 mb-2">
                {([['now', '此刻起盘'], ['custom', '指定时间']] as const).map(([k, label]) => (
                  <button
                    key={k}
                    type="button"
                    onClick={() => setTimeMode(k)}
                    style={{
                      flex: 1, border: `1px solid ${timeMode === k ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
                      background: timeMode === k ? 'var(--ac-bg)' : 'transparent',
                      color: timeMode === k ? 'var(--ac)' : 'var(--tx-2)',
                      borderRadius: 999, padding: '7px 10px', fontSize: 12, cursor: 'pointer',
                    }}
                  >
                    {label}
                  </button>
                ))}
              </div>
              {timeMode === 'now' ? (
                <div style={{ fontSize: 11.5, color: 'var(--tx-3)', lineHeight: 1.7, padding: '7px 0' }}>
                  点击「起盘」时取当下时间，并按地点换算真太阳时。
                </div>
              ) : (
                <input
                  type="datetime-local"
                  value={customTime}
                  onChange={(e) => setCustomTime(e.target.value)}
                  style={{
                    width: '100%', boxSizing: 'border-box', background: 'var(--bg-1)',
                    border: '1px solid var(--bdr)', borderRadius: 10, color: 'var(--tx-0)',
                    padding: '9px 10px', fontSize: 13, outline: 'none',
                  }}
                />
              )}
            </div>

            <div>
              <div style={{ fontSize: 12, color: 'var(--tx-2)', marginBottom: 6 }}>问事地点</div>
              <PlacePicker
                province={province}
                city={city}
                longitude={longitude}
                onChange={(p, c, lon) => { setProvince(p); setCity(c); setLongitude(lon); }}
                label="问事地点"
                eyebrow="ASKING PLACE · 真太阳时"
              />
              <div style={{ fontSize: 11, color: 'var(--tx-3)', marginTop: 6 }}>用于真太阳时校正；默认北京，可改。</div>
            </div>
          </div>

          <div className="flex flex-wrap items-center justify-between gap-3" style={{ marginTop: 16 }}>
            <div className="flex items-center gap-2">
              <span style={{ fontSize: 12, color: 'var(--tx-2)' }}>问卦人</span>
              {([['male', '男'], ['female', '女']] as const).map(([k, label]) => (
                <button
                  key={k}
                  type="button"
                  onClick={() => setGender(k)}
                  style={{
                    border: `1px solid ${gender === k ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
                    background: gender === k ? 'var(--ac-bg)' : 'transparent',
                    color: gender === k ? 'var(--ac)' : 'var(--tx-2)',
                    borderRadius: 999, padding: '5px 13px', fontSize: 12, cursor: 'pointer',
                  }}
                >
                  {label}
                </button>
              ))}
            </div>
            <button
              type="button"
              onClick={cast}
              disabled={casting}
              className="ui-btn ui-btn--gold"
              style={{ minWidth: 132, opacity: casting ? 0.6 : 1 }}
            >
              {casting ? '起盘中…' : '起卜卦盘'}
            </button>
          </div>

          {err && <div style={{ marginTop: 10, fontSize: 12, color: 'var(--ji)' }}>{err}</div>}
          <p style={{ marginTop: 12, fontSize: 10.5, color: 'var(--tx-3)', lineHeight: 1.7 }}>
            {castCost === null ? '' : castCost > 0 ? `起盘每次 ${formatRule(castCost)} 积分；` : '起盘免费；'}同一时间、地点重复起盘会得到同一张盘。卜卦为传统术数取象，不构成对未来的确定性判断。
          </p>
        </section>

        {result && castMeta && (
          <section id="buqua-result" style={{ marginTop: 26 }}>
            <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
              <div>
                <div style={{ fontSize: 11, letterSpacing: '0.3em', color: 'var(--tx-3)' }}>HORARY CHART</div>
                <div style={{ fontSize: 16, color: 'var(--tx-0)', letterSpacing: '0.08em', marginTop: 2 }}>
                  {result.categoryLabel} · {result.focusName.endsWith('宫') ? result.focusName : `${result.focusName}宫`}
                </div>
              </div>
              <button type="button" onClick={reset} className="ui-btn ui-btn--ghost ui-btn--sm">重新起盘</button>
            </div>

            <div className="grid grid-cols-1 lg:grid-cols-[minmax(0,1fr)_minmax(0,480px)] xl:grid-cols-[minmax(0,1fr)_minmax(0,520px)]" style={{ gap: 16, alignItems: 'start' }}>
              <div className="min-w-0">
                <ChartBoard
                  chart={result.chart}
                  horary={{
                    focusBranch: result.focusBranch,
                    title: '紫微卜卦盘',
                    subtitle: `${result.solarAt} · ${result.city} · 真太阳时`,
                  }}
                />
              </div>
              <div className="min-w-0">
                <div className="ui-card ui-card--ink" style={{ padding: 16, borderRadius: 16, marginBottom: 12 }}>
                  <div className="flex flex-wrap gap-2 mb-3">
                    <span className="ui-chip">用神 · {result.focusName.endsWith('宫') ? result.focusName : `${result.focusName}宫`}</span>
                    <span className="ui-chip">真太阳时 · {result.solarAt}</span>
                    {result.laiYin && <span className="ui-chip">来因 · {result.laiYin.name.endsWith('宫') ? result.laiYin.name : `${result.laiYin.name}宫`}</span>}
                  </div>
                  <div style={{ fontSize: 12.5, color: 'var(--tx-1)', lineHeight: 1.9 }}>
                    <div><b style={{ color: 'var(--tx-0)' }}>所问：</b>{result.question || '未填写具体问题，按用神宫取象。'}</div>
                    <div style={{ marginTop: 4 }}><b style={{ color: 'var(--tx-0)' }}>用神宫：</b>{result.focusName.endsWith('宫') ? result.focusName : `${result.focusName}宫`} · {result.focus.stars.length ? result.focus.stars.slice(0, 8).map((s) => `${s.name}${s.siHua ? `化${s.siHua}` : ''}`).join(' · ') : '空宫（借对宫）'}</div>
                    <div style={{ marginTop: 4 }}><b style={{ color: 'var(--tx-0)' }}>三方四正：</b>{result.trine.map((p) => p.name.endsWith('宫') ? p.name : `${p.name}宫`).join(' · ')}</div>
                  </div>
                  <div style={{ height: 1, background: 'var(--bdr)', margin: '12px 0' }} />
                  <div style={{ fontSize: 11.5, color: 'var(--tx-3)', lineHeight: 1.8 }}>
                    直看法：先看用神宫星曜与四化，再看三方四正加减；来因宫只作起因与关注点的辅参。
                  </div>
                </div>

                <ReadingChat
                  key={`${castMeta.datetime}-${result.focusBranch}-${result.category}`}
                  api="/api/shushu/ziwei-buqua"
                  input={{
                    method: 'ziwei-buqua',
                    datetime: castMeta.datetime,
                    city: result.city,
                    longitude: castMeta.longitude,
                    gender,
                    question: result.question,
                    category: result.category,
                  }}
                  localKind="shushu"
                  localResult={result.localResult as unknown as Record<string, unknown>}
                  storageKey="zwBuquaModel"
                  placeholder="针对这件事继续追问…"
                  quick={[
                    '这件事的核心阻力是什么？',
                    '接下来三个月我该怎么做？',
                    '从用神宫看，有没有被我忽略的线索？',
                    '换一个问法：如果我现在行动，盘面提示什么？',
                  ]}
                />
              </div>
            </div>

            <div className="text-center" style={{ marginTop: 20 }}>
              <Link href="/chart" style={{ fontSize: 12, color: 'var(--ac)', textDecoration: 'none', letterSpacing: '0.08em' }}>
                去看本命紫微盘 →
              </Link>
            </div>
          </section>
        )}
      </main>
    </div>
  );
}
