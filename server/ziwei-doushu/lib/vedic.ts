/**
 * 吠陀占星（Jyotish）计算层：调用服务器本地的 pyswisseph 脚本，返回结构化星盘。
 *
 * 之所以走子进程而不是纯 TS：真实星历需要 Swiss Ephemeris，Node 生态没有等价实现。
 * 每次调用约 0.3–0.6s（Python 启动 + 星历读取），只在提交表单时触发一次。
 */
import { spawn } from 'node:child_process';

const PY_BIN = process.env.VEDIC_PY_BIN || '/opt/ziwei/services/vedic-venv/bin/python';
const PY_SCRIPT = process.env.VEDIC_PY_SCRIPT || '/opt/ziwei/services/vedic_calc.py';

/** 按今天日期从 Vimshottari 序列取当前大运 / 副运，避免模型误判“资料未提供”。 */
function currentDashaLine(chart: VedicChart): string {
  const seq = chart.dasha?.sequence || [];
  if (!seq.length) return '';
  const today = new Date().toISOString().slice(0, 10);
  const md = seq.find((m) => m.start <= today && today <= m.end) || null;
  if (!md) return `【当前运期（按 ${today}）】\n- 当前日期不在已列出的九段大运范围内。`;
  const ad = (md.sub || []).find((s) => s.start <= today && today <= s.end) || null;
  return [
    `【当前运期（按 ${today}）】`,
    `- 当前大运：${md.lord}（${md.start} → ${md.end}）`,
    ad ? `- 当前副运：${ad.lord}（${ad.start} → ${ad.end}）` : '- 当前副运：未落在已列副运区间',
    '- 以上由星历直接计算，回答“当前大运/当前运期”时必须引用本段，禁止回答资料没有提供。',
  ].join('\n');
}

export interface VedicInput {
  name?: string;
  gender?: string;
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  /** IANA 时区，如 Asia/Shanghai */
  tz?: string;
  lat: number;
  lon: number;
  /** 岁差口径：true_citra（真追迹，默认）/ lahiri（拉希尔） */
  ayanamsa?: 'true_citra' | 'lahiri' | 'raman' | 'krishnamurti';
}

export interface VedicPlanet {
  name: string;
  lon: number;
  signIndex: number;
  sign: string;
  signEn: string;
  degInSign: number;
  degStr: string;
  house: number;
  nakshatra: string;
  pada: number;
  retrograde: boolean;
  speed: number;
  dignity?: string;
  combust?: boolean;
}

export interface VedicHouse {
  house: number;
  signIndex: number;
  sign: string;
  lord: string;
  occupants: string[];
}

export interface VedicDashaPeriod {
  lord: string;
  start: string;
  end: string;
  years: number;
  sub: { lord: string; start: string; end: string }[];
}

export interface VedicChart {
  input: {
    name: string;
    gender: string;
    local: string;
    tz: string;
    lat: number;
    lon: number;
    utc: string;
    jdUt: number;
  };
  ayanamsa: number;
  lagna: {
    lon: number;
    signIndex: number;
    sign: string;
    degInSign: number;
    degStr: string;
    nakshatra: string;
    pada: number;
    lord: string;
  };
  planets: VedicPlanet[];
  houses: VedicHouse[];
  dashamsha: { name: string; sign: string }[];
  yogas: { name: string; detail: string }[];
  dasha: {
    moonNakshatra: string;
    moonNakshatraLord: string;
    balanceYears: number;
    sequence: VedicDashaPeriod[];
    currentAtBirth: { maha: string; antar: string; mahaRange: string } | null;
  };
  meta: { engine: string; generatedAt: string; notes: string };
}

