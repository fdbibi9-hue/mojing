'use client';

import { useState } from 'react';
import type { CSSProperties, FormEvent } from 'react';
import Link from 'next/link';
import { saveV4Cache, type V4CachePayload } from '@/lib/client/v4-cache';
import { lookupV4Local, type V4Progress } from '@/lib/client/v4-local';

const HOURS = [
  { v: 0, label: '子时（23:00–01:00）' },
  { v: 1, label: '丑时（01:00–03:00）' },
  { v: 2, label: '寅时（03:00–05:00）' },
  { v: 3, label: '卯时（05:00–07:00）' },
  { v: 4, label: '辰时（07:00–09:00）' },
  { v: 5, label: '巳时（09:00–11:00）' },
  { v: 6, label: '午时（11:00–13:00）' },
  { v: 7, label: '未时（13:00–15:00）' },
  { v: 8, label: '申时（15:00–17:00）' },
  { v: 9, label: '酉时（17:00–19:00）' },
  { v: 10, label: '戌时（19:00–21:00）' },
  { v: 11, label: '亥时（21:00–23:00）' },
];

type V4Resp = {
  found: boolean;
  k?: string;
  y?: number;
  m?: number;
  d?: number;
  h?: number;
  g?: string;
  ms?: string | null;
  t?: Record<string, number> | null;
  c?: Record<string, string>;
  topics?: [string, string][];
  source?: { attribution?: string; license?: string; repo?: string; generatedAt?: string };
  error?: string;
};

const gold = 'rgba(184,146,42,';
const card: CSSProperties = {
  background: 'var(--bg-card)',
  border: `1px solid ${gold}0.2)`,
  borderRadius: '14px',
  boxShadow: `0 2px 8px ${gold}0.06)`,
};

