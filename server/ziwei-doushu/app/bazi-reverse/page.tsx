'use client';
/**
 * /bazi-reverse — 盲派反查时辰
 * 输入出生年月日（时辰未知）+ 人生大事年份，反推当前最贴合候选。
 */
import { reverseHour, REVERSE_CLUE_OPTIONS, type ReverseClues } from '@/lib/bazi/reverse';
import { useEffect, useMemo, useState } from 'react';
import Link from 'next/link';
import SiteHeader from '@/components/SiteHeader';
import ReadingChat from '@/components/ReadingChat';

type EventType = 'marry' | 'child' | 'wealthGain' | 'promote' | 'wealthLoss' | 'disaster' | 'move' | 'study' | 'careerChange' | 'marryBreak' | 'bereave' | 'custom';

const EVENT_LABEL: Record<EventType, string> = {
  marry: '结婚/确立关系', child: '添丁/子女出生', wealthGain: '明显进财',
  promote: '升职/事业跃迁', wealthLoss: '大额支出/损失', disaster: '健康事件（就医/手术）',
  move: '搬家/置业/迁居', study: '升学/考试/毕业', careerChange: '转行/创业/换赛道',
  marryBreak: '分手/离婚/解除关系', bereave: '至亲健康事件/离别',
  custom: '自定义事件',
};

const CLUE_LABEL: Record<keyof ReverseClues, string> = {
  face: '脸型', sleep: '睡姿', whorl: '发旋', pinky: '小指长度', siblings: '手足数量',
};

const EVENT_TYPES = (Object.keys(EVENT_LABEL) as EventType[]).filter((t) => t !== 'custom');

const DRAFT_KEY = 'zwBaziReverseDraft';
const HISTORY_KEY = 'zwBaziReverseHistory';

type ReverseHistory = { ts: number; year: string; month: string; day: string; gender: 'male' | 'female'; city: string; events: { year: string; type: EventType }[]; customs: { year: string; label: string; tone: 'good' | 'bad' }[]; clues: ReverseClues };

function readHistory(): ReverseHistory[] {
  try { const raw = localStorage.getItem(HISTORY_KEY); const arr = raw ? JSON.parse(raw) : []; return Array.isArray(arr) ? arr.slice(0, 8) : []; } catch { return []; }
}

const HOUR_VALUE: Record<string, number> = {
  子: 0, 丑: 2, 寅: 4, 卯: 6, 辰: 8, 巳: 10, 午: 12, 未: 14, 申: 16, 酉: 18, 戌: 20, 亥: 22,
};

const CLOCK_STEPS = [
  { n: '01', title: '事件为纲', body: '先填 3–5 件年份确定的大事；脸型、睡姿、发旋、小指只在同分候选间做参考，不再前置筛选。' },
  { n: '02', title: '六亲与性格', body: '手足、子女、处事风格只作旁证；现代生育、迁移与后天经历会改变表现，不能单条定盘。' },
  { n: '03', title: '三至五件大事', body: '升学、转行、婚育、破财、手术、至亲离别；年份要确定，事件越多越能拉开差距。' },
  { n: '04', title: '大运流年定盘', body: '大运看十年背景，流年看应期；同一候选能让多件大事同时走通，且反证少，才更可信。' },
];

interface Hit { year: number; type: EventType; detail: string; score: number }
interface Candidate {
  hourBranch: string; hourName: string; clock: string;
  score: number; clueScore: number; matched: number; contrary: number; totalEvents: number;
  pillars: { label: string; ganzhi: string; shiShenGan: string }[];
  dayMaster: string; strengthLevel: string; dayunStartAge: number | null;
  hits: Hit[]; missed: number[];
}

