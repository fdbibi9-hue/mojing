/**
 * 大六壬（九宗门）
 * 月将加时 → 天地盘 → 四课 → 三传（伏吟/返吟/贼克/比用/涉害/遥克/八专/别责/昴星）→ 十二天将
 * 说明：九宗门按通行口径实现；个别课体的中末传取法各家另有异说，盘面会注明课体供对照。
 */
import { Solar } from 'lunar-javascript';
import { BRANCHES, STEMS, ELEM_OF_BRANCH, ELEM_OF_STEM, CONTROLS, parseDT, type CalcResult, type ShushuInput } from './core';

const JIANG: Record<string, string> = { 子: '神后', 丑: '大吉', 寅: '功曹', 卯: '太冲', 辰: '天罡', 巳: '太乙', 午: '胜光', 未: '小吉', 申: '传送', 酉: '从魁', 戌: '河魁', 亥: '登明' };
// 中气 → 月将
const JIANG_BY_JQ: Record<string, string> = {
  雨水: '亥', 春分: '戌', 谷雨: '酉', 小满: '申', 夏至: '未', 大暑: '午',
  处暑: '巳', 秋分: '辰', 霜降: '卯', 小雪: '寅', 冬至: '丑', 大寒: '子',
};
const JI_GONG: Record<string, string> = { 甲: '寅', 乙: '辰', 丙: '巳', 戊: '巳', 丁: '未', 己: '未', 庚: '申', 辛: '戌', 壬: '亥', 癸: '丑' };
const GAN_GUI: Record<string, [string, string]> = {
  甲: ['丑', '未'], 戊: ['丑', '未'], 庚: ['丑', '未'], 乙: ['子', '申'], 己: ['子', '申'],
  丙: ['亥', '酉'], 丁: ['亥', '酉'], 壬: ['卯', '巳'], 癸: ['卯', '巳'], 辛: ['午', '寅'],
};
const JIANG_STARS = ['贵人', '螣蛇', '朱雀', '六合', '勾陈', '青龙', '天空', '白虎', '太常', '玄武', '太阴', '天后'];

const ke = (a: string, b: string) => CONTROLS[a] === b; // a 克 b
const chong = (b: string) => BRANCHES[(BRANCHES.indexOf(b) + 6) % 12];
const XING: Record<string, string> = {
  子: '卯', 卯: '子', 寅: '巳', 巳: '申', 申: '寅', 丑: '戌', 戌: '未', 未: '丑',
  辰: '辰', 午: '午', 酉: '酉', 亥: '亥',
};
const SANHE: Record<string, string> = {
  申: '水', 子: '水', 辰: '水', 寅: '火', 午: '火', 戌: '火',
  巳: '金', 酉: '金', 丑: '金', 亥: '木', 卯: '木', 未: '木',
};
const SANHE_GROUP: Record<string, string[]> = {
  水: ['申', '子', '辰'], 火: ['寅', '午', '戌'], 金: ['巳', '酉', '丑'], 木: ['亥', '卯', '未'],
};
const YIMA: Record<string, string> = {
  申: '寅', 子: '寅', 辰: '寅', 寅: '申', 午: '申', 戌: '申',
  巳: '亥', 酉: '亥', 丑: '亥', 亥: '巳', 卯: '巳', 未: '巳',
};
const HE_GAN: Record<string, string> = { 甲: '己', 己: '甲', 乙: '庚', 庚: '乙', 丙: '辛', 辛: '丙', 丁: '壬', 壬: '丁', 戊: '癸', 癸: '戊' };

/**
 * 涉害深浅：从所临地盘位起，顺行归本家，途中每遇「克上神」或「被上神克」的地盘支计一重。
 * 各家对起止位是否计入略有出入，此处不计起点、计本家之前各宫。
 */
function sheHaiDepth(upper: string, tian: Record<string, string>): number {
  const pos = BRANCHES.findIndex((g) => tian[g] === upper);
  const home = BRANCHES.indexOf(upper);
  if (pos < 0) return 0;
  let count = 0;
  let i = pos;
  for (let step = 0; step < 12; step++) {
    if (i !== pos) {
      const g = BRANCHES[i];
      if (ke(ELEM_OF_BRANCH[g], ELEM_OF_BRANCH[upper]) || ke(ELEM_OF_BRANCH[upper], ELEM_OF_BRANCH[g])) count++;
    }
    if (i === home) break;
    i = (i + 1) % 12;
  }
  return count;
}