export default function V4Viewer() {
  const [year, setYear] = useState('1990');
  const [month, setMonth] = useState('1');
  const [day, setDay] = useState('1');
  const [hour, setHour] = useState('0');
  const [gender, setGender] = useState<'male' | 'female'>('male');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState('');
  const [data, setData] = useState<V4Resp | null>(null);
  const [progress, setProgress] = useState('');

  async function submit(e: FormEvent) {
    e.preventDefault();
    setLoading(true);
    setError('');
    setData(null);
    setProgress('正在向服务器取数…');

    const progressText = (_p: V4Progress): string => '正在向服务器取数…';

    try {
      const result = await lookupV4Local(
        Number(year),
        Number(month),
        Number(day),
        Number(hour),
        gender,
        (p) => setProgress(progressText(p)),
      );
      const json = result.data as V4Resp;
      if (!json.found || !json.k || !json.c) {
        setError(json.error || '该日期不在数据参考中');
      } else {
        setData(json);
        void saveV4Cache(json as unknown as V4CachePayload);
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : String(err));
    } finally {
      setLoading(false);
      setProgress('');
    }
  }

  const inputStyle: CSSProperties = {
    background: 'var(--bg-page)',
    border: `1px solid ${gold}0.3)`,
    borderRadius: '8px',
    padding: '9px 12px',
    color: 'var(--tx-0)',
    fontSize: '15px',
    outline: 'none',
  };
  const labelStyle: CSSProperties = {
    fontSize: '13px',
    color: 'var(--tx-3)',
    letterSpacing: '0.15em',
    marginBottom: '6px',
    display: 'block',
  };

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
      {/* 顶栏 */}
      <div
        className="px-6 py-4 flex items-center justify-between"
        style={{ borderBottom: `1px solid ${gold}0.15)`, background: 'var(--bg-page)' }}
      >
        <Link href="/" style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.3em', textDecoration: 'none' }}>
          ← 返回首页
        </Link>
        <div style={{ fontSize: '14px', color: 'var(--tx-3)', letterSpacing: '0.3em' }}>
          数据参考 · DATASET
        </div>
        <Link href="/chart" style={{ fontSize: '14px', color: 'var(--ac)', letterSpacing: '0.2em', textDecoration: 'none' }}>
          起盘 →
        </Link>
      </div>

      {/* Hero */}
      <div className="text-center px-6 py-14">
        <div className="flex items-center justify-center gap-3 mb-4">
          <div style={{ height: '1px', width: '48px', background: `linear-gradient(to right, transparent, ${gold}0.4))` }} />
          <span style={{ fontSize: '13px', color: 'var(--ac)', letterSpacing: '0.4em' }}>OPEN DATASET · 数据参考</span>
          <div style={{ height: '1px', width: '48px', background: `linear-gradient(to left, transparent, ${gold}0.4))` }} />
        </div>
        <h1 style={{ fontSize: 'clamp(28px, 4vw, 42px)', fontWeight: 700, color: 'var(--tx-0)', letterSpacing: '0.12em', marginBottom: '12px' }}>
          倪师体系 · 数据参考
        </h1>
        <p style={{ fontSize: '15px', color: 'var(--tx-2)', letterSpacing: '0.08em', maxWidth: '680px', margin: '0 auto', lineHeight: 1.8 }}>
          674,976 张命盘 × 13 维 = 8,774,688 段解读，覆盖 1950–2026 年每一个真实日期与 12 时辰。<br />
          按出生日期、时辰、性别检索，直接查看数据参考原文；也可带入排盘页，与本仓库命盘逐项互相印证。
        </p>
      </div>

      {/* 查询表单 */}
      <div className="max-w-3xl mx-auto px-6">
        <form onSubmit={submit} style={{ ...card, padding: '22px' }}>
          <div className="grid grid-cols-2 md:grid-cols-5 gap-4">
            <div>
              <label style={labelStyle}>年</label>
              <input type="number" min={1950} max={2026} value={year} onChange={(e) => setYear(e.target.value)} style={{ ...inputStyle, width: '100%' }} />
            </div>
            <div>
              <label style={labelStyle}>月</label>
              <input type="number" min={1} max={12} value={month} onChange={(e) => setMonth(e.target.value)} style={{ ...inputStyle, width: '100%' }} />
            </div>
            <div>
              <label style={labelStyle}>日</label>
              <input type="number" min={1} max={31} value={day} onChange={(e) => setDay(e.target.value)} style={{ ...inputStyle, width: '100%' }} />
            </div>
            <div className="col-span-2 md:col-span-1">
              <label style={labelStyle}>时辰</label>
              <select value={hour} onChange={(e) => setHour(e.target.value)} style={{ ...inputStyle, width: '100%' }}>
                {HOURS.map((h) => (
                  <option key={h.v} value={h.v}>{h.label}</option>
                ))}
              </select>
            </div>
            <div>
              <label style={labelStyle}>性别</label>
              <div className="flex gap-2">
                {(['male', 'female'] as const).map((g) => (
                  <button
                    key={g}
                    type="button"
                    onClick={() => setGender(g)}
                    style={{
                      flex: 1,
                      padding: '9px 0',
                      borderRadius: '8px',
                      border: `1px solid ${gold}${gender === g ? '0.7' : '0.2'})`,
                      background: gender === g ? `${gold}0.14)` : 'transparent',
                      color: gender === g ? 'var(--ac)' : 'var(--tx-2)',
                      fontSize: '14px',
                      cursor: 'pointer',
                      letterSpacing: '0.1em',
                    }}
                  >
                    {g === 'male' ? '男' : '女'}
                  </button>
                ))}
              </div>
            </div>
          </div>
          <div className="flex items-center justify-between mt-5">
            <span style={{ fontSize: '12px', color: 'var(--tx-3)' }}>
              ※ 时辰按地支序号排盘；晚子时（23:00–23:59）按次日子时
            </span>
            <button
              type="submit"
              disabled={loading}
              style={{
                padding: '10px 26px',
                borderRadius: '999px',
                border: `1px solid ${gold}0.6)`,
                background: loading ? `${gold}0.08)` : `${gold}0.16)`,
                color: 'var(--ac)',
                fontSize: '15px',
                letterSpacing: '0.2em',
                cursor: loading ? 'wait' : 'pointer',
              }}
            >
              {loading ? '解压中…' : '查阅解读'}
            </button>
          </div>
        </form>

        {error && (
          <div style={{ ...card, marginTop: '16px', padding: '16px', borderColor: 'rgba(200,80,80,0.4)', color: '#e08a8a', fontSize: '14px' }}>
            {error}
          </div>
        )}
        {loading && (
          <div style={{ marginTop: '16px', fontSize: '13px', color: 'var(--tx-3)', textAlign: 'center' }}>
            {progress || '数据在服务器按需返回；本地排盘、本地解读可离线使用。'}
          </div>
        )}
      </div>

      {/* 结果 */}
      {data && data.c && (
        <div className="max-w-4xl mx-auto px-6 py-10">
          <div style={{ ...card, padding: '18px 22px', marginBottom: '18px', display: 'flex', flexWrap: 'wrap', gap: '14px', alignItems: 'center' }}>
            <span style={{ fontSize: '13px', color: 'var(--tx-3)', letterSpacing: '0.1em' }}>数据参考键</span>
            <code style={{ fontSize: '14px', color: 'var(--ac)' }}>{data.k}</code>
            <span style={{ color: `${gold}0.4)` }}>·</span>
            <span style={{ fontSize: '13px', color: 'var(--tx-2)' }}>
              命宫主星：<strong style={{ color: 'var(--tx-0)' }}>{data.ms ?? '无主星（空宫）'}</strong>
            </span>
            <span style={{ color: `${gold}0.4)` }}>·</span>
            <span style={{ fontSize: '13px', color: 'var(--tx-2)' }}>
              共 {Object.values((data.t ?? {}) as Record<string, number>).reduce((s, n) => s + n, 0).toLocaleString()} 字 / 13 维
            </span>
            {data.y != null && data.m != null && data.d != null && data.h != null && data.g && (
              <Link
                href={`/chart?y=${data.y}&m=${data.m}&d=${data.d}&h=${data.h}&g=${data.g}`}
                style={{
                  marginLeft: 'auto',
                  padding: '7px 16px',
                  borderRadius: '999px',
                  border: `1px solid ${gold}0.5)`,
                  background: `${gold}0.12)`,
                  color: 'var(--ac)',
                  fontSize: '13px',
                  letterSpacing: '0.12em',
                  textDecoration: 'none',
                  whiteSpace: 'nowrap',
                }}
              >
                用这张盘起盘印证 →
              </Link>
            )}
          </div>

          {(data.topics ?? []).map(([key, label]) => {
            const raw = data.c?.[key] || '';
            const text = raw.replace(/^\s*\*\*【[^】]*】\*\*\s*/, '').trim();
            return (
              <details key={key} open={key === 'overview'} style={{ ...card, marginBottom: '12px', padding: '0' }}>
                <summary
                  style={{
                    cursor: 'pointer',
                    padding: '14px 20px',
                    fontSize: '16px',
                    color: 'var(--tx-0)',
                    letterSpacing: '0.12em',
                    borderBottom: `1px solid ${gold}0.12)`,
                    listStyle: 'none',
                  }}
                >
                  <span style={{ color: 'var(--ac)', marginRight: '10px' }}>{label}</span>
                  <span style={{ fontSize: '12px', color: 'var(--tx-3)' }}>{text.length} 字</span>
                </summary>
                <div style={{ padding: '18px 22px', fontSize: '15px', lineHeight: 1.95, color: 'var(--tx-1)', whiteSpace: 'pre-wrap' }}>
                  {text}
                </div>
              </details>
            );
          })}

          {/* 来源标注（CC BY 4.0 要求） */}
          <div style={{ marginTop: '26px', padding: '20px', background: `${gold}0.05)`, borderRadius: '10px', fontSize: '13px', color: 'var(--tx-2)', lineHeight: 1.9 }}>
            <div style={{ color: 'var(--ac-dim)', fontWeight: 600, letterSpacing: '0.12em', marginBottom: '6px' }}>数据来源 · CC BY 4.0</div>
            {data.source?.attribution || '本项目使用了「紫微斗数数据参考」'} 
            <br />
            生成日期：{data.source?.generatedAt ?? '2026-10-15'} · 许可：{data.source?.license ?? 'CC BY 4.0'} · 数据参考由排盘引擎 + 断语库确定性生成，非 AI。
            <br />
            解读中引用的倪师原话不在数据授权范围内（CC BY-NC-SA 4.0，禁商用）。
          </div>
        </div>
      )}

      <div style={{ height: '60px' }} />
    </div>
  );
}
