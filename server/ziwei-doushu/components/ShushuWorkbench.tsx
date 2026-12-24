'use client';
/**
 * /shushu — 术数中心
 * 统一表单 + 统一盘面渲染 + 统一 AI 解读。
 * 与 /chart（紫微）、/bazi（八字）、/vedic（吠陀）互补，不重复其功能。
 */
import { useEffect, useMemo, useState, useRef } from 'react';
import Link from 'next/link';
import ReadingChat from '@/components/ReadingChat';
import DateTimePicker from '@/components/ui/DateTimePicker';
import SiteHeader from '@/components/SiteHeader';
import InkSelect from '@/components/ui/InkSelect';
import AgreementModal from '@/components/AgreementModal';
import ShushuResultView from '@/components/ShushuResultView';
import { METHODS, METHOD_MAP, CITY_COORDS, type CalcResult, type ShushuInput } from '@/lib/shushu/core';
import { calcShushu } from '@/lib/shushu';
import { saveLastCast, readCastHistory, appendCastHistory, type LastCast } from '@/lib/cast-store';
import { MBTI_QUESTIONS } from '@/lib/shushu/mbti';
import { resolveChoice, type SmartPick, type Choice } from '@/lib/smart';
import { chargePoints } from '@/lib/client/points';

const JIA_OPTS: Choice[] = [
  { value: 'shi', label: '时家' }, { value: 'ri', label: '日家' }, { value: 'yue', label: '月家' },
  { value: 'nian', label: '年家' }, { value: 'ke', label: '刻家' },
];
const FA_OPTS: Choice[] = [{ value: 'chaibu', label: '拆补法' }, { value: 'futou', label: '符头法' }];
const PAN_OPTS: Choice[] = [{ value: 'zhuan', label: '转盘' }, { value: 'fei', label: '飞盘' }];
const TAROT_SPREAD_OPTS: Choice[] = [
  { value: 'one', label: '单张指引' }, { value: 'three', label: '三张' },
  { value: 'cross', label: '凯尔特十字' }, { value: 'relation', label: '关系牌阵' },
  { value: 'choice', label: '二选一' },
];
const NM_SPREAD_OPTS: Choice[] = [
  { value: 'one', label: '单张' }, { value: 'three', label: '三张' },
  { value: 'nine', label: '九宫格' }, { value: 'five', label: '五张线性' },
];
const TAIYI_FA_OPTS: Choice[] = [
  { value: '0', label: '太乙统宗' }, { value: '1', label: '太乙金镜' },
  { value: '2', label: '太乙淘金歌' }, { value: '3', label: '太乙局' },
];
const TAIYI_JI_OPTS: Choice[] = [
  { value: '0', label: '年计' }, { value: '1', label: '月计' }, { value: '2', label: '日计' },
  { value: '3', label: '时计' }, { value: '4', label: '分计' },
];
import { SITTING_24 } from '@/lib/shushu/xuankong';

const GROUPS = ['占卜', '三式', '牌卡', '择日', '风水', '运气', '星象', '其他'];

const withSmart = (label: string, items: Choice[]) => [{ value: 'smart', label }, ...items];
const LINGQIAN_XI_OPTS: Choice[] = [
  { value: 'smart', label: '智能（随机签系）' },
  { value: 'guanyin', label: '观音灵签 100' },
  { value: 'guandi', label: '关帝灵签 100' },
  { value: 'hdx', label: '黄大仙灵签 99' },
  { value: 'ssgw', label: '三山国王 41' },
  { value: 'ssgw61', label: '三山国王 61（潮汕）' },
];
const LIUYAO_QIGUA_OPTS: Choice[] = [
  { value: 'smart', label: '智能（随机起卦）' },
  { value: 'coin', label: '铜钱摇卦' },
  { value: 'time', label: '时间起卦（梅花式）' },
  { value: 'number', label: '数字起卦' },
  { value: 'manual', label: '手动排卦' },
];
const MEIHUA_QIGUA_OPTS: Choice[] = [
  { value: 'smart', label: '智能（随机起卦）' },
  { value: 'time', label: '时间起卦' },
  { value: 'number', label: '数字起卦' },
  { value: 'word', label: '字数起卦（用所问字句）' },
];
const QZ_CATEGORY_OPTS: Choice[] = ['综合', '财运', '事业', '感情', '健康', '出行', '官非', '学业', '寻物', '其他']
  .map((x) => ({ value: x, label: x }));

function Field({ label, hint, full = false, children }: { label: string; hint?: string; full?: boolean; children: React.ReactNode }) {
  return (
    <div className={`ui-field${full ? ' ui-field--full' : ''}`}>
      <span className="ui-field__label">{label}{hint ? <em>{hint}</em> : null}</span>
      {children}
    </div>
  );
}

