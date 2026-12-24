'use client';
/**
 * /bazi — 子平八字排盘 + AI 解读
 * 选盘界面与紫微斗数完全共用（BirthForm + HistoryList + ziwei_history 存储，数据共通）：
 * 在紫微页填过的出生资料，这里的历史列表一键可开；排盘成功跳转 /bazi/chart 盘面页。
 * 计算在服务端（/api/bazi）完成，前端只负责收集出生信息与展示。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import BirthForm, { type BirthFormState } from '@/components/BirthForm';
import HistoryList from '@/components/HistoryList';
import LastCastButton from '@/components/LastCastButton';
import ReadingChat from '@/components/ReadingChat';
import BaziChartView from '@/components/BaziChartView';
import { buildBaziChart, type BaziChart, type BaziInput } from '@/lib/bazi/calc';
import { resolveChoice, type SmartPick } from '@/lib/smart';
import { useHistory, historyKey, type HistoryEntry } from '@/lib/ziwei/history';
import AgreementModal from '@/components/AgreementModal';
import SiteHeader from '@/components/SiteHeader';
import { readLastCast, saveLastCast } from '@/lib/cast-store';
import { chargePoints } from '@/lib/client/points';

/** BirthFormState → BaziInput：公历口径；时辰不详按子时（00:00）起盘（与紫微同口径）；
 *  真太阳时按出生地经度校正；晚子时日柱口径走智能随机。 */
function formToBaziInput(form: BirthFormState, picks: SmartPick[]): BaziInput {
  const unknown = form.unknownTime;
  if (unknown) picks.push({ key: '时辰不详', label: '按子时（00:00）起盘' });
  const lateRes = resolveChoice('晚子时', 'smart', [
    { value: 'same', label: '算当日' }, { value: 'next', label: '算次日' },
  ]);
  if (lateRes.pick && !unknown) picks.push(lateRes.pick);
  return {
    name: form.name.trim() || undefined,
    calendar: 'solar',
    year: parseInt(form.year) || 0,
    month: parseInt(form.month) || 0,
    day: parseInt(form.day) || 0,
    hour: unknown ? 0 : parseInt(form.clockHour) || 0,
    minute: unknown ? 0 : parseInt(form.clockMinute) || 0,
    gender: form.gender,
    city: form.city || form.province || undefined,
    longitude: form.province ? form.longitude : undefined,
    trueSolar: true,
    lateZi: lateRes.value as 'same' | 'next',
  };
}