export function calcVedic(input: VedicInput): Promise<VedicChart> {
  return new Promise((resolve, reject) => {
    if (!Number.isFinite(input.year) || input.year < 1800 || input.year > 2399) {
      reject(new Error('出生年份需在 1800–2399 之间（星历覆盖范围）'));
      return;
    }
    if (!Number.isFinite(input.lat) || input.lat < -66 || input.lat > 66) {
      reject(new Error('纬度需在 ±66° 之间（极区宫制不稳定）'));
      return;
    }
    if (!Number.isFinite(input.lon) || input.lon < -180 || input.lon > 180) {
      reject(new Error('经度需在 ±180° 之间'));
      return;
    }

    const child = spawn(PY_BIN, [PY_SCRIPT], { stdio: ['pipe', 'pipe', 'pipe'] });
    let out = '';
    let err = '';
    let settled = false;

    const timer = setTimeout(() => {
      if (settled) return;
      settled = true;
      child.kill('SIGKILL');
      reject(new Error('吠陀排盘超时（>20s）'));
    }, 20000);

    child.stdout.on('data', (d) => { out += String(d); });
    child.stderr.on('data', (d) => { err += String(d); });
    child.on('error', (e) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      reject(new Error(`无法启动 Python 排盘进程：${e.message}`));
    });
    child.on('close', (code) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      const text = out.trim();
      if (!text) {
        reject(new Error(`排盘无输出（exit ${code}）${err ? `：${err.slice(0, 300)}` : ''}`));
        return;
      }
      try {
        const data = JSON.parse(text);
        if (data.error) reject(new Error(data.error));
        else resolve(data as VedicChart);
      } catch {
        reject(new Error(`排盘结果解析失败：${text.slice(0, 200)}`));
      }
    });

    child.stdin.write(JSON.stringify(input));
    child.stdin.end();
  });
}

export function vedicToPromptText(chart: VedicChart): string {
  const lines: string[] = [];
  lines.push('【出生信息】');
  lines.push(`当地时间：${chart.input.local}（${chart.input.tz}），UTC：${chart.input.utc}`);
  lines.push(`经纬度：${chart.input.lat.toFixed(4)}, ${chart.input.lon.toFixed(4)}；岁差基准：True Chitra（ayanamsa ${chart.ayanamsa.toFixed(4)}°）`);
  lines.push('');

  lines.push('【上升 Lagna】');
  lines.push(`${chart.lagna.sign}座 ${chart.lagna.degStr}，${chart.lagna.nakshatra}宿第 ${chart.lagna.pada} 分，星座主星：${chart.lagna.lord}`);
  lines.push('');

  lines.push('【九曜落宫】');
  for (const p of chart.planets) {
    const flags = [p.retrograde ? '逆行' : '', p.dignity || '', p.combust ? '燃烧' : ''].filter(Boolean).join('/');
    lines.push(`- ${p.name}：${p.sign}座 ${p.degStr}，第 ${p.house} 宫，${p.nakshatra}宿第 ${p.pada} 分${flags ? `（${flags}）` : ''}`);
  }
  lines.push('');

  lines.push('【十二宫】');
  for (const h of chart.houses) {
    lines.push(`- ${h.house} 宫：${h.sign}座，宫主 ${h.lord}${h.occupants.length ? `，入驻：${h.occupants.join('、')}` : ''}`);
  }
  lines.push('');

  lines.push('【D10 事业分盘（星座）】');
  lines.push(chart.dashamsha.map((d) => `${d.name}→${d.sign}`).join('；'));
  lines.push('');

  if (chart.yogas.length) {
    lines.push('【检测到的瑜伽】');
    for (const y of chart.yogas) lines.push(`- ${y.name}：${y.detail}`);
    lines.push('');
  }

  lines.push('【Vimshottari 大运】');
  if (chart.dasha?.sequence?.length) {
    lines.push(`月亮宿：${chart.dasha.moonNakshatra}（宿主 ${chart.dasha.moonNakshatraLord}），出生时余额 ${chart.dasha.balanceYears} 年`);
    for (const md of chart.dasha.sequence) {
      lines.push(`- ${md.lord} ${md.start} → ${md.end}（${md.years} 年）`);
      lines.push(`  副运：${md.sub.map((s) => `${s.lord} ${s.start}~${s.end}`).join('，')}`);
    }
    const cur = currentDashaLine(chart);
    if (cur) { lines.push(''); lines.push(cur); }
  } else {
    lines.push('- 星历未返回大运序列；不得编造，需说明缺少星历数据。');
  }

  return lines.join('\n');
}
