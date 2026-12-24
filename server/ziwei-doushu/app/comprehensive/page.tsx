'use client';

/**
 * /comprehensive — 综合：主盘之后的时间、关系与阶段，都在这里。
 * 排盘页只保留盘面本身；人生 K 线、合盘与问事入口统一收进此页，避免入口重复散落。
 */
import Link from 'next/link';
import { useMemo, useState } from 'react';
import SiteHeader from '@/components/SiteHeader';
import LifeKLine from '@/components/LifeKLine';
import { useHistory, type HistoryEntry } from '@/lib/ziwei/history';
import { formToBirthInfo } from '@/lib/ziwei/share';
import { generateChart } from '@/lib/ziwei/algorithm';
import { buildBaziChart, type BaziChart, type BaziInput } from '@/lib/bazi/calc';
import { calcVedicLocal } from '@/lib/vedic-local';
import { resolveChoice, type SmartPick } from '@/lib/smart';
import type { BirthFormState } from '@/components/BirthForm';
import type { VedicChart, VedicInput } from '@/lib/vedic';
import type { ZiweiChart } from '@/lib/ziwei/types';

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

function formToVedicInput(form: BirthFormState, picks: SmartPick[]): VedicInput | null {
  const unknown = form.unknownTime;
  if (unknown) picks.push({ key: '时辰不详', label: '按子时（00:00）起盘' });
  const ayRes = resolveChoice('岁差口径', 'smart', [
    { value: 'true_citra', label: 'True Chitra' }, { value: 'lahiri', label: 'Lahiri' },
    { value: 'raman', label: 'Raman' }, { value: 'krishnamurti', label: 'KP' },
  ]);
  if (ayRes.pick && !unknown) picks.push(ayRes.pick);
  const geoKey = CITY_GEO[form.city]
    ? form.city
    : Object.keys(CITY_GEO).find((k) => form.city.startsWith(`${k}·`));
  const geo = geoKey ? CITY_GEO[geoKey] : undefined;
  const provLat = PROV_LAT.find(([k]) => form.province.includes(k))?.[1];
  const lat = geo ? geo.lat : provLat;
  const lon = form.province ? form.longitude : (geo ? geo.lon : undefined);
  if (lat === undefined || lon === undefined) return null;
  return {
    name: form.name.trim() || undefined,
    gender: form.gender,
    year: parseInt(form.year) || 0,
    month: parseInt(form.month) || 0,
    day: parseInt(form.day) || 0,
    hour: unknown ? 0 : parseInt(form.clockHour) || 0,
    minute: unknown ? 0 : parseInt(form.clockMinute) || 0,
    tz: geo?.tz || 'Asia/Shanghai',
    lat,
    lon,
    ayanamsa: ayRes.value as VedicInput['ayanamsa'],
  };
}

type KSystem = 'ziwei' | 'bazi' | 'vedic';
type KChart = { system: 'ziwei'; chart: ReturnType<typeof generateChart> }
  | { system: 'bazi'; chart: BaziChart }
  | { system: 'vedic'; chart: VedicChart };

function makeChart(entry: HistoryEntry, system: KSystem): KChart | null {
  const picks: SmartPick[] = [];
  try {
    if (system === 'ziwei') return { system, chart: generateChart(formToBirthInfo(entry.form)) };
    if (system === 'bazi') return { system, chart: buildBaziChart(formToBaziInput(entry.form, picks)) };
    const input = formToVedicInput(entry.form, picks);
    return input ? { system, chart: calcVedicLocal(input) } : null;
  } catch {
    return null;
  }
}

const ENTRIES = [
  { title: '天赋脑图', en: 'TALENT MAP', desc: '从命宫、三方四正与十神结构里，抽取可持续使用的能力线索。', status: '筹备中' },
  { title: '命理体检', en: 'LIFE CHECKUP', desc: '把健康、关系、事业与财务四个维度放在同一张年度体检表上。', status: '筹备中' },
  { title: '命定三人', en: 'THREE ENCOUNTERS', desc: '从合盘与流年触发点，观察三段重要关系的进入与退出。', status: '筹备中' },
  { title: '前世剧场', en: 'PAST-LIFE THEATRE', desc: '以传统叙事为素材的沉浸式故事，不冒充事实记录。', status: '筹备中' },
  { title: '旺运地图', en: 'FORTUNE ATLAS', desc: '把方位、节气与阶段节律，整理成一张可执行的行动地图。', status: '筹备中' },
];