export default function ShushuWorkbench({ initialMethod, single = false }: { initialMethod?: string; single?: boolean }) {
  const initial = initialMethod && METHOD_MAP[initialMethod] ? initialMethod : 'liuyao';
  const [method, setMethod] = useState(initial);
  const [deckOpen, setDeckOpen] = useState(!initialMethod);
  const [datetime, setDatetime] = useState('2000-01-01T00:00');
  const [gender, setGender] = useState<'male' | 'female'>('male');
  const [num1, setNum1] = useState('');
  const [num2, setNum2] = useState('');
  const [spread, setSpread] = useState('smart');
  const [city, setCity] = useState('北京');
  const [sitting, setSitting] = useState('子');
  const [taiyiFa, setTaiyiFa] = useState('smart');
  const [taiyiJi, setTaiyiJi] = useState('smart');
  const [qimenFa, setQimenFa] = useState('smart');
  const [qimenPan, setQimenPan] = useState('smart');
  const [qimenJia, setQimenJia] = useState('smart');
  const [xuanTi, setXuanTi] = useState('none');
  const [xuanDu, setXuanDu] = useState('0');
  const [lingqianXi, setLingqianXi] = useState('smart');
  const [smartPicks, setSmartPicks] = useState<SmartPick[]>([]);
  const [qigua, setQigua] = useState('coin');
  const [mhQigua, setMhQigua] = useState('smart');
  const [manualLines, setManualLines] = useState('');
  const [xrItem, setXrItem] = useState('');
  const [xrDays, setXrDays] = useState('30');
  const [question, setQuestion] = useState('');
  const [qzCategory, setQzCategory] = useState('综合');
  const [mbtiAns, setMbtiAns] = useState<number[]>(() => Array(MBTI_QUESTIONS.length).fill(-1));

  // 从首页二级卡片带 ?method= 进来时直接选中
  useEffect(() => {
    if (single) return;
    const m = new URLSearchParams(window.location.search).get('method');
    if (m && METHOD_MAP[m]) { setMethod(m); setDeckOpen(false); }
  }, [single]);

  const [result, setResult] = useState<CalcResult | null>(null);
  const [used, setUsed] = useState<ShushuInput | null>(null);
  const [loading, setLoading] = useState(false);
  const [err, setErr] = useState('');
  const [xiangKind, setXiangKind] = useState<'face' | 'hand'>('face');
  const [xiangImg, setXiangImg] = useState('');
  const xiangRef = useRef<HTMLInputElement | null>(null);
  const [castHistory, setCastHistory] = useState<LastCast[]>([]);
  const [historyOpen, setHistoryOpen] = useState(false);
  const [draftNote, setDraftNote] = useState('');
  const [draftReady, setDraftReady] = useState(false);

  useEffect(() => {
    setCastHistory(readCastHistory('zwShushuHistory'));
  }, []);

  // 每个二级术数独立草稿：误划出界、切后台、返回首页再进来都能恢复。
  const draftKey = `zwShushuDraft:${method}`;
  useEffect(() => {
    setDraftReady(false);
    setDraftNote('');
    try {
      const raw = localStorage.getItem(draftKey);
      if (raw) {
        const d = JSON.parse(raw) as Record<string, unknown>;
        const str = (k: string, fallback = '') => (typeof d[k] === 'string' ? (d[k] as string) : fallback);
        setDatetime(str('datetime', datetime));
        setGender(d.gender === 'female' ? 'female' : 'male');
        setNum1(str('num1'));
        setNum2(str('num2'));
        setSpread(str('spread', 'smart'));
        setCity(str('city', '北京'));
        setSitting(str('sitting', '子'));
        setTaiyiFa(str('taiyiFa', 'smart'));
        setTaiyiJi(str('taiyiJi', 'smart'));
        setQimenFa(str('qimenFa', 'smart'));
        setQimenPan(str('qimenPan', 'smart'));
        setQimenJia(str('qimenJia', 'smart'));
        setXuanTi(str('xuanTi', 'none'));
        setXuanDu(str('xuanDu', '0'));
        setLingqianXi(str('lingqianXi', 'smart'));
        setQigua(str('qigua', 'coin'));
        setMhQigua(str('mhQigua', 'smart'));
        setManualLines(str('manualLines'));
        setXrItem(str('xrItem'));
        setXrDays(str('xrDays', '30'));
        setQuestion(str('question'));
        setQzCategory(str('qzCategory', '综合'));
        setXiangKind(d.xiangKind === 'hand' ? 'hand' : 'face');
        if (Array.isArray(d.mbtiAns)) {
          const answers = d.mbtiAns as unknown[];
          setMbtiAns(Array(MBTI_QUESTIONS.length).fill(-1).map((v, i) => (typeof answers[i] === 'number' ? answers[i] as number : v)));
        }
        setDraftNote('已恢复上次填写');
      } else {
        // 首次进入才取当前时间；放到 effect 里，避免 SSR 预渲染时间与客户端时间不一致。
        const n = new Date();
        const p = (x: number) => String(x).padStart(2, '0');
        setDatetime(`${n.getFullYear()}-${p(n.getMonth() + 1)}-${p(n.getDate())}T${p(n.getHours())}:${p(n.getMinutes())}`);
      }
    } catch { /* ignore */ }
    setDraftReady(true);
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [draftKey]);

  useEffect(() => {
    if (!draftReady) return;
    const t = window.setTimeout(() => {
      try {
        localStorage.setItem(draftKey, JSON.stringify({
          datetime, gender, num1, num2, spread, city, sitting, taiyiFa, taiyiJi,
          qimenFa, qimenPan, qimenJia, xuanTi, xuanDu, lingqianXi, qigua, mhQigua,
          manualLines, xrItem, xrDays, question, qzCategory, mbtiAns, xiangKind, ts: Date.now(),
        }));
      } catch { /* ignore */ }
    }, 350);
    return () => window.clearTimeout(t);
  }, [draftReady, draftKey, datetime, gender, num1, num2, spread, city, sitting, taiyiFa, taiyiJi, qimenFa, qimenPan, qimenJia, xuanTi, xuanDu, lingqianXi, qigua, mhQigua, manualLines, xrItem, xrDays, question, qzCategory, mbtiAns, xiangKind]);

  const applyCastHistory = (c: LastCast) => {
    const i = c.input as ShushuInput;
    if (i.method && METHOD_MAP[i.method]) setMethod(i.method);
    setDatetime(i.datetime || datetime);
    setGender(i.gender === 'female' ? 'female' : 'male');
    setNum1(i.numbers?.[0] != null ? String(i.numbers[0]) : '');
    setNum2(i.numbers?.[1] != null ? String(i.numbers[1]) : '');
    setSpread(i.spread || 'smart');
    setCity(i.city || '北京');
    setSitting(i.sitting || '子');
    setTaiyiFa(i.variant || 'smart');
    setTaiyiJi(i.ji || 'smart');
    setQimenFa(i.qimenFa || 'smart');
    setQimenPan(i.qimenPan || 'smart');
    setQimenJia(i.qimenJia || 'smart');
    setXuanTi(i.xuankongTi || 'none');
    setXuanDu(i.xuankongDu != null ? String(i.xuankongDu) : '0');
    setLingqianXi(i.lingqianXi || 'smart');
    setQigua(i.qigua || 'coin');
    setMhQigua(i.qigua || 'smart');
    setXrItem(i.xuanriItem || '');
    setXrDays(i.xuanriDays != null ? String(i.xuanriDays) : '30');
    setQuestion(i.question || '');
    setQzCategory(i.category || '综合');
    setXiangKind(i.xiangKind === 'hand' ? 'hand' : 'face');
    if (Array.isArray(i.mbti)) setMbtiAns(i.mbti);
    setResult(null); setUsed(null); setErr(''); setHistoryOpen(false);
    window.setTimeout(() => document.getElementById('shushu-form-title')?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 60);
  };

  // 选图：等比缩到最长边 1024，转 JPEG base64（降低体积，便于视觉模型处理）
  const pickXiangImage = (file: File) => {
    const reader = new FileReader();
    reader.onload = () => {
      const img = new Image();
      img.onload = () => {
        const MAX = 1024;
        const scale = Math.min(1, MAX / Math.max(img.width, img.height));
        const w = Math.round(img.width * scale);
        const h = Math.round(img.height * scale);
        const canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext('2d');
        if (!ctx) return;
        ctx.drawImage(img, 0, 0, w, h);
        setXiangImg(canvas.toDataURL('image/jpeg', 0.85));
      };
      img.src = String(reader.result);
    };
    reader.readAsDataURL(file);
  };

  const def = METHOD_MAP[method];
  const needs = useMemo(() => new Set(def?.needs || []), [def]);

  const openDeck = () => {
    setDeckOpen(true);
    window.setTimeout(() => {
      document.getElementById('shushu-methods')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }, 80);
  };

  const pickMethod = (id: string) => {
    setMethod(id);
    setResult(null);
    setUsed(null);
    setErr('');
    setSmartPicks([]);
    setSpread('smart');
    setDeckOpen(false);
    window.setTimeout(() => {
      document.getElementById('shushu-form-title')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }, 80);
  };

  const submit = async () => {
    setErr('');
    let nums = [Number(num1), Number(num2)].filter((n) => Number.isFinite(n) && n > 0);

    // ── 智能：随机落到具体门派，并记录所选以便展示 ──
    const picks: SmartPick[] = [];
    // 只对当前方法真正用到的字段做「智能」随机；无关字段不随机、不展示。
    const rc = (key: string, cur: string, pool: Choice[], enabled = true) => {
      if (!enabled) return cur;
      const r = resolveChoice(key, cur, pool);
      if (r.pick) picks.push(r.pick);
      return r.value;
    };
    const qiguaPool: Choice[] = method === 'liuyao'
      ? [{ value: 'coin', label: '铜钱摇卦' }, { value: 'time', label: '时间起卦' },
         ...(nums.length >= 2 ? [{ value: 'number', label: '数字起卦' }] : [])]
      : [{ value: 'time', label: '时间起卦' }, { value: 'number', label: '数字起卦' },
         ...((question || '').trim().length >= 2 ? [{ value: 'word', label: '字数起卦' }] : [])];
    const isQigua = method === 'liuyao' || method === 'meihua';
    const isQimen = method === 'qimen';
    const isSpread = method === 'tarot' || method === 'lenormand';
    const qiguaV = rc('起卦法', method === 'liuyao' ? qigua : mhQigua, qiguaPool, isQigua);
    const jiaV = rc('起局', qimenJia, JIA_OPTS, isQimen);
    const faV = rc('定局', qimenFa, FA_OPTS, isQimen);
    const panV = rc('盘式', qimenPan, PAN_OPTS, isQimen);
    const spreadV = rc('牌阵', spread, method === 'lenormand' ? NM_SPREAD_OPTS : TAROT_SPREAD_OPTS, isSpread);
    const xiV = rc('签系', lingqianXi, [
      { value: 'guanyin', label: '观音灵签 100' }, { value: 'guandi', label: '关帝灵签 100' },
      { value: 'hdx', label: '黄大仙灵签 99' }, { value: 'ssgw', label: '三山国王 41' },
      { value: 'ssgw61', label: '三山国王 61（潮汕）' },
    ], method === 'lingqian');
    const xuanTiV = rc('起星', xuanTi, [{ value: 'none', label: '正向起星' }, { value: 'ti', label: '兼向替卦' }], method === 'xuankong');
    const tyFaV = rc('太乙法', taiyiFa, TAIYI_FA_OPTS, method === 'taiyi');
    const tyJiV = rc('太乙计', taiyiJi, TAIYI_JI_OPTS, method === 'taiyi');

    if (method === 'liuyao' && qiguaV === 'manual') {
      nums = manualLines.split(/[^0-9]+/).filter((x) => x).map(Number).slice(0, 6);
      if (nums.length !== 6 || nums.some((v) => ![6, 7, 8, 9].includes(v))) {
        setErr('手动排卦请按「初爻 → 上爻」填 6 个数，每个取 6/7/8/9（6 老阴 7 少阳 8 少阴 9 老阳）');
        return;
      }
    }
    setSmartPicks(picks);
    if (method === 'qizheng-bu' && !question.trim()) {
      setErr('卜卦先写所问何事，再静心起盘。');
      return;
    }
    const seed = Math.floor(Math.random() * 2_000_000_000);
    const input: ShushuInput = {
      method,
      seed,
      datetime,
      gender: needs.has('gender') ? gender : undefined,
      numbers: needs.has('numbers') && nums.length ? nums : undefined,
      spread: needs.has('spread') ? spreadV : undefined,
      city: needs.has('city') ? city : undefined,
      sitting: needs.has('sitting') ? sitting : undefined,
      variant: method === 'taiyi' ? tyFaV : undefined,
      qimenFa: method === 'qimen' ? faV : undefined,
      xuankongTi: method === 'xuankong' ? xuanTiV : undefined,
      xuankongDu: method === 'xuankong' ? Number(xuanDu) || 0 : undefined,
      lingqianXi: method === 'lingqian' ? xiV : undefined,
      xuanriItem: method === 'huangli' ? (xrItem || undefined) : undefined,
      xuanriDays: method === 'huangli' ? Number(xrDays) || 0 : undefined,
      qimenJia: method === 'qimen' ? jiaV : undefined,
      qimenPan: method === 'qimen' ? panV : undefined,
      qigua: method === 'liuyao' || method === 'meihua' ? qiguaV : undefined,
      ji: method === 'taiyi' ? tyJiV : undefined,
      question: question.trim() || undefined,
      category: method === 'qizheng-bu' ? qzCategory : undefined,
      image: method === 'xiangtu' ? xiangImg : undefined,
      xiangKind: method === 'xiangtu' ? xiangKind : undefined,
      mbti: method === 'mbti' ? mbtiAns : undefined,
    };
    if (method === 'xiangtu' && !xiangImg) {
      setErr('面相手相（图片）需要先上传一张照片');
      return;
    }
    if (method === 'mbti' && mbtiAns.some((x) => x < 0)) {
      setErr(`还有 ${mbtiAns.filter((x) => x < 0).length} 题未答`);
      return;
    }
    const charged = await chargePoints('chart', 'standard');
    if (!charged.ok) return;
    setLoading(true);
    setResult(null);
    setUsed(null);
    try {
      // 离线排盘：直接在本机计算，断网也能起局
      const result = await calcShushu(input);
      setResult(result);
      setUsed(input);
      const castLabel = `${def?.name || method} · ${datetime.replace('T', ' ')}`;
      const cast: LastCast = { input, picks, label: castLabel, ts: Date.now() };
      saveLastCast('zwShushuLastCast', cast);
      setCastHistory(appendCastHistory('zwShushuHistory', cast));
      // 单门页面原地出盘：不再跳转聚合盘面页 /shushu/chart。
    } catch (e) {
      setErr(e instanceof Error ? e.message : String(e));
    } finally {
      setLoading(false);
    }
  };

  const pageTitle = single
    ? (method === 'qizheng' ? '七政四余 · 命盘' : method === 'qizheng-bu' ? '七政四余 · 卜卦' : (def?.name ?? '术数'))
    : '二级术数';
  const pageDesc = single
    ? (method === 'qizheng'
      ? '以出生时刻立命：先看四柱命主，再看命宫、命度与十一曜布十二宫。'
      : method === 'qizheng-bu'
        ? '以所问之事起卦：月将加时、卯上安命，十二宫逆布，按问事类别取用宫位。'
        : (def?.desc ?? ''))
    : `${METHODS.length} 门术数可选 · 六爻 · 梅花 · 奇门 · 六壬 · 太乙 · 灵签 · 塔罗 · 黄历 · 星象 · 风水`;

  return (
    <div style={{ background: 'var(--bg-page)', minHeight: '100vh' }}>
    <AgreementModal />
      {single ? (
        <SiteHeader
          label={
            method === 'qizheng'
              ? '七政四余 · 命盘'
              : method === 'qizheng-bu'
                ? '七政四余 · 卜卦'
                : `${def?.name ?? '术数'}${def?.group ? ` · ${def.group}` : ''}`
          }
          current={method}
        />
      ) : (
        <div className="px-5 py-4 flex items-center justify-between" style={{ borderBottom: '1px solid var(--bdr)' }}>
          <Link href="/" style={{ fontSize: 13, color: 'var(--ac)', letterSpacing: '0.25em', textDecoration: 'none' }}>← 首页</Link>
          <div style={{ fontSize: 13, color: 'var(--tx-3)', letterSpacing: '0.25em' }}>墨荆 · 二级术数</div>
          <div className="flex gap-3">
            <Link href="/bazi" style={{ fontSize: 12.5, color: 'var(--ac)', textDecoration: 'none' }}>八字</Link>
            <Link href="/vedic" style={{ fontSize: 12.5, color: 'var(--ac)', textDecoration: 'none' }}>吠陀</Link>
          </div>
        </div>
      )}

      <div className="zg-container">
        <div className="text-center mb-6">
          <h1 style={{ fontSize: 'clamp(24px, 4vw, 34px)', color: 'var(--tx-0)', letterSpacing: '0.16em', fontWeight: 700 }}>
            {pageTitle}
          </h1>
          <p style={{ fontSize: 13, color: 'var(--tx-2)', marginTop: 8, letterSpacing: '0.06em', lineHeight: 1.8 }}>
            {pageDesc}
          </p>
          <p style={{ fontSize: 11.5, color: 'var(--tx-3)', marginTop: 4 }}>
            每个盘都可 AI 解读，解读已注入「盘面事实 + 方法规则库」
          </p>
          {single && (method === 'qizheng' || method === 'qizheng-bu') && (
            <div className="qz-mode-note">
              {method === 'qizheng' ? (
                <>
                  <b>命盘 · 看一生</b>
                  <span>四柱 → 命宫 → 十一曜 → 十二宫；以出生时刻定命，问的是“我是谁、这一生的格局”。</span>
                  <Link href="/qizheng-bu">要问一件具体事？转到卜卦 →</Link>
                </>
              ) : (
                <>
                  <b>卜卦 · 看一事</b>
                  <span>所问 → 取用宫 → 月将加时 → 十二宫逆布；以起卦时刻定局，问的是“这件事当下如何”。</span>
                  <Link href="/qizheng">想看本命格局？转到命盘 →</Link>
                </>
              )}
            </div>
          )}
        </div>

        {(draftNote || castHistory.length > 0) && (
          <div className="shushu-draft-tools">
            {draftNote && <span className="shushu-draft-note">✓ {draftNote}，草稿会自动保存</span>}
            {castHistory.length > 0 && (
              <button type="button" className="shushu-history-btn" onClick={() => setHistoryOpen((v) => !v)}>
                历史排盘 · {castHistory.length}
              </button>
            )}
          </div>
        )}
        {historyOpen && (
          <div className="shushu-history">
            <div className="shushu-history__head">
              <b>最近排盘参数</b>
              <button type="button" onClick={() => setHistoryOpen(false)} aria-label="关闭历史">×</button>
            </div>
            {castHistory.map((c) => (
              <button key={c.ts} type="button" className="shushu-history__item" onClick={() => applyCastHistory(c)}>
                <span>{c.label}</span>
                <em>{new Date(c.ts).toLocaleString('zh-CN', { month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit' })} · 点击载入参数</em>
              </button>
            ))}
          </div>
        )}

        {/* 方法选择：Uiverse 纸感选择卡（二级单页隐藏；选择后收起，直接进入表单） */}
        {!single && (
          <>
          {!deckOpen && def ? (
            <div className="ui-method-current">
              <span className="ui-method__icon">{def.name.slice(0, 1)}</span>
              <div className="ui-method-current__meta">
                <b>{def.name}</b>
                <span>{def.group} · {def.desc}</span>
              </div>
              <button type="button" className="ui-method-current__switch" onClick={openDeck}>换方法 ↑</button>
            </div>
          ) : (
          <div className="ui-method-deck" id="shushu-methods">
            {GROUPS.map((g) => {
              const items = METHODS.filter((m) => m.group === g);
              if (!items.length) return null;
              return (
                <div key={g} className="ui-method-group">
                  <div className="ui-method-group__head"><b>{g}</b><span>{items.length} 门</span></div>
                  <div className="ui-method-grid">
                    {items.map((m) => {
                      const active = method === m.id;
                      return (
                        <button key={m.id} type="button" onClick={() => pickMethod(m.id)}
                          title={m.desc}
                          aria-pressed={active}
                          className={`ui-method ${active ? 'is-active' : ''}`}>
                          <span className="ui-method__top">
                            <span className="ui-method__icon">{m.name.slice(0, 1)}</span>
                            <span className="ui-method__name">{m.name}</span>
                          </span>
                          <span className="ui-method__desc">{m.desc}</span>
                          <span className="ui-method__check" aria-hidden>✓</span>
                        </button>
                      );
                    })}
                  </div>
                </div>
              );
            })}
          </div>
          )}
          </>
        )}

        {/* 起局表单：与三主盘 BirthForm 同一套纸感字段、标签与圆角 */}
        <section className="ui-form-card" aria-labelledby="shushu-form-title">
          <header className="ui-form-card__head">
            <div className="ui-form-card__kicker">INPUT · {def?.name || '术数'}</div>
            <h2 id="shushu-form-title" className="ui-form-card__title">
              {method === 'qizheng' ? '出生信息' : method === 'qizheng-bu' ? '起卦信息' : '起局信息'}
            </h2>
            <p className="ui-form-card__desc">
              {method === 'qizheng'
                ? '填写出生时刻与出生城市；先排四柱，再布十一曜与十二宫。'
                : method === 'qizheng-bu'
                  ? '先写所问何事，再选问事类别；以起卦时刻的月将加时安命。'
                  : def?.desc}
              {method === 'liuyao' && <><br /><span>数字选填：填两个数可复现同一卦。</span></>}
              {method === 'meihua' && <><br /><span>数字不填则按时间起卦。</span></>}
            </p>
          </header>

          <div className="ui-form-grid">
            {needs.has('datetime') && (
              <Field label={method === 'qizheng' ? '出生时间（北京时间）' : method === 'qizheng-bu' ? '起卦时间（北京时间）' : '起局时间（北京时间）'} full>
                <DateTimePicker value={datetime} onChange={setDatetime} />
              </Field>
            )}

            {needs.has('gender') && (
              <Field label="性别">
                <div className="ui-gender" role="group" aria-label="性别">
                  {(['male', 'female'] as const).map((g) => {
                    const active = gender === g;
                    return (
                      <button key={g} type="button" aria-pressed={active}
                        className={`ui-gender__btn${active ? ' is-active' : ''}`}
                        onClick={() => setGender(g)}>
                        {g === 'male' ? '♂ 男' : '♀ 女'}
                      </button>
                    );
                  })}
                </div>
              </Field>
            )}

            {needs.has('numbers') && method === 'lingqian' && (
              <>
                <Field label="签系">
                  <InkSelect value={lingqianXi} onChange={setLingqianXi} options={LINGQIAN_XI_OPTS} ariaLabel="签系" />
                </Field>
                <Field label="签号（选填）">
                  <input className="ui-input" value={num1} onChange={(e) => setNum1(e.target.value)}
                    placeholder={lingqianXi === 'ssgw' ? '1-41' : lingqianXi === 'ssgw61' ? '1-61' : lingqianXi === 'hdx' ? '1-99' : '1-100'}
                    inputMode="numeric" />
                </Field>
              </>
            )}

            {needs.has('numbers') && method !== 'lingqian' && !(method === 'liuyao' && (qigua === 'time' || qigua === 'manual')) && !(method === 'meihua' && mhQigua !== 'number') && (
              <>
                <Field label="数字 1（选填）">
                  <input className="ui-input" value={num1} onChange={(e) => setNum1(e.target.value)} placeholder="第一个数" inputMode="numeric" />
                </Field>
                <Field label="数字 2（选填）">
                  <input className="ui-input" value={num2} onChange={(e) => setNum2(e.target.value)} placeholder="第二个数" inputMode="numeric" />
                </Field>
              </>
            )}

            {method === 'liuyao' && qigua === 'manual' && (
              <Field label="手动排卦" hint="初爻 → 上爻，6/7/8/9" full>
                <input className="ui-input" value={manualLines} onChange={(e) => setManualLines(e.target.value)}
                  placeholder="如 7 8 9 6 7 8" inputMode="numeric" />
              </Field>
            )}

            {needs.has('spread') && (
              <Field label="牌阵">
                <InkSelect value={spread} onChange={setSpread}
                  options={withSmart('智能（随机牌阵）', method === 'lenormand' ? NM_SPREAD_OPTS : TAROT_SPREAD_OPTS)}
                  ariaLabel="牌阵" />
              </Field>
            )}

            {needs.has('sitting') && (
              <Field label="坐山">
                <InkSelect value={sitting} onChange={setSitting}
                  options={SITTING_24.map((x) => ({ value: x.name, label: `${x.name}山${x.name === '子' ? '（坐北朝南）' : ''}` }))}
                  ariaLabel="坐山" menuMaxHeight={300} />
              </Field>
            )}

            {needs.has('city') && (
              <Field label={method === 'qizheng' ? '出生城市' : method === 'qizheng-bu' ? '起卦地点' : '城市'}>
                <InkSelect value={city} onChange={setCity}
                  options={Object.keys(CITY_COORDS).map((x) => ({ value: x, label: x }))}
                  ariaLabel="城市" menuMaxHeight={300} />
              </Field>
            )}

            {method === 'qimen' && (
              <>
                <Field label="起局">
                  <InkSelect value={qimenJia} onChange={setQimenJia} options={withSmart('智能（随机起局）', JIA_OPTS)} ariaLabel="奇门起局" />
                </Field>
                <Field label="定局">
                  <InkSelect value={qimenFa} onChange={setQimenFa} options={withSmart('智能（随机定局）', FA_OPTS)} ariaLabel="奇门定局" />
                </Field>
                <Field label="盘式">
                  <InkSelect value={qimenPan} onChange={setQimenPan} options={withSmart('智能（随机盘式）', PAN_OPTS)} ariaLabel="奇门盘式" />
                </Field>
              </>
            )}

            {method === 'meihua' && (
              <Field label="起卦法">
                <InkSelect value={mhQigua} onChange={setMhQigua} options={MEIHUA_QIGUA_OPTS} ariaLabel="梅花起卦法" />
              </Field>
            )}

            {method === 'liuyao' && (
              <Field label="起卦法">
                <InkSelect value={qigua} onChange={setQigua} options={LIUYAO_QIGUA_OPTS} ariaLabel="六爻起卦法" />
              </Field>
            )}

            {method === 'taiyi' && (
              <>
                <Field label="太乙法">
                  <InkSelect value={taiyiFa} onChange={setTaiyiFa} options={withSmart('智能（随机古法）', TAIYI_FA_OPTS)} ariaLabel="太乙法" />
                </Field>
                <Field label="计法">
                  <InkSelect value={taiyiJi} onChange={setTaiyiJi} options={withSmart('智能（随机计法）', TAIYI_JI_OPTS)} ariaLabel="太乙计法" />
                </Field>
              </>
            )}

            {method === 'xuankong' && (
              <>
                <Field label="起星">
                  <InkSelect value={xuanTi} onChange={setXuanTi}
                    options={[{ value: 'smart', label: '智能（随机起星）' }, { value: 'none', label: '正向起星' }, { value: 'ti', label: '兼向替卦' }]}
                    ariaLabel="玄空起星" />
                </Field>
                <Field label="兼向度数（选填）">
                  <input className="ui-input" value={xuanDu} onChange={(e) => setXuanDu(e.target.value)} placeholder="0-15" inputMode="decimal" />
                </Field>
              </>
            )}

            {method === 'huangli' && (
              <>
                <Field label="择日事项">
                  <InkSelect value={xrItem} onChange={setXrItem}
                    options={[
                      { value: '', label: '当日黄历（不择日）' },
                      ...['嫁娶', '移徙', '开市', '出行', '祭祀', '动土', '安葬', '修造', '入宅', '祈福'].map((x) => ({ value: x, label: `择日 · ${x}` })),
                    ]}
                    ariaLabel="择日事项" />
                </Field>
                {xrItem && (
                  <Field label="向后扫描天数">
                    <input className="ui-input" value={xrDays} onChange={(e) => setXrDays(e.target.value)} placeholder="1-120，默认 30" inputMode="numeric" />
                  </Field>
                )}
              </>
            )}

            {method === 'xiangtu' && (
              <>
                <Field label="相术类型">
                  <InkSelect value={xiangKind} onChange={(v) => setXiangKind(v as 'face' | 'hand')}
                    options={[{ value: 'face', label: '面相' }, { value: 'hand', label: '手相' }]} ariaLabel="相术类型" />
                </Field>
                <Field label="照片">
                  <input ref={xiangRef} type="file" accept="image/jpeg,image/png,image/webp" style={{ display: 'none' }}
                    onChange={(e) => { const f = e.target.files?.[0]; if (f) pickXiangImage(f); }} />
                  <button type="button" className="ui-upload" onClick={() => xiangRef.current?.click()}>
                    {xiangImg ? '重新选择照片' : '选择照片'}
                  </button>
                </Field>
                <Field label="预览" full>
                  <div className="ui-upload-preview">
                    {xiangImg ? (
                      <>
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        <img src={xiangImg} alt="预览" />
                        <button type="button" className="ui-btn ui-btn--ghost ui-btn--sm" onClick={() => { setXiangImg(''); if (xiangRef.current) xiangRef.current.value = ''; }}>
                          移除照片
                        </button>
                      </>
                    ) : (
                      <span>尚未选照片 · 支持 JPG/PNG/WebP，会自动压缩到 1024px</span>
                    )}
                  </div>
                </Field>
              </>
            )}

            {method === 'mbti' && (
              <Field label="20 题倾向测评" hint="选更接近的一项" full>
                <div className="ui-mbti">
                  {MBTI_QUESTIONS.map((item, i) => (
                    <div key={item.q} className="ui-mbti__row">
                      <span className="ui-mbti__index">{String(i + 1).padStart(2, '0')}</span>
                      <span className="ui-mbti__q">{item.q}</span>
                      <div className="ui-mbti__opts">
                        {[item.a, item.b].map((opt, k) => (
                          <button key={opt} type="button"
                            className={`ui-mbti__opt${mbtiAns[i] === k ? ' is-active' : ''}`}
                            onClick={() => setMbtiAns((arr) => arr.map((v, j) => (j === i ? k : v)))}>
                            {opt}
                          </button>
                        ))}
                      </div>
                    </div>
                  ))}
                </div>
              </Field>
            )}

            {method === 'qizheng-bu' && (
              <Field label="问事类别">
                <InkSelect value={qzCategory} onChange={setQzCategory} options={QZ_CATEGORY_OPTS} ariaLabel="问事类别" />
              </Field>
            )}

            {method !== 'qizheng' && (
              <Field
                label={method === 'qizheng-bu' ? '所问何事（必填）' : '所问之事（选填）'}
                hint={method === 'qizheng-bu' ? '一事一占，写清对象与时间范围' : undefined}
                full
              >
                <input className="ui-input" value={question} onChange={(e) => setQuestion(e.target.value)}
                  placeholder={method === 'qizheng-bu'
                    ? '例如：这次换工作三个月内能否落定？'
                    : method === 'mbti' ? '例如：我的性格适合什么方向？' : '例如：这次换工作要注意什么？'} />
              </Field>
            )}
          </div>

          <div className="ui-form-actions">
            <button type="button" className="ui-form-submit" onClick={submit} disabled={loading}>
              <span>{loading
                ? (method === 'qizheng-bu' ? '起卦中…' : '起盘中…')
                : method === 'qizheng' ? '排本命盘 · 七政四余'
                  : method === 'qizheng-bu' ? '静心起卦 · 七政四余'
                    : `开始起盘 · ${def?.name || '术数'}`}</span>
              {!loading && <span aria-hidden>→</span>}
            </button>
          </div>
          {err && <div className="ui-form-error" role="alert">{err}</div>}
        </section>

        {result && (
          <div className="mt-6 flex flex-col gap-4">
            <ShushuResultView result={result} datetime={datetime} methodLabel={def?.name} />

            {used && (
              <ReadingChat
                api="/api/shushu/interpret"
                input={used as unknown as Record<string, unknown>}
                localKind={method === 'xiangtu' || method === 'xiangshu' ? undefined : 'shushu'}
                localInput={used as unknown as Record<string, unknown>}
                localResult={result as unknown as Record<string, unknown>}
                storageKey="zwShushuModel"
                placeholder={question ? `继续追问：${question}` : '想就这个盘问什么？'}
                quick={['把这个盘讲得再具体一点', '这件事的关键阻力在哪？', '给我三条可执行建议']}
              />
            )}
          </div>
        )}
      </div>
    </div>
  );
}