export function calcDaLiuRen(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0).getLunar();
  const dayGZ = lunar.getDayInGanZhi();
  const hourGZ = lunar.getTimeInGanZhi();
  const dayGan = dayGZ[0], dayZhi = dayGZ[1];
  const hourZhi = hourGZ[1];

  // 月将：取最近一个已过的中气
  let jiangBranch = '亥';
  try {
    const prev = lunar.getPrevJieQi(true);
    const name = prev.getName();
    const table = lunar.getJieQiTable();
    const now = Solar.fromYmdHms(dt.y, dt.mo, dt.d, dt.h, dt.mi, 0).getJulianDay();
    const passed = Object.entries(table)
      .map(([k, v]) => ({ name: k, jd: (v as { getJulianDay(): number }).getJulianDay() }))
      .filter((x) => x.jd <= now && JIANG_BY_JQ[x.name])
      .sort((a, b) => b.jd - a.jd);
    if (passed.length) jiangBranch = JIANG_BY_JQ[passed[0].name];
    else if (JIANG_BY_JQ[name]) jiangBranch = JIANG_BY_JQ[name];
  } catch { /* 兜底用亥将 */ }

  const jIdx = BRANCHES.indexOf(jiangBranch);
  const hIdx = BRANCHES.indexOf(hourZhi);
  const tian: Record<string, string> = {};
  BRANCHES.forEach((g, i) => { tian[g] = BRANCHES[(jIdx + i - hIdx + 24) % 12]; });

  // 四课
  const ganGong = JI_GONG[dayGan];
  const c1up = tian[ganGong];
  const c2up = tian[c1up];
  const c3up = tian[dayZhi];
  const c4up = tian[c3up];
  const kes = [
    { no: 1, lower: dayGan, lowerElem: ELEM_OF_STEM[dayGan], upper: c1up, elem: ELEM_OF_BRANCH[c1up] },
    { no: 2, lower: c1up, lowerElem: ELEM_OF_BRANCH[c1up], upper: c2up, elem: ELEM_OF_BRANCH[c2up] },
    { no: 3, lower: dayZhi, lowerElem: ELEM_OF_BRANCH[dayZhi], upper: c3up, elem: ELEM_OF_BRANCH[c3up] },
    { no: 4, lower: c3up, lowerElem: ELEM_OF_BRANCH[c3up], upper: c4up, elem: ELEM_OF_BRANCH[c4up] },
  ];

  const yangDay = ['甲', '丙', '戊', '庚', '壬'].includes(dayGan);
  const fuYin = BRANCHES.every((g) => tian[g] === g);
  const fanYin = BRANCHES.every((g) => tian[g] === chong(g));

  const zei = kes.filter((k) => ke(k.lowerElem, k.elem));      // 下贼上
  const keUp = kes.filter((k) => ke(k.elem, k.lowerElem));     // 上克下

  let first = '', second = '', third = '';
  let method = '';
  let keTi = '';
  let note = '';

  const chain = (f: string) => { first = f; second = tian[f]; third = tian[second]; };

  if (fuYin) {
    // 伏吟：天地盘同。阳日取干上神（自任），阴日取支上神（自信）；中末取刑
    method = '伏吟法';
    keTi = yangDay ? '自任课' : '自信课';
    first = yangDay ? tian[ganGong] : tian[dayZhi];
    second = XING[first];
    third = XING[second];
    note = '伏吟课以刑取中末传；若遇自刑（辰午酉亥），中末传按通行做法取冲神，此处仍按刑链显示，请对照师传。';
  } else if (fanYin) {
    // 返吟：天地盘全冲
    if (zei.length || keUp.length) {
      const cand = zei.length ? zei : keUp;
      method = '返吟·贼克';
      keTi = zei.length ? '无依课（重审）' : '无亲课（元首）';
      chain(cand[0].upper);
    } else {
      method = '返吟·驿马';
      keTi = '无依课';
      chain(YIMA[dayZhi]);
      note = '返吟无克取驿马发用。';
    }
  } else {
    let cand = zei.length ? zei : keUp;
    if (cand.length === 1) {
      method = '贼克法';
      keTi = zei.length ? '重审课' : '元首课';
      chain(cand[0].upper);
    } else if (cand.length > 1) {
      // 比用：取与日干阴阳相同者
      const bi = cand.filter((k) => (BRANCHES.indexOf(k.upper) % 2 === 0) === yangDay);
      if (bi.length === 1) {
        method = '比用法';
        keTi = '知一课';
        chain(bi[0].upper);
      } else {
        // 涉害：取归本家途中所历克数最深者
        const pool = bi.length > 1 ? bi : cand;
        const scored = pool.map((k) => ({ k, depth: sheHaiDepth(k.upper, tian) }));
        const max = Math.max(...scored.map((x) => x.depth));
        const deep = scored.filter((x) => x.depth === max);
        if (deep.length === 1) {
          method = `涉害法（深 ${max} 重）`;
          keTi = '涉害课';
          chain(deep[0].k.upper);
        } else {
          const meng = deep.filter((x) => '寅申巳亥'.includes(x.k.upper));
          const zhong = deep.filter((x) => '子午卯酉'.includes(x.k.upper));
          if (meng.length) {
            method = '涉害·见机';
            keTi = '见机课';
            chain(meng[0].k.upper);
          } else if (zhong.length) {
            method = '涉害·察微';
            keTi = '察微课';
            chain(zhong[0].k.upper);
          } else {
            method = '涉害·缀瑕';
            keTi = '缀瑕课';
            chain(yangDay ? c1up : c3up);
            note = '涉害深浅俱等，取日干上神（阳日）或日支上神（阴日）发用，即缀瑕课。';
          }
        }
      }
    }

    if (!first) {
      // 遥克：四课上神与日干相克
      const yao = kes.filter((k) => ke(k.elem, ELEM_OF_STEM[dayGan]) || ke(ELEM_OF_STEM[dayGan], k.elem));
      if (yao.length) {
        const yy = yao.filter((k) => (BRANCHES.indexOf(k.upper) % 2 === 0) === yangDay);
        const use = yy.length ? yy[0] : yao[0];
        method = '遥克法';
        keTi = ke(use.elem, ELEM_OF_STEM[dayGan]) ? '蒿矢课' : '弹射课';
        chain(use.upper);
      }
    }

    if (!first) {
      const sameGanZhi = ganGong === dayZhi;   // 干支同位 → 八专
      const sameUpper = c1up === c3up;         // 干上神=支上神 → 四课不全 → 别责
      if (sameGanZhi) {
        // 八专：阳日从干上神顺数三位，阴日从支上神逆数三位
        method = '八专法';
        keTi = '八专课';
        const base = yangDay ? c1up : c3up;
        const dir = yangDay ? 1 : -1;
        const f = BRANCHES[((BRANCHES.indexOf(base) + dir * 2) % 12 + 12) % 12];
        chain(f);
        note = '八专课四课只有两课，按阳日顺数三位、阴日逆数三位发用；中末传亦有取干上/支上神的异说。';
      } else if (sameUpper) {
        // 别责：阳日取干合之寄宫上神，阴日取日支三合前一位上神
        method = '别责法';
        keTi = '别责课';
        if (yangDay) {
          const heGan = HE_GAN[dayGan] || '己';
          chain(tian[JI_GONG[heGan] || '未']);
        } else {
          const group = SANHE_GROUP[SANHE[dayZhi]];
          const idx = group.indexOf(dayZhi);
          chain(tian[group[(idx + 1) % 3]]);
        }
        note = '别责课四课不全，阳日取干合寄宫上神、阴日取日支三合前一位上神发用。';
      } else {
        // 昴星：无克无遥克
        method = '昴星法';
        keTi = yangDay ? '虎视课' : '冬蛇掩目课';
        if (yangDay) {
          first = tian['酉'];
          second = c3up;
        } else {
          first = BRANCHES.find((g) => tian[g] === '酉') || '酉';
          second = c1up;
        }
        third = tian[second];
        note = '昴星课阳日取地盘酉上神（虎视）、阴日取天盘酉下神（冬蛇掩目）发用。';
      }
    }
  }

  // ── 常用神煞（按通行规则计算；49 神煞各家名录不一，此处列常用项）──
  const monthBranch = lunar.getMonthInGanZhi()[1];
  const seasonKey = ['寅', '卯', '辰'].includes(monthBranch) ? '春'
    : ['巳', '午', '未'].includes(monthBranch) ? '夏'
    : ['申', '酉', '戌'].includes(monthBranch) ? '秋' : '冬';
  const RILU: Record<string, string> = { 甲: '寅', 乙: '卯', 丙: '巳', 丁: '午', 戊: '巳', 己: '午', 庚: '申', 辛: '酉', 壬: '亥', 癸: '子' };
  const DINGMA: Record<string, string> = { 甲子: '卯', 甲戌: '丑', 甲申: '亥', 甲午: '酉', 甲辰: '未', 甲寅: '巳' };
  const TIANXI: Record<string, string> = { 春: '戌', 夏: '丑', 秋: '辰', 冬: '未' };
  const YUE_DE: Record<string, string> = { 水: '壬', 火: '丙', 木: '甲', 金: '庚' };
  const TIAN_DE: Record<string, string> = { 寅: '丁', 卯: '申', 辰: '壬', 巳: '辛', 午: '亥', 未: '甲', 申: '癸', 酉: '寅', 戌: '丙', 亥: '乙', 子: '巳', 丑: '庚' };
  const RI_HAI: Record<string, string> = { 子: '未', 丑: '午', 寅: '巳', 卯: '辰', 辰: '卯', 巳: '寅', 午: '丑', 未: '子', 申: '亥', 酉: '戌', 戌: '酉', 亥: '申' };
  const YOUDU: Record<string, string> = { 水: '寅', 火: '申', 金: '巳', 木: '亥' };

  const gzIdxOf = (g: string): number => {
    const gi = STEMS.indexOf(g[0]), bi = BRANCHES.indexOf(g[1]);
    if (gi < 0 || bi < 0) return 0;
    for (let i = 0; i < 60; i++) if (i % 10 === gi && i % 12 === bi) return i;
    return 0;
  };
  const xunJia = `甲${BRANCHES[(Math.floor(gzIdxOf(dayGZ) / 10) * 10) % 12]}`;

  const shenSha: { name: string; zhi: string; note: string }[] = [];
  const addSS = (name: string, zhi: string, note: string) => {
    if (BRANCHES.includes(zhi)) shenSha.push({ name, zhi, note });
  };
  addSS('日禄', RILU[dayGan], `${dayGan}日禄在${RILU[dayGan]}（临官之位）`);
  addSS('驿马', YIMA[dayZhi], `日支${dayZhi}三合局之马，主变动出行`);
  addSS('丁马', DINGMA[xunJia] || '', `旬中遁丁（${xunJia}旬）`);
  addSS('天喜', TIANXI[seasonKey], `${seasonKey}季天喜，主喜事吉庆`);
  addSS('月德', YUE_DE[SANHE[monthBranch]] || '', `${monthBranch}月月德（${YUE_DE[SANHE[monthBranch]]}）`);
  addSS('天德', TIAN_DE[monthBranch] || '', `${monthBranch}月天德`);
  addSS('月破', chong(monthBranch), `${monthBranch}月相冲之支`);
  addSS('日破', chong(dayZhi), `日支${dayZhi}相冲之支`);
  addSS('日刑', XING[dayZhi], `日支${dayZhi}所刑`);
  addSS('日害', RI_HAI[dayZhi], `日支${dayZhi}六害`);
  const yd = YOUDU[SANHE[dayZhi]] || '';
  addSS('游都', yd, `日支${dayZhi}三合之游都（贼来之路）`);
  addSS('鲁都', chong(yd), `游都相冲即鲁都（贼巢之处）`);
  // 丁马/天喜等以支记的，落宫看天盘
  const ssRows = shenSha.map((x) => [
    x.name,
    `${x.zhi}（${JIANG[x.zhi] || ''}）`,
    tian[x.zhi] || '—',
    [first, second, third].includes(x.zhi) ? '入三传' : (c1up === x.zhi || c3up === x.zhi) ? '临干支' : '—',
    x.note,
  ]);
  const ssFacts = [
    `常用神煞（${shenSha.length} 项，按通行规则；「49 神煞」各家名录不一，未全列）：`,
    ...ssRows.map((r) => `  ${r[0]}：地盘${r[1]}，天盘${r[2]}，${r[3]} —— ${r[4]}`),
  ];

  // 十二天将
  const isDay = dt.h >= 5 && dt.h <= 16;
  const gui = GAN_GUI[dayGan][isDay ? 0 : 1];
  const guiGong = BRANCHES.find((g) => tian[g] === gui) || '子';
  const forward = '亥子丑寅卯辰'.includes(guiGong);
  const stars: Record<string, string> = {};
  for (let i = 0; i < 12; i++) {
    const g = BRANCHES[(BRANCHES.indexOf(guiGong) + (forward ? i : -i) + 24) % 12];
    stars[g] = JIANG_STARS[i];
  }

  const keRows = kes.map((k) => [
    `第${k.no}课`, `${k.lower}(${k.lowerElem})`, `${k.upper}(${k.elem})`,
    ke(k.lowerElem, k.elem) ? '下贼上' : ke(k.elem, k.lowerElem) ? '上克下' : '—',
  ]);
  const panRows = BRANCHES.map((g) => [g, tian[g], JIANG[g], stars[g] || '—']);

  const sanChuan = [first, second, third];
  const facts = [
    `时间：${dt.y}-${String(dt.mo).padStart(2, '0')}-${String(dt.d).padStart(2, '0')} ${String(dt.h).padStart(2, '0')}:${String(dt.mi).padStart(2, '0')}`,
    `日柱：${dayGZ}　时柱：${hourGZ}（${yangDay ? '阳' : '阴'}日）`,
    `月将：${jiangBranch}（${JIANG[jiangBranch]}）加 ${hourZhi}时`,
    `课体：${keTi}　取传：${method}`,
    `四课：${kes.map((k) => `${k.lower}→${k.upper}`).join('　')}`,
    `三传：初传 ${first}（${ELEM_OF_BRANCH[first]}）→ 中传 ${second}（${ELEM_OF_BRANCH[second]}）→ 末传 ${third}（${ELEM_OF_BRANCH[third]}）`,
    `贵人：${gui}（${isDay ? '昼' : '夜'}贵）临 ${guiGong}，天将${forward ? '顺' : '逆'}行`,
    keTi === '八专课' || keTi === '别责课' ? '提示：本课四课不全，属特殊课体，三传取法各家有异，断事请注明所用师传。' : '',
    '天地盘：',
    ...panRows.map((r) => `  地${r[0]} 天${r[1]} 将${r[2]} 神${r[3]}`),
    ...(ssFacts as unknown as string[]),
  ].filter(Boolean).join('\n');

  return {
    method: 'daliuren',
    title: `${dayGZ}日 ${hourGZ}时 · ${jiangBranch}将`,
    subtitle: `${keTi} · 三传 ${sanChuan.join(' → ')} · ${method}`,
    blocks: [
      { type: 'kv', items: [
        { k: '四柱', v: `${dayGZ}日 ${hourGZ}时` },
        { k: '月将', v: `${jiangBranch}（${JIANG[jiangBranch]}）` },
        { k: '课体', v: keTi },
        { k: '取传', v: method },
        { k: '三传', v: sanChuan.join(' → ') },
        { k: '贵人', v: `${gui}（${isDay ? '昼' : '夜'}）临 ${guiGong}` },
      ] },
      { type: 'table', title: '四课', head: ['课', '下神', '上神', '克'], rows: keRows },
      { type: 'table', title: '天地盘与天将', head: ['地盘', '天盘', '月将', '天将'], rows: panRows },
      ...(note ? [{ type: 'lines' as const, title: '取传说明', lines: [note] }] : []),
      { type: 'table', title: `常用神煞（${shenSha.length} 项）`, head: ['神煞', '地盘宫', '天盘神', '落处', '说明'], rows: ssRows },
    ],
    facts,
  };
}