export default function ComprehensivePage() {
  const { history, ready } = useHistory();
  const [activeId, setActiveId] = useState<string>('');
  const [system, setSystem] = useState<KSystem>('ziwei');

  const selected = history.find((e) => e.id === activeId) || history[0] || null;
  const chart = useMemo(() => (selected ? makeChart(selected, system) : null), [selected, system]);

  return (
    <div className="atl-page moon-composite">
      <SiteHeader label="综合" />
      <main className="moon-shell" style={{ paddingBottom: 28 }}>
        <section className="moon-composite-hero">
          <div className="atl-kicker" style={{ color: 'rgba(200,169,106,.82)' }}>04 / SYNTHESIS · 综合档案</div>
          <h1>把盘面之后，<em>摊开来看</em></h1>
          <p>
            排盘页只负责把盘算准。时间怎么走、关系怎么合、阶段在哪里转弯，统一放在这里。
            人生 K 线、紫微合盘与问事盘不再散落在排盘界面，入口只此一处。
          </p>
        </section>

        <section className="moon-section" style={{ paddingTop: 0, borderTop: 0 }} aria-labelledby="moon-kline-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">01 / LIFE K-LINE</div>
              <h2 id="moon-kline-title">人生 K 线，<em>百年流年</em></h2>
            </div>
            <p>用年度 OHLC 把大限、流年与喜用神压成一条可读的走势。它是算法演示，不是预言。</p>
          </div>

          <div className="moon-kline-card">
            <div className="moon-kline-card__head">
              <div>
                <h2 style={{ fontSize: 22 }}>选择一份已排资料</h2>
                <p>{ready && history.length ? '三套主盘共用同一份出生资料，切换体系即可重算。' : '还没有排盘记录。先起一张盘，再回来看走势。'}</p>
              </div>
              <div className="moon-kline-picker">
                {(['ziwei', 'bazi', 'vedic'] as KSystem[]).map((s) => (
                  <button key={s} type="button" className={`moon-kline-pick${system === s ? ' is-on' : ''}`} onClick={() => setSystem(s)}>
                    {s === 'ziwei' ? '紫微' : s === 'bazi' ? '八字' : '吠陀'}
                  </button>
                ))}
              </div>
            </div>

            {history.length > 0 && (
              <div className="moon-kline-picker" style={{ marginBottom: 10 }}>
                {history.slice(0, 5).map((e) => (
                  <button
                    key={e.id}
                    type="button"
                    className={`moon-kline-pick${selected?.id === e.id ? ' is-on' : ''}`}
                    onClick={() => setActiveId(e.id)}
                    title={e.label}
                  >
                    {e.label.length > 18 ? `${e.label.slice(0, 18)}…` : e.label}
                  </button>
                ))}
              </div>
            )}

            {chart ? (
              chart.system === 'ziwei' ? (
                <LifeKLine system="ziwei" chart={chart.chart as ZiweiChart} />
              ) : chart.system === 'bazi' ? (
                <LifeKLine system="bazi" chart={chart.chart as BaziChart} />
              ) : (
                <LifeKLine system="vedic" chart={chart.chart as VedicChart} />
              )
            ) : (
              <div className="moon-kline-empty">
                {history.length
                  ? '这份资料在当前体系下无法起盘，换一套主盘或重新填写出生地后再试。'
                  : '人生 K 线需要一张主盘作为底稿。'}
                <br />
                <Link href="/chart">去排一张紫微盘 →</Link>
              </div>
            )}
          </div>
        </section>

        <section className="moon-section" aria-labelledby="moon-relations-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">02 / RELATIONS &amp; QUESTIONS</div>
              <h2 id="moon-relations-title">关系与问事，<em>各有其盘</em></h2>
            </div>
            <p>合盘看两个人的结构，问事盘看一个问题当下的落点。它们不属于排盘页的附属按钮。</p>
          </div>
          <div className="moon-entry-grid">
            <Link href="/heming" className="moon-entry is-live">
              <span className="moon-entry__no">01 / SYNASTRY</span>
              <h3>紫微合盘</h3>
              <small>TWO CHARTS · ONE MIRROR</small>
              <p>把两张命盘叠在一起，看夫妻宫、福德宫与四化如何互相触发。</p>
              <span className="moon-entry__status"><b>已开放</b> · 进入合盘 →</span>
            </Link>
            <Link href="/buqua" className="moon-entry is-live">
              <span className="moon-entry__no">02 / HORARY</span>
              <h3>紫微卜卦</h3>
              <small>ONE QUESTION · ONE MOMENT</small>
              <p>以问事当下起盘，只看这一件事的落点，不推大限流年。</p>
              <span className="moon-entry__status"><b>已开放</b> · 进入问事 →</span>
            </Link>
          </div>
        </section>

        <section className="moon-section" aria-labelledby="moon-entries-title">
          <div className="moon-section__head">
            <div>
              <div className="moon-section__no">03 / FIVE ENTRIES</div>
              <h2 id="moon-entries-title">人生五问，<em>逐一亮相</em></h2>
            </div>
            <p>这些入口只在综合页出现。未完成的能力明确标注筹备中，不拿空卡片冒充功能。</p>
          </div>
          <div className="moon-entry-grid">
            {ENTRIES.map((item, i) => (
              <div key={item.title} className="moon-entry" aria-disabled="true">
                <span className="moon-entry__no">0{i + 3} / {item.en}</span>
                <h3>{item.title}</h3>
                <small>{item.en}</small>
                <p>{item.desc}</p>
                <span className="moon-entry__status"><b>{item.status}</b> · 仅登记，不开放入口</span>
              </div>
            ))}
          </div>
        </section>

        <footer className="moon-foot">
          <div className="moon-foot__row">
            <div className="moon-foot__brand">墨荆<small>SYNTHESIS · MOON LEDGER 16 · V1.0.18</small></div>
            <div className="moon-foot__links"><Link href="/terms">服务条款</Link><Link href="/privacy">隐私政策</Link></div>
          </div>
          <p>人生 K 线、合盘与问事均为传统文化算法演示，不构成预测、医疗、投资、法律或重大决策建议。</p>
        </footer>
      </main>
    </div>
  );
}
