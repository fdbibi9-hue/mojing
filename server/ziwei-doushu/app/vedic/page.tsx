'use client';
/**
 * /vedic — 吠陀占星（Jyotish）排盘 + AI 解读
 * 选盘界面与紫微斗数完全共用（BirthForm + HistoryList + ziwei_history 存储，数据共通）。
 * 星历计算在客户端完成（circular-natal-horoscope-js + 岁差换算），离线也能起盘；
 * 服务端 /api/vedic 仅作为精确盘兜底。
 *
 * 经纬度口径：紫微 BirthForm 城市表只带经度，吠陀上升盘需要纬度——
 * 命中 CITY_GEO 精确表的城市用精确 lat/lon/tz；未命中按省会纬度近似（±3°）。
 */
import { useCallback, useEffect, useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';
import BirthForm, { type BirthFormState } from '@/components/BirthForm';
import HistoryList from '@/components/HistoryList';
import LastCastButton from '@/components/LastCastButton';
import ReadingChat from '@/components/ReadingChat';
import VedicChartView from '@/components/VedicChartView';
import type { VedicChart, VedicInput } from '@/lib/vedic';
import { calcVedicLocal } from '@/lib/vedic-local';
import { resolveChoice, type SmartPick } from '@/lib/smart';
import { useHistory, historyKey, type HistoryEntry } from '@/lib/ziwei/history';
import AgreementModal from '@/components/AgreementModal';
import SiteHeader from '@/components/SiteHeader';
import { readLastCast, saveLastCast } from '@/lib/cast-store';
import { chargePoints } from '@/lib/client/points';

/** 精确经纬度表（原吠陀页城市表；BirthForm 城市名命中时用精确值） */
const CITY_GEO: Record<string, { lat: number; lon: number; tz: string }> = {
  北京: { lat: 39.9042, lon: 116.4074, tz: 'Asia/Shanghai' },
  上海: { lat: 31.2304, lon: 121.4737, tz: 'Asia/Shanghai' },
  广州: { lat: 23.1291, lon: 113.2644, tz: 'Asia/Shanghai' },
  深圳: { lat: 22.5431, lon: 114.0579, tz: 'Asia/Shanghai' },
  杭州: { lat: 30.2741, lon: 120.1551, tz: 'Asia/Shanghai' },
  南京: { lat: 32.0603, lon: 118.7969, tz: 'Asia/Shanghai' },
  成都: { lat: 30.5728, lon: 104.0668, tz: 'Asia/Shanghai' },
  重庆: { lat: 29.563, lon: 106.5516, tz: 'Asia/Shanghai' },
  武汉: { lat: 30.5928, lon: 114.3055, tz: 'Asia/Shanghai' },
  西安: { lat: 34.3416, lon: 108.9398, tz: 'Asia/Shanghai' },
  天津: { lat: 39.3434, lon: 117.3616, tz: 'Asia/Shanghai' },
  青岛: { lat: 36.0671, lon: 120.3826, tz: 'Asia/Shanghai' },
  厦门: { lat: 24.4798, lon: 118.0894, tz: 'Asia/Shanghai' },
  昆明: { lat: 25.0389, lon: 102.7183, tz: 'Asia/Shanghai' },
  哈尔滨: { lat: 45.8038, lon: 126.535, tz: 'Asia/Shanghai' },
  乌鲁木齐: { lat: 43.8256, lon: 87.6168, tz: 'Asia/Shanghai' },
  拉萨: { lat: 29.652, lon: 91.1721, tz: 'Asia/Shanghai' },
  香港: { lat: 22.3193, lon: 114.1694, tz: 'Asia/Hong_Kong' },
  台北: { lat: 25.033, lon: 121.5654, tz: 'Asia/Taipei' },
  新加坡: { lat: 1.3521, lon: 103.8198, tz: 'Asia/Singapore' },
  吉隆坡: { lat: 3.139, lon: 101.6869, tz: 'Asia/Kuala_Lumpur' },
  东京: { lat: 35.6762, lon: 139.6503, tz: 'Asia/Tokyo' },
  纽约: { lat: 40.7128, lon: -74.006, tz: 'America/New_York' },
  伦敦: { lat: 51.5074, lon: -0.1278, tz: 'Europe/London' },
  洛杉矶: { lat: 34.0522, lon: -118.2437, tz: 'America/Los_Angeles' },
  悉尼: { lat: -33.8688, lon: 151.2093, tz: 'Australia/Sydney' },
};

/** 省级行政区纬度近似（省会纬度）：BirthForm 未命中精确表的城市（含区县级）按此兜底 */
const PROV_LAT: Array<[string, number]> = [
  ['北京', 39.90], ['天津', 39.13], ['上海', 31.23], ['重庆', 29.56],
  ['河北', 38.04], ['山西', 37.87], ['内蒙古', 40.84], ['辽宁', 41.80],
  ['吉林', 43.88], ['黑龙江', 45.80], ['江苏', 32.06], ['浙江', 30.27],
  ['安徽', 31.82], ['福建', 26.08], ['江西', 28.68], ['山东', 36.65],
  ['河南', 34.75], ['湖北', 30.59], ['湖南', 28.23], ['广东', 23.13],
  ['广西', 22.82], ['海南', 20.04], ['四川', 30.57], ['贵州', 26.65],
  ['云南', 25.04], ['西藏', 29.65], ['陕西', 34.34], ['甘肃', 36.06],
  ['青海', 36.62], ['宁夏', 38.49], ['新疆', 43.83],
  ['香港', 22.32], ['澳门', 22.20], ['台湾', 25.03],
];

/** BirthFormState → VedicInput；无出生地经纬度时返回 null（吠陀必须选出生地）。
 *  时辰不详按子时（00:00）起盘，与紫微/八字同口径。 */
function formToVedicInput(form: BirthFormState, picks: SmartPick[]): VedicInput | null {
  const unknown = form.unknownTime;
  if (unknown) picks.push({ key: '时辰不详', label: '按子时（00:00）起盘' });
  const ayRes = resolveChoice('岁差口径', 'smart', [
    { value: 'true_citra', label: 'True Chitra' }, { value: 'lahiri', label: 'Lahiri' },
    { value: 'raman', label: 'Raman' }, { value: 'krishnamurti', label: 'KP' },
  ]);
  if (ayRes.pick && !unknown) picks.push(ayRes.pick);

  // 城市精确匹配 → 「地级市·区县」前缀匹配（紫微区县存成「杭州·西湖」格式）→ 省级近似
  const geoKey = CITY_GEO[form.city]
    ? form.city
    : Object.keys(CITY_GEO).find(k => form.city.startsWith(`${k}·`));
  const geo = geoKey ? CITY_GEO[geoKey] : undefined;
  const provLat = PROV_LAT.find(([k]) => form.province.includes(k))?.[1];
  const lat = geo ? geo.lat : provLat;
  const lon = form.province ? form.longitude : (geo ? geo.lon : undefined);
  const tz = geo?.tz || 'Asia/Shanghai';
  if (lat === undefined || lon === undefined) return null;

  return {
    name: form.name.trim() || undefined,
    gender: form.gender,
    year: parseInt(form.year) || 0,
    month: parseInt(form.month) || 0,
    day: parseInt(form.day) || 0,
    hour: unknown ? 0 : parseInt(form.clockHour) || 0,
    minute: unknown ? 0 : parseInt(form.clockMinute) || 0,
    tz, lat, lon,
    ayanamsa: ayRes.value as 'true_citra' | 'lahiri' | 'raman' | 'krishnamurti',
  };
}

export default function VedicPage() {
  const router = useRouter();
  // 与紫微 /chart 同一份「最近排盘」存储（ziwei_history）——三套主盘数据共通
  const { history, ready, saveForm, open, remove, clear } = useHistory();
  const latestForm = useRef<BirthFormState | null>(null);
  const submitLock = useRef(false);
  const [prefill, setPrefill] = useState<{ form: BirthFormState; key: number } | null>(null);
  const [loading, setLoading] = useState(false);
  const [err, setErr] = useState('');
  const [smartPicks, setSmartPicks] = useState<SmartPick[]>([]);
  const [chart, setChart] = useState<VedicChart | null>(null);
  const [used, setUsed] = useState<VedicInput | null>(null);
  const [lastCast, setLastCast] = useState<{ label: string; ts: number } | null>(null);
  useEffect(() => {
    const c = readLastCast('zwVedicLastCast');
    if (c && c.label) setLastCast({ label: c.label, ts: c.ts });
  }, []);

  const cast = useCallback(async (form: BirthFormState) => {
    setErr('');
    const picks: SmartPick[] = [];
    const input = formToVedicInput(form, picks);
    if (!input) {
      setErr('吠陀星盘需要出生地经纬度，请先在表单选择出生地（紫微 / 八字可不选）。');
      return;
    }
    setSmartPicks(picks);
    setLoading(true);
    setChart(null);
    setUsed(null);
    try {
      const chart = calcVedicLocal(input);
      setChart(chart);
      setUsed(input);
      const hh = String(input.hour).padStart(2, '0');
      const mi = String(input.minute).padStart(2, '0');
      const castLabel = `${input.year}-${input.month}-${input.day} ${hh}:${mi}${form.city ? ` · ${form.city}` : ''}`;
      // 存不进 localStorage（配额满等）时不跳转，原地兜底展示（cast-store 约定）
      const saved = saveLastCast('zwVedicLastCast', { input, picks, label: castLabel, ts: Date.now() });
      if (saved) router.push('/vedic/chart');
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
      <SiteHeader label="墨荆 · 吠陀" />

      <div className="zg-container zg-container--reading">
        <div className="text-center mb-7">
          <h1 style={{ fontSize: 'clamp(26px, 5vw, 38px)', color: 'var(--tx-0)', letterSpacing: '0.18em', fontWeight: 700 }}>
            吠陀星盘
          </h1>
          <p style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 8, letterSpacing: '0.06em', lineHeight: 1.8 }}>
            Swiss Ephemeris 真星历 · 27 宿与 Vimshottari 大运由代码计算，AI 只做解读
          </p>
        </div>

        {lastCast && (
          <LastCastButton
            label={lastCast.label}
            ts={lastCast.ts}
            onClick={() => router.push('/vedic/chart')}
          />
        )}

        <BirthForm
          key={prefill?.key ?? 'fresh'}
          initialData={prefill?.form}
          loading={loading}
          onFormSave={form => { latestForm.current = form; }}
          onSubmit={handleSubmit} draftKey="zwDraftVedic"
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
          吠陀用恒星黄道，星座与西洋占星相差约 24°（岁差），是体系差异不是算错。
        </div>

        {err && <div style={{ fontSize: 12.5, color: 'var(--ji)', marginTop: 8, textAlign: 'center' }}>{err}</div>}

        {/* localStorage 写入失败等异常时的原地兜底展示（正常流程跳转 /vedic/chart） */}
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
            <VedicChartView chart={chart} />
            {used && (
              <ReadingChat
                api="/api/vedic/interpret"
                input={used as unknown as Record<string, unknown>}
                localKind="vedic"
                localChart={chart as unknown as Record<string, unknown>}
                storageKey="zwVedicModel"
                placeholder="想问什么？例如：我的上升和月亮宿说明什么？"
                quick={['做一个完整的吠陀解读', '我的事业方向在哪里？', '当前大运的主题是什么？', '感情与关系模式怎么样？']}
              />
            )}
          </div>
        )}
      </div>
    </div>
  );
}