export default function BaziReversePage() {
  const [year, setYear] = useState('');
  const [month, setMonth] = useState('');
  const [day, setDay] = useState('');
  const [gender, setGender] = useState<'male' | 'female'>('male');
  const [city, setCity] = useState('');
  const [events, setEvents] = useState<{ year: string; type: EventType }[]>([{ year: '', type: 'marry' }]);
  const [customs, setCustoms] = useState<{ year: string; label: string; tone: 'good' | 'bad' }[]>([]);
  const [clues, setClues] = useState<ReverseClues>({});
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [result, setResult] = useState<{ candidates: Candidate[] } | null>(null);

  const dayOptions = useMemo(() => {
    const y = parseInt(year, 10);
    const m = parseInt(month, 10);
    const count = y >= 1900 && m >= 1 && m <= 12 ? new Date(y, m, 0).getDate() : 31;
    return Array.from({ length: count }, (_, i) => i + 1);
  }, [year, month]);

  useEffect(() => {
    const d = parseInt(day, 10);
    if (d > dayOptions.length) setDay(String(dayOptions.length));
  }, [dayOptions, day]);

  const [history, setHistory] = useState<ReverseHistory[]>([]);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [draftNote, setDraftNote] = useState('');

  // 草稿：误划退出/切后台后回来还在；历史：最近 8 次反查参数可一键载入。
  useEffect(() => {
    setHistory(readHistory());
    try {
      const raw = localStorage.getItem(DRAFT_KEY);
      if (!raw) return;
      const d = JSON.parse(raw) as Partial<ReverseHistory>;
      if (d.year) setYear(d.year);
      if (d.month) setMonth(d.month);
      if (d.day) setDay(d.day);
      if (d.gender === 'male' || d.gender === 'female') setGender(d.gender);
      if (typeof d.city === 'string') setCity(d.city);
      if (Array.isArray(d.events) && d.events.length) setEvents(d.events.slice(0, 12));
      if (Array.isArray(d.customs)) setCustoms(d.customs.slice(0, 10));
      if (d.clues && typeof d.clues === 'object') setClues(d.clues);
      if (d.year || d.month || d.day) setDraftNote('已恢复上次填写');
    } catch { /* ignore */ }
  }, []);

  useEffect(() => {
    const t = window.setTimeout(() => {
      try {
        localStorage.setItem(DRAFT_KEY, JSON.stringify({ year, month, day, gender, city, events, customs, clues, ts: Date.now() }));
      } catch { /* ignore */ }
    }, 350);
    return () => window.clearTimeout(t);
  }, [year, month, day, gender, city, events, customs, clues]);

  const applyHistory = (h: ReverseHistory) => {
    setYear(h.year); setMonth(h.month); setDay(h.day); setGender(h.gender); setCity(h.city || '');
    setEvents(h.events.length ? h.events : [{ year: '', type: 'marry' }]);
    setCustoms(h.customs || []); setClues(h.clues || {});
    setResult(null); setError(''); setHistoryOpen(false);
    window.setTimeout(() => document.getElementById('br-form')?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 60);
  };

  const setEvent = (i: number, patch: Partial<{ year: string; type: EventType }>) => {
    setEvents((ev) => ev.map((e, k) => (k === i ? { ...e, ...patch } : e)));
  };

  const submit = async () => {
    setError('');
    setResult(null);
    const y = parseInt(year);
    if (!y || y < 1900 || y > 2026) { setError('请输入出生年份（1900–2026）'); return; }
    if (!month || !day) { setError('请选择出生月日'); return; }
    const m = parseInt(month), d = parseInt(day);
    const dt = new Date(y, m - 1, d);
    if (dt.getFullYear() !== y || dt.getMonth() !== m - 1 || dt.getDate() !== d) {
      setError("这个公历日期不存在，请检查月份和日期"); return;
    }
    const valid = events
      .filter((e) => e.year && parseInt(e.year) >= 1900 && parseInt(e.year) <= 2026)
      .map((e) => ({ year: parseInt(e.year), type: e.type }));
    const validCustoms = customs
      .filter((c) => c.year && parseInt(c.year) >= 1900 && parseInt(c.year) <= 2026 && c.label.trim())
      .map((c) => ({ year: parseInt(c.year), type: 'custom' as const, label: c.label.trim().slice(0, 40), tone: c.tone }));
    const all = [...valid, ...validCustoms];
    if (!all.length) { setError('至少填一件大事的年份（预置或自定义均可）'); return; }

    setLoading(true);
    try {
      const data = reverseHour({ year: y, month: m, day: d, gender, city: city.trim() || undefined, events: all, clues });
      setResult(data);
      const item: ReverseHistory = { ts: Date.now(), year, month, day, gender, city, events, customs, clues };
      setHistory((prev) => {
        const next = [item, ...prev].slice(0, 8);
        try { localStorage.setItem(HISTORY_KEY, JSON.stringify(next)); } catch { /* ignore */ }
        return next;
      });
    } catch {
      setError('网络异常，请稍后重试');
    } finally {
      setLoading(false);
    }
  };

  const inputStyle: React.CSSProperties = {
    background: 'var(--bg-2)', border: '1px solid var(--bdr)', color: 'var(--tx-0)',
    borderRadius: '10px', padding: '9px 12px', fontSize: '15px', width: '100%', outline: 'none',
  };
  const labelStyle: React.CSSProperties = { display: 'block', fontSize: '13px', color: 'var(--tx-2)', marginBottom: '6px' };

  const top = result?.candidates?.[0];
  const second = result?.candidates?.[1];
  const scoreGap = top && second ? Math.round((top.score - second.score) * 10) / 10 : 0;
  const topBaziInput: Record<string, unknown> | null = top ? {
    calendar: 'solar', year: parseInt(year), month: parseInt(month), day: parseInt(day),
    hour: HOUR_VALUE[top.hourBranch] ?? 0, minute: 30, gender,
    city: city.trim() || undefined,
    name: '盲派反查候选',
  } : null;
  const setClue = (key: keyof ReverseClues, value: string) => {
    setClues((prev) => ({ ...prev, [key]: value ? (value as never) : undefined }));
  };

  return (
    <>
    <SiteHeader label="墨荆 · 盲派反查" />
    <main className="br-root" style={{ maxWidth: 760, margin: '0 auto', padding: '24px 16px 60px' }}>
      <div className="text-center" style={{ marginBottom: 24 }}>
        <h1 style={{ fontSize: 'clamp(26px, 5vw, 38px)', fontWeight: 700, letterSpacing: '0.18em', color: 'var(--tx-0)' }}>盲派反查时辰</h1>
        <p style={{ color: 'var(--tx-2)', fontSize: 13, lineHeight: 1.8, letterSpacing: '0.06em', maxWidth: '36em', marginInline: 'auto' }}>
          已知出生年月日、不知时辰？输入几件人生里程碑的年份，用传统口诀「以事定时」趣味反推最贴合的时辰。结果为传统命理口诀的程序化匹配演示，仅供娱乐，不具备预测效力。
        </p>
        <div className="br-tools">
          {draftNote && <span className="br-draft-note">✓ {draftNote}，草稿会自动保存</span>}
          {history.length > 0 && (
            <button type="button" className="br-history-btn" onClick={() => setHistoryOpen((v) => !v)}>
              历史反查 · {history.length}
            </button>
          )}
        </div>
        {historyOpen && (
          <div className="br-history">
            <div className="br-history__head">
              <b>最近反查参数</b>
              <button type="button" onClick={() => setHistoryOpen(false)} aria-label="关闭历史">×</button>
            </div>
            {history.map((h) => (
              <button key={h.ts} type="button" className="br-history__item" onClick={() => applyHistory(h)}>
                <span>{h.year}-{String(h.month).padStart(2, '0')}-{String(h.day).padStart(2, '0')} · {h.gender === 'male' ? '男' : '女'}</span>
                <em>{h.events.filter((e) => e.year).length + h.customs.filter((c) => c.year && c.label.trim()).length} 件大事 · {new Date(h.ts).toLocaleString('zh-CN', { month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })}</em>
              </button>
            ))}
          </div>
        )}
      </div>

      {/* ── 校时路径（公开资料口径）── */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-2" style={{ marginBottom: 18 }}>
        {CLOCK_STEPS.map((s) => (
          <div key={s.n} className="ui-card ui-card--ink ui-card--tight" style={{ padding: '13px 13px 12px' }}>
            <div className="ui-card__eyebrow"><span className="ui-card__dot" />STEP {s.n}</div>
            <div style={{ marginTop: 6, fontSize: 13.5, fontWeight: 600, color: 'var(--tx-1)' }}>{s.title}</div>
            <p style={{ marginTop: 5, fontSize: 11, lineHeight: 1.65, color: 'var(--tx-3)' }}>{s.body}</p>
          </div>
        ))}
      </div>

      {/* ── 基础信息 ── */}
      <div id="br-form" className="br-card" style={{ background: 'var(--bg-1)', border: '1px solid var(--bdr)', borderRadius: 16, padding: 20, marginBottom: 18 }}>
        <h3 style={{ color: 'var(--ac)', fontSize: 14, letterSpacing: '0.3em', textAlign: 'center', marginBottom: 18 }}>── 出生信息（公历）──</h3>
        <div className="br-date-grid">
          <div>
            <label style={labelStyle}>出生年份</label>
            <input type="number" inputMode="numeric" placeholder="如 1990" value={year} min={1900} max={2026}
              onChange={(e) => setYear(e.target.value)} style={inputStyle} />
          </div>
          <div>
            <label style={labelStyle}>月份</label>
            <select value={month} onChange={(e) => setMonth(e.target.value)} style={inputStyle}>
              <option value="">月份</option>
              {Array.from({ length: 12 }, (_, i) => i + 1).map((m) => <option key={m} value={m}>{m} 月</option>)}
            </select>
          </div>
          <div>
            <label style={labelStyle}>日期</label>
            <select value={day} onChange={(e) => setDay(e.target.value)} style={inputStyle}>
              <option value="">日期</option>
              {dayOptions.map((d) => <option key={d} value={d}>{d} 日</option>)}
            </select>
          </div>
        </div>
        <div className="br-gender-grid">
          <div>
            <label style={labelStyle}>性别</label>
            <div style={{ display: 'flex', gap: 10 }}>
              {(['male', 'female'] as const).map((g) => (
                <button key={g} type="button" onClick={() => setGender(g)}
                  style={{
                    ...inputStyle, flex: 1, cursor: 'pointer',
                    borderColor: gender === g ? 'var(--ac)' : 'var(--bdr)',
                    background: gender === g ? 'var(--ac-bg)' : 'var(--bg-2)',
                    color: gender === g ? 'var(--ac)' : 'var(--tx-2)',
                  }}>{g === 'male' ? '♂ 男' : '♀ 女'}</button>
              ))}
            </div>
          </div>
          <div>
            <label style={labelStyle}>出生城市（可选，真太阳时）</label>
            <input type="text" placeholder="如 北京" value={city} onChange={(e) => setCity(e.target.value)} style={inputStyle} />
          </div>
        </div>

        <details style={{ margin: '4px 0 6px', background: 'var(--bg-2)', border: '1px solid var(--bdr)', borderRadius: 12, padding: '10px 12px' }}>
          <summary style={{ cursor: 'pointer', fontSize: 12.5, color: 'var(--tx-2)', letterSpacing: '0.06em' }}>
            辅助体征（可选，仅同分时参考）
          </summary>
          <div className="br-clue-grid">
            {(Object.keys(REVERSE_CLUE_OPTIONS) as (keyof ReverseClues)[]).map((key) => (
              <div key={key}>
                <label style={labelStyle}>{CLUE_LABEL[key]}</label>
                <select value={clues[key] || ''} onChange={(e) => setClue(key, e.target.value)} style={inputStyle}>
                  <option value="">未填 / 不确定</option>
                  {REVERSE_CLUE_OPTIONS[key].map((o) => <option key={o.value} value={o.value}>{o.label}</option>)}
                </select>
              </div>
            ))}
          </div>
          <p style={{ fontSize: 11, color: 'var(--tx-3)', lineHeight: 1.65, marginTop: 8 }}>
            口径：脸型/睡姿/发旋/小指按「四正、四生、四库」三组粗筛，来自民间反推时辰说法，没有统一权威口径；现代剖腹产、后天习惯与手足数量会干扰，因此不参与大事得分主排序，只在两盘同分时作参考。
          </p>
        </details>

        {/* ── 人生大事 ── */}
        <h3 style={{ color: 'var(--ac)', fontSize: 14, letterSpacing: '0.3em', textAlign: 'center', margin: '22px 0 16px' }}>── 人生大事（至少一件）──</h3>
        <p style={{ fontSize: 11.5, color: 'var(--tx-3)', lineHeight: 1.7, margin: '-8px 0 12px', textAlign: 'center' }}>
          建议填 3–5 件年份确定的大事；只有 1 件时，多个时辰可能同时吻合。
        </p>
        {events.map((ev, i) => (
          <div key={i} className="br-event-row">
            <input type="number" inputMode="numeric" placeholder="年份" value={ev.year}
              onChange={(e) => setEvent(i, { year: e.target.value })}
              className="br-year-input" style={{ ...inputStyle, width: '100%', minWidth: 0 }} />
            <select value={ev.type} onChange={(e) => setEvent(i, { type: e.target.value as EventType })}
              className="br-type-select" style={{ ...inputStyle, width: '100%', minWidth: 0 }}>
              {EVENT_TYPES.map((t) => (
                <option key={t} value={t}>{EVENT_LABEL[t]}</option>
              ))}
            </select>
            <button type="button" onClick={() => setEvents((arr) => (arr.length > 1 ? arr.filter((_, k) => k !== i) : arr))}
              className="br-del" style={{ border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-3)', borderRadius: 10, padding: '9px 10px', cursor: 'pointer', flexShrink: 0 }}>×</button>
          </div>
        ))}
        <button type="button" onClick={() => setEvents((arr) => [...arr, { year: '', type: 'wealthGain' }])}
          style={{ border: '1px dashed var(--ac-bdr)', background: 'transparent', color: 'var(--ac)', borderRadius: 10, padding: '8px 14px', cursor: 'pointer', width: '100%', fontSize: 13 }}>
          ＋ 添加一件大事
        </button>

        <div style={{ fontSize: 12, color: 'var(--tx-3)', margin: '16px 0 10px', letterSpacing: '0.06em' }}>
          自定义事件（可选）—— 写你自己的大事，如「开店」「考上研究生」「和某某在一起」；引擎按关键词归类到上面的类别，识别不了就按通用「以事定时」规则核岁运关系。
        </div>
        {customs.map((c, i) => (
          <div key={`c-${i}`} className="br-custom-row">
            <input type="number" inputMode="numeric" placeholder="年份" value={c.year}
              onChange={(e) => setCustoms((arr) => arr.map((x, k) => (k === i ? { ...x, year: e.target.value } : x)))}
              className="br-year-input" style={{ ...inputStyle, width: '100%', minWidth: 0 }} />
            <input type="text" placeholder="事件描述，如：开店" value={c.label} maxLength={40}
              onChange={(e) => setCustoms((arr) => arr.map((x, k) => (k === i ? { ...x, label: e.target.value } : x)))}
              className="br-custom-label" style={{ ...inputStyle, width: '100%', minWidth: 0 }} />
            <select value={c.tone} onChange={(e) => setCustoms((arr) => arr.map((x, k) => (k === i ? { ...x, tone: e.target.value as 'good' | 'bad' } : x)))}
              className="br-custom-tone" style={{ ...inputStyle, width: '100%', minWidth: 0 }}>
              <option value="good">利好</option>
              <option value="bad">受阻</option>
            </select>
            <button type="button" onClick={() => setCustoms((arr) => arr.filter((_, k) => k !== i))}
              className="br-del" style={{ border: '1px solid var(--bdr)', background: 'transparent', color: 'var(--tx-3)', borderRadius: 10, padding: '9px 10px', cursor: 'pointer', flexShrink: 0 }}>×</button>
          </div>
        ))}
        <button type="button" onClick={() => setCustoms((arr) => [...arr, { year: '', label: '', tone: 'good' }])}
          style={{ border: '1px dashed var(--bdr)', background: 'transparent', color: 'var(--tx-2)', borderRadius: 10, padding: '8px 14px', cursor: 'pointer', width: '100%', fontSize: 13 }}>
          ＋ 添加自定义事件
        </button>

        {error && <p style={{ color: 'rgb(200,80,70)', fontSize: 13, marginTop: 12 }}>✕ {error}</p>}

        <button type="button" onClick={submit} disabled={loading}
          style={{
            marginTop: 18, width: '100%', padding: 13, borderRadius: 12, fontSize: 15, fontWeight: 600,
            letterSpacing: '0.12em', border: 'none',
            cursor: loading ? 'not-allowed' : 'pointer',
            background: loading ? 'var(--bg-2)' : 'var(--ac)',
            color: loading ? 'var(--tx-3)' : '#fff',
          }}>
          {loading ? '反查中…' : '开始反查时辰'}
        </button>
      </div>

      {/* ── 结果 ── */}
      {top && (
        <div style={{ marginBottom: 22 }}>
          <div style={{ background: 'var(--ac-bg)', border: '1px solid var(--ac-bdr)', borderRadius: 16, padding: 20, textAlign: 'center' }}>
            <div style={{ fontSize: 12, color: 'var(--tx-3)', letterSpacing: '0.3em', marginBottom: 8 }}>当前最贴合候选</div>
            <div style={{ fontSize: 34, fontWeight: 700, color: 'var(--ac)', letterSpacing: '0.1em' }}>
              {top.hourName} <span style={{ fontSize: 14, fontWeight: 400, color: 'var(--tx-2)' }}>{top.clock}</span>
            </div>
            <div style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 8 }}>
              {top.matched}/{top.totalEvents} 件大事与命盘吻合
              {top.contrary > 0 && <> · {top.contrary} 件反证</>}
              {scoreGap > 0 ? <> · 领先第二名 {scoreGap} 分</> : <> · 与第二名同分，建议再补 1–2 件大事</>}
              {top.clueScore > 0 && <> · 体征同分参考 +{top.clueScore}</>}
              {top.dayunStartAge != null && <> · {top.dayunStartAge} 岁起运</>}
              · 日主{top.dayMaster}（{top.strengthLevel}）
            </div>
            <div style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 10 }}>
              四柱：{top.pillars.map((p) => p.ganzhi).join(' ')}
            </div>
            <div style={{ marginTop: 14 }}>
              <Link href="/bazi" style={{ display: 'inline-block', padding: '8px 22px', borderRadius: 999, border: '1px solid var(--ac-bdr)', color: 'var(--ac)', fontSize: 13, textDecoration: 'none', letterSpacing: '0.1em' }}>
                用该时辰排完整八字 →
              </Link>
            </div>
          </div>
        </div>
      )}

      {top && topBaziInput && (
        <div style={{ marginBottom: 22 }}>
          <ReadingChat
            api="/api/bazi/interpret"
            input={topBaziInput}
            localKind="bazi"
            storageKey="zwBaziReverseModel"
            placeholder="想问这个候选时辰的命盘？例如：这个盘的性格与做事风格怎么看？"
            quick={['做一个完整的候选盘解读', '这个时辰的性格与相处风格是什么？', '这个盘的事业节奏与用神怎么理解？']}
          />
          <p style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 8, lineHeight: 1.7 }}>
            以下解读以吻合度最高的候选时辰排盘，用于对照候选盘；不是“定时辰”的结论，最终仍需结合更多真实事件核验。
          </p>
        </div>
      )}

      {result && (
        <div>
          <h2 style={{ fontSize: 17, fontWeight: 700, marginBottom: 14, letterSpacing: '0.06em' }}>十二时辰吻合度排行</h2>
          {result.candidates.map((c, rank) => (
            <div key={c.hourBranch} style={{
              background: rank === 0 ? 'var(--bg-1)' : 'var(--bg-1)',
              border: `1px solid ${rank === 0 ? 'var(--ac-bdr)' : 'var(--bdr)'}`,
              borderRadius: 14, padding: 16, marginBottom: 10,
            }}>
              <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'baseline', marginBottom: 8 }}>
                <div style={{ fontSize: 16, fontWeight: 600, color: rank === 0 ? 'var(--ac)' : 'var(--tx-0)' }}>
                  {rank + 1}. {c.hourName} <span style={{ fontSize: 12, fontWeight: 400, color: 'var(--tx-3)' }}>{c.clock}</span>
                </div>
                <div style={{ fontSize: 13, color: c.score > 0 ? 'var(--ac)' : 'var(--tx-3)' }}>
                  吻合 {c.matched}/{c.totalEvents} · 大事得分 {c.score}
                  {c.contrary > 0 && <> · 反证 {c.contrary}</>}
                  {c.clueScore > 0 && <> · 体征同分参考 +{c.clueScore}</>}
                </div>
              </div>
              <div style={{ fontSize: 12.5, color: 'var(--tx-3)', marginBottom: 8 }}>
                四柱 {c.pillars.map((p) => p.ganzhi).join(' ')} · 日主{c.dayMaster}（{c.strengthLevel}）
                {c.dayunStartAge != null && <> · {c.dayunStartAge} 岁起运</>}
              </div>
              {c.hits.length > 0 && (
                <ul style={{ margin: 0, paddingLeft: 0, listStyle: 'none' }}>
                  {c.hits.map((h, k) => (
                    <li key={k} style={{ fontSize: 12.5, color: 'var(--tx-2)', lineHeight: 1.7, paddingLeft: 12, borderLeft: '2px solid var(--ac-bdr)', marginBottom: 6 }}>
                      {h.detail}
                    </li>
                  ))}
                </ul>
              )}
              {c.hits.length === 0 && <div style={{ fontSize: 12.5, color: 'var(--tx-3)' }}>无事件吻合</div>}
            </div>
          ))}
          <p style={{ fontSize: 12, color: 'var(--tx-3)', marginTop: 16, lineHeight: 1.8 }}>
            方法说明：对十二时辰各排一盘，逐件核对大事年份的十神、宫位与刑冲合害，并以「大运十年背景 + 流年应期」为主排序；子女星按盲派口诀「男命有财星以官杀、无财星以食伤；女命以食伤、无食伤以财星；星宫俱不显则以时柱」处理。脸型/睡姿/发旋/小指只作同分参考，不参与主分。事件建议 3–5 件；只有 1 件时多个时辰可能同分，结果只作候选排序。口径参考段建业《盲派八字命理口诀》子女篇、子平十神与岁运应期公开资料，属于传统口诀的程序化演示，仅供娱乐，不构成任何现实决策依据。
          </p>
        </div>
      )}
    </main>
    </>
  );
}