export default function BaziPage() {
  const router = useRouter();
  // 与紫微 /chart 同一份「最近排盘」存储（ziwei_history）——三套主盘数据共通
  const { history, ready, saveForm, open, remove, clear } = useHistory();
  const latestForm = useRef<BirthFormState | null>(null);
  const submitLock = useRef(false);
  // 回填表单：BirthForm 只在挂载时读 initialData，换人时要靠 key 重新挂载
  const [prefill, setPrefill] = useState<{ form: BirthFormState; key: number } | null>(null);
  const [loading, setLoading] = useState(false);
  const [err, setErr] = useState('');
  const [smartPicks, setSmartPicks] = useState<SmartPick[]>([]);
  const [chart, setChart] = useState<BaziChart | null>(null);
  const [used, setUsed] = useState<BaziInput | null>(null);
  const [lastCast, setLastCast] = useState<{ label: string; ts: number } | null>(null);
  useEffect(() => {
    const c = readLastCast('zwBaziLastCast');
    if (c && c.label) setLastCast({ label: c.label, ts: c.ts });
  }, []);

  const cast = useCallback(async (form: BirthFormState) => {
    setErr('');
    const picks: SmartPick[] = [];
    const input = formToBaziInput(form, picks);
    setSmartPicks(picks);
    setLoading(true);
    setChart(null);
    setUsed(null);
    try {
      const data = { chart: buildBaziChart(input) };
      setChart(data.chart);
      setUsed(input);
      const hh = String(input.hour).padStart(2, '0');
      const mi = String(input.minute).padStart(2, '0');
      const castLabel = `${input.year}-${input.month}-${input.day} ${hh}:${mi}${input.city ? ` · ${input.city}` : ''}`;
      // 存不进 localStorage（配额满等）时不跳转，原地兜底展示（cast-store 约定）
      const saved = saveLastCast('zwBaziLastCast', { input, picks, label: castLabel, ts: Date.now() });
      if (saved) router.push('/bazi/chart');
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  }, [router]);

  // 表单提交：提交即记入 ziwei_history（与紫微 /chart 同一行为），排盘成功跳盘面页
  const handleSubmit = useCallback(() => {
    if (!ready || submitLock.current) return;
    const form = latestForm.current;
    if (!form) return;
    submitLock.current = true;
    void (async () => {
      try {
      // 同一份出生资料已经在历史里：打开旧盘不重复扣排盘积分。
      const already = history.some((entry) => historyKey(entry.form) === historyKey(form));
      if (!already) {
        const charged = await chargePoints('chart', 'standard');
        if (!charged.ok) return;
      }
      saveForm(form);
      await cast(form);
      } finally {
        submitLock.current = false;
      }
    })();
  }, [cast, history, ready, saveForm]);

  // 历史条目：同一份资料一键复现（bump MRU 后直接排盘跳盘面页）
  const handleOpen = useCallback((entry: HistoryEntry) => {
    open(entry.id);
    void cast(entry.form);
  }, [cast, open]);

  // 「编辑」：把资料回填到表单
  const handleEdit = useCallback((entry: HistoryEntry) => {
    latestForm.current = entry.form;
    setPrefill({ form: entry.form, key: Date.now() });
    setChart(null);
    setUsed(null);
  }, []);

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
    <AgreementModal />
      <SiteHeader label="墨荆 · 八字" />

      <div className="zg-container zg-container--reading">
        <div className="text-center mb-7">
          <h1 style={{ fontSize: 'clamp(26px, 5vw, 38px)', color: 'var(--tx-0)', letterSpacing: '0.18em', fontWeight: 700 }}>
            八字排盘
          </h1>
          <p style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 8, letterSpacing: '0.06em', lineHeight: 1.8 }}>
            四柱、十神、藏干、真太阳时、大运流年由代码计算，AI 只做解读
          </p>
        </div>

        {lastCast && (
          <LastCastButton
            label={lastCast.label}
            ts={lastCast.ts}
            onClick={() => router.push('/bazi/chart')}
          />
        )}

        <BirthForm
          key={prefill?.key ?? 'fresh'}
          initialData={prefill?.form}
          loading={loading}
          onFormSave={form => { latestForm.current = form; }}
          onSubmit={handleSubmit} draftKey="zwDraftBazi"
        />

        <div className="mt-4">
          <HistoryList
            items={ready ? history : []}
            onOpen={handleOpen}
            onEdit={handleEdit}
            onRemove={remove}
            onClear={clear}
          />
        </div>

        <div style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 10, lineHeight: 1.7, textAlign: 'center' }}>
          与紫微斗数共用同一份排盘资料：任一模块排过盘，这里的历史列表直接可开。
        </div>

        {err && <div style={{ fontSize: 12.5, color: 'var(--ji)', marginTop: 8, textAlign: 'center' }}>{err}</div>}

        {/* localStorage 写入失败等异常时的原地兜底展示（正常流程跳转 /bazi/chart） */}
        {chart && (
          <div className="mt-6 flex flex-col gap-4">
            {smartPicks.length > 0 && (
              <div className="flex flex-wrap gap-1.5">
                {smartPicks.map((s) => (
                  <span key={s.key} style={{ fontSize: 11, padding: '3px 9px', borderRadius: 999, border: '1px solid var(--ac-bdr)', background: 'var(--ac-bg)', color: 'var(--ac)' }}>
                    智能 · {s.key}：{s.label}
                  </span>
                ))}
              </div>
            )}
            <BaziChartView chart={chart} />
            {used && (
              <ReadingChat
                api="/api/bazi/interpret"
                input={used as unknown as Record<string, unknown>}
                localKind="bazi"
                storageKey="zwBaziModel"
                placeholder="想问什么？例如：我这步大运适合换工作吗？"
                quick={['做一个完整的八字解读', '我的用神和喜忌是什么？', '未来三年事业要注意什么？', '感情与婚姻怎么样？']}
              />
            )}
          </div>
        )}
      </div>
    </div>
  );
}