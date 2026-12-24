'use client';
import { useState, useMemo, useEffect } from 'react';
import { motion, AnimatePresence } from 'framer-motion';
import type { BirthInfo } from '@/lib/ziwei/types';
import { SHICHEN } from '@/lib/ziwei/constants';
import { useTheme } from '@/components/ThemeProvider';
import { formToBirthInfo } from '@/lib/ziwei/share';
import { calculateTrueSolarTime, formatTrueSolarClock } from '@/lib/ziwei/true-solar-time';
import InkSelect, { type InkOption } from '@/components/ui/InkSelect';
import PlacePicker from '@/components/ui/PlacePicker';
import TimePicker from '@/components/ui/TimePicker';
import { lunarToSolar, solarToLunar, leapMonthOf } from '@/lib/ziwei/lunar-date';

export interface BirthFormState {
  name: string;
  year: string;
  month: string;
  day: string;
  clockHour: string;
  clockMinute: string;
  unknownTime: boolean;
  province: string;
  city: string;
  longitude: number;
  gender: 'male' | 'female';
  /** 输入日期口径；缺省按公历，兼容旧草稿和旧链接。 */
  calendar?: 'solar' | 'lunar';
  /** calendar=lunar 时是否闰月 */
  leapMonth?: boolean;
}

interface BirthFormProps {
  onSubmit: (info: BirthInfo) => void;
  loading?: boolean;
  initialData?: Partial<BirthFormState>;
  onFormSave?: (data: BirthFormState) => void;
  /** 隐藏内部「立即起盘」按钮（合盘等场景由父级统一触发） */
  hideSubmit?: boolean;
  /** 草稿自动保存的 localStorage 键（防误关丢失）；传了才启用 */
  draftKey?: string;
}

const SHICHEN_NAMES = ['子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥'];

const MONTH_OPTIONS: InkOption[] = Array.from({ length: 12 }, (_, i) => ({
  value: String(i + 1), label: `${i + 1} 月`,
}));
const DAY_OPTIONS: InkOption[] = Array.from({ length: 31 }, (_, i) => ({
  value: String(i + 1), label: `${i + 1} 日`,
}));

/** 检查日期是否合法 */
function isValidDate(y: number, m: number, d: number): boolean {
  if (!y || !m || !d) return false;
  const date = new Date(y, m - 1, d);
  return date.getFullYear() === y && date.getMonth() === m - 1 && date.getDate() === d;
}

export default function BirthForm({ onSubmit, loading, initialData, onFormSave, hideSubmit, draftKey }: BirthFormProps) {
  const { theme } = useTheme();
  const isDark = theme === 'dark';

  const [form, setForm] = useState<BirthFormState>({
    name: initialData?.name ?? '',
    year: initialData?.year ?? '',
    month: initialData?.month ?? '',
    day: initialData?.day ?? '',
    clockHour: initialData?.clockHour ?? '8',
    clockMinute: initialData?.clockMinute ?? '0',
    unknownTime: initialData?.unknownTime ?? false,
    province: initialData?.province ?? '',
    city: initialData?.city ?? '',
    longitude: initialData?.longitude ?? 120,
    gender: initialData?.gender ?? 'male',
    calendar: initialData?.calendar ?? 'solar',
    leapMonth: initialData?.leapMonth ?? false,
  });

  // ── 草稿自动保存：防手滑误触关闭丢填写内容 ──
  useEffect(() => {
    if (!draftKey || initialData) return;
    try {
      const raw = localStorage.getItem(draftKey);
      if (raw) setForm(prev => ({ ...prev, ...JSON.parse(raw) }));
    } catch { /* ignore */ }
  }, [draftKey, initialData]);

  useEffect(() => {
    if (!draftKey || initialData) return;
    const t = window.setTimeout(() => {
      try { localStorage.setItem(draftKey, JSON.stringify(form)); } catch { /* ignore */ }
    }, 400);
    return () => window.clearTimeout(t);
  }, [draftKey, initialData, form]);

  const [touched, setTouched] = useState<Record<string, boolean>>({});
  const [submitAttempted, setSubmitAttempted] = useState(false);

  // 表单状态变化时实时同步给父级（合盘等场景下父级靠这个收集双方数据）
  useEffect(() => {
    onFormSave?.({ ...form });
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [form]);

  // 真太阳时预览：经度差 + 均时差，与 formToBirthInfo 排盘时同一实现。
  // 未选出生地（province 为空）时不做校正，与 BirthInfo.longitude 的取值口径一致，
  // 否则均时差会把钟表 23:00 挪到 22:4x，预览与最终排盘相差一个时辰。
  const inputYear = parseInt(form.year) || 0;
  const inputMonth = parseInt(form.month) || 0;
  const inputDay = parseInt(form.day) || 0;
  const lunarAsSolar = form.calendar === 'lunar'
    ? lunarToSolar(inputYear, inputMonth, inputDay, !!form.leapMonth)
    : null;
  const calcYear = form.calendar === 'lunar' ? (lunarAsSolar?.year || 0) : inputYear;
  const calcMonth = form.calendar === 'lunar' ? (lunarAsSolar?.month || 0) : inputMonth;
  const calcDay = form.calendar === 'lunar' ? (lunarAsSolar?.day || 0) : inputDay;

  const solarInfo = useMemo(() => calculateTrueSolarTime({
    year: calcYear,
    month: calcMonth,
    day: calcDay,
    clockHour: parseInt(form.clockHour) || 0,
    clockMinute: parseInt(form.clockMinute) || 0,
    longitude: form.province ? form.longitude : undefined,
  }), [calcYear, calcMonth, calcDay, form.clockHour, form.clockMinute, form.longitude, form.province]);

  const branch = form.unknownTime ? 0 : solarInfo.branch;
  const offsetMin = Math.round(solarInfo.totalCorrectionMinutes);
  const shichenInfo = SHICHEN[branch];

  // ─── 校验逻辑 ───────────────────────────────────────────
  const y = parseInt(form.year) || 0;
  const m = parseInt(form.month) || 0;
  const d = parseInt(form.day) || 0;

  const lunarInvalid = form.calendar === 'lunar' && !!form.year && !!form.month && !!form.day && !lunarAsSolar;
  const leapAvailable = form.calendar === 'lunar' && !!y && !!m && leapMonthOf(y) === m;
  const errors = {
    year: !form.year ? '请输入出生年份'
      : y < 1900 || y > 2026 ? '年份范围：1900–2026'
      : '',
    month: !form.month ? '请选择月份' : '',
    day: !form.day ? '请选择日期'
      : form.calendar === 'lunar'
        ? (lunarInvalid ? '这个农历日期不存在，请检查闰月' : '')
        : (form.year && form.month && !isValidDate(y, m, d) ? `${m}月没有${d}日` : ''),
  };
  const hasError = Object.values(errors).some(Boolean);

  // ─── 完成度（用于进度条） ────────────────────────────────
  const steps = [
    !!form.year && !!form.month && !!form.day && !errors.year && !errors.month && !errors.day,
    !!form.province && !!form.city,
    form.unknownTime || (!!form.clockHour && !!form.clockMinute),
    true, // 性别有默认值
  ];
  const completedSteps = steps.filter(Boolean).length;

  // ─── Summary chip：全部必填完成后显示 ───────────────────
  const showSummary = steps[0] && steps[2] && !hasError;
  const lunarInfo = form.calendar === 'lunar'
    ? (lunarAsSolar ? { text: `农历 ${y}年${form.leapMonth ? '闰' : ''}${m}月${d}日`, solar: `${lunarAsSolar.year}年${lunarAsSolar.month}月${lunarAsSolar.day}日` } : null)
    : (form.year && form.month && form.day && isValidDate(y, m, d)
      ? (() => { const l = solarToLunar(y, m, d); return l ? { text: `公历 ${y}年${m}月${d}日`, solar: `农历 ${l.text}` } : null; })()
      : null);
  const summaryText = showSummary
    ? [
        lunarInfo?.text || `${y}年${m}月${d}日`,
        form.city || (form.province ? form.province : ''),
        form.unknownTime ? '时辰不详' : `${SHICHEN_NAMES[branch]}时`,
        form.gender === 'male' ? '男' : '女',
      ].filter(Boolean).join(' · ')
    : '';

  const handleSubmit = (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitAttempted(true);
    setTouched({ year: true, month: true, day: true });
    if (hasError) return;
    if (draftKey) { try { localStorage.removeItem(draftKey); } catch { /* ignore */ } }
    onFormSave?.({ ...form });
    // 统一走 lib/ziwei/share.ts 的转换：它负责晚子时换日（23:00–23:59 按次日排盘）。
    // 在这里手拼 BirthInfo 会绕过这条规则，使 /chart 与 /heming 对同一份输入排出相差一天的盘。
    onSubmit(formToBirthInfo(form));
  };

  // ─── 样式变量 ────────────────────────────────────────────
  const bg = isDark ? 'rgba(8,16,40,0.85)' : 'rgba(255,255,255,0.92)';
  const border = isDark ? 'rgba(255,255,255,0.12)' : 'rgba(200,160,60,0.2)';
  // 暗色模式标签提亮：从 rgba(74,112,144,1) → rgba(180,200,225,0.9)
  const labelClr = isDark ? 'rgba(180,200,225,0.9)' : 'rgba(120,80,10,0.55)';
  const inputBg = isDark ? 'rgba(255,255,255,0.06)' : 'rgba(255,252,240,0.8)';
  const inputBorder = isDark ? 'rgba(255,255,255,0.18)' : 'rgba(200,160,60,0.25)';
  // 输入文字提亮：从 #c8d8f0 → #e8eef8
  const inputClr = isDark ? '#e8eef8' : '#2a1a00';
  const focusBorder = isDark ? 'rgba(212,168,67,0.5)' : 'rgba(180,120,20,0.5)';
  const errorClr = isDark ? '#f87171' : '#dc2626';
  const goldText = isDark ? '#d4a843' : '#7a5008';
  const goldLine = isDark ? 'rgba(212,168,67,0.4)' : 'rgba(140,100,20,0.4)';
  const summaryBg = isDark ? 'rgba(37,99,235,0.12)' : 'rgba(37,99,235,0.07)';
  const summaryBorder = isDark ? 'rgba(37,99,235,0.35)' : 'rgba(37,99,235,0.25)';
  const summaryClr = isDark ? 'rgba(147,197,253,0.9)' : 'rgba(37,99,235,0.85)';

  const inputStyle = {
    background: inputBg,
    border: `1px solid ${inputBorder}`,
    color: inputClr,
    borderRadius: '14px',
    padding: '10px 14px',
    fontSize: '15px',
    width: '100%',
    outline: 'none',
    transition: 'border-color 0.2s',
  } as React.CSSProperties;

  const errorInputStyle = { ...inputStyle, borderColor: errorClr };

  function FieldError({ msg }: { msg: string }) {
    return (
      <AnimatePresence>
        {msg && (
          <motion.p
            initial={{ opacity: 0, y: -4, height: 0 }}
            animate={{ opacity: 1, y: 0, height: 'auto' }}
            exit={{ opacity: 0, y: -4, height: 0 }}
            transition={{ duration: 0.18 }}
            style={{ color: errorClr, fontSize: '13px', marginTop: '4px' }}
          >
            ✕ {msg}
          </motion.p>
        )}
      </AnimatePresence>
    );
  }

  // 金色涟漪：点击点扩散，星盘仪式感（reduced-motion 时 CSS 禁用动画、scale(0) 不可见）
  function spawnRipple(e: React.MouseEvent<HTMLElement>) {
    const host = e.currentTarget;
    const r = host.getBoundingClientRect();
    const span = document.createElement('span');
    span.className = 'ripple-ink';
    span.style.left = `${e.clientX - r.left}px`;
    span.style.top = `${e.clientY - r.top}px`;
    host.appendChild(span);
    setTimeout(() => span.remove(), 600);
  }

  const showErr = (field: string) => touched[field] || submitAttempted;

  return (
    <motion.form
      onSubmit={handleSubmit}
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0, x: submitAttempted && hasError ? [0, -6, 6, -4, 4, -2, 2, 0] : 0 }}
      transition={{ duration: 0.5, x: submitAttempted && hasError ? { duration: 0.4, ease: 'easeOut' } : { duration: 0.5 } }}
      className="ds-press ds-card moon-birth-form" style={{ backdropFilter: 'blur(20px)', borderColor: submitAttempted && hasError ? 'rgb(168,50,40)' : undefined }}
    >
      {/* 标题 */}
      <h3 style={{ color: goldText, fontSize: '14px', letterSpacing: '0.4em', textAlign: 'center', marginBottom: '20px', fontWeight: 500 }}>
        ── 输入生辰八字 ──
      </h3>

      {/* ── 进度条 ── */}
      <div style={{ display: 'flex', gap: '4px', marginBottom: '20px' }}>
        {steps.map((done, i) => (
          <motion.div
            key={i}
            animate={{ background: done ? (isDark ? '#d4a843' : '#b07820') : (isDark ? 'rgba(255,255,255,0.08)' : 'rgba(200,160,60,0.15)') }}
            transition={{ duration: 0.3 }}
            style={{ flex: 1, height: '2px', borderRadius: '2px' }}
          />
        ))}
      </div>

      {/* ── 姓名 ── */}
      <div style={{ marginBottom: '16px' }}>
        <label style={{ display: 'block', fontSize: '13px', color: labelClr, marginBottom: '6px', letterSpacing: '0.05em' }}>姓名（可选）</label>
        <input
          type="text"
          placeholder="请输入姓名"
          value={form.name}
          onChange={e => setForm({ ...form, name: e.target.value })}
          style={inputStyle}
          onFocus={e => { e.target.style.borderColor = focusBorder; e.target.style.boxShadow = '0 0 0 1px var(--ac-bdr), 0 0 0 4px var(--ac-bg)'; }}
          onBlur={e => { e.target.style.borderColor = inputBorder; e.target.style.boxShadow = 'none'; }}
        />
      </div>

      {/* ── 出生日期 ── */}
      <div style={{ marginBottom: '16px' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, marginBottom: '6px' }}>
          <label style={{ display: 'block', fontSize: '13px', color: labelClr, letterSpacing: '0.05em' }}>出生日期</label>
          <div style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}>
            {(['solar', 'lunar'] as const).map((cal) => (
              <button
                key={cal}
                type="button"
                onClick={() => setForm({ ...form, calendar: cal, leapMonth: cal === 'lunar' ? form.leapMonth : false })}
                style={{
                  padding: '3px 9px', borderRadius: 999, border: `1px solid ${form.calendar === cal ? goldLine : inputBorder}`,
                  background: form.calendar === cal ? (isDark ? 'rgba(212,168,67,0.16)' : 'rgba(200,160,60,0.18)') : 'transparent',
                  color: form.calendar === cal ? goldText : (isDark ? 'rgba(190,205,225,0.65)' : 'rgba(100,80,40,0.45)'),
                  fontSize: 11, cursor: 'pointer', fontWeight: form.calendar === cal ? 600 : 400,
                }}
              >
                {cal === 'solar' ? '公历' : '农历'}
              </button>
            ))}
            {form.calendar === 'lunar' && (
              <label style={{ display: 'inline-flex', alignItems: 'center', gap: 3, fontSize: 11, color: leapAvailable ? labelClr : 'var(--tx-3)', opacity: leapAvailable ? 1 : 0.45, cursor: leapAvailable ? 'pointer' : 'not-allowed' }}>
                <input
                  type="checkbox"
                  checked={!!form.leapMonth && leapAvailable}
                  disabled={!leapAvailable}
                  onChange={e => setForm({ ...form, leapMonth: e.target.checked })}
                  style={{ accentColor: '#b07820' }}
                />
                闰月
              </label>
            )}
          </div>
        </div>
        <div className="birth-date-grid" style={{ display: 'grid', gridTemplateColumns: '1fr 1fr 1fr', gap: '8px' }}>
          <div>
            <input
              type="number"
              inputMode="numeric"
              placeholder="1990"
              value={form.year}
              min={1900}
              max={2026}
              onChange={e => { setForm({ ...form, year: e.target.value }); setTouched(t => ({ ...t, year: true })); }}
              style={showErr('year') && errors.year ? errorInputStyle : inputStyle}
              onFocus={e => { e.target.style.borderColor = focusBorder; e.target.style.boxShadow = '0 0 0 1px var(--ac-bdr), 0 0 0 4px var(--ac-bg)'; }}
              onBlur={e => { e.target.style.borderColor = inputBorder; e.target.style.boxShadow = 'none'; }}
              required
            />
            <FieldError msg={showErr('year') ? errors.year : ''} />
          </div>
          <div>
            <InkSelect
              value={form.month}
              onChange={v => { setForm({ ...form, month: v }); setTouched(t => ({ ...t, month: true })); }}
              options={MONTH_OPTIONS}
              placeholder="月份"
              ariaLabel="出生月份"
              invalid={showErr('month') && !!errors.month}
            />
            <FieldError msg={showErr('month') ? errors.month : ''} />
          </div>
          <div>
            <InkSelect
              value={form.day}
              onChange={v => { setForm({ ...form, day: v }); setTouched(t => ({ ...t, day: true })); }}
              options={DAY_OPTIONS}
              placeholder="日期"
              ariaLabel="出生日期"
              invalid={showErr('day') && !!errors.day}
            />
            <FieldError msg={showErr('day') ? errors.day : ''} />
          </div>
        </div>
        {lunarInfo && (
          <div style={{ fontSize: 11, color: isDark ? 'rgba(180,210,235,0.7)' : 'rgba(100,70,10,0.5)', marginTop: 6, letterSpacing: '0.02em' }}>
            {form.calendar === 'lunar' ? `对应公历 ${lunarInfo.solar}` : `对应${lunarInfo.solar}`}
          </div>
        )}
        {form.calendar === 'lunar' && !!y && !!m && !leapAvailable && (
          <div style={{ fontSize: 10.5, color: 'var(--tx-3)', marginTop: 5, opacity: 0.8 }}>该年该月没有闰月，按普通月份排盘。</div>
        )}
      </div>

      {/* ── 出生地点 ── */}
      <div style={{ marginBottom: '16px' }}>
        <label style={{ display: 'block', fontSize: '13px', color: labelClr, marginBottom: '6px', letterSpacing: '0.05em' }}>出生地点（用于真太阳时校正）</label>
        <PlacePicker
          province={form.province}
          city={form.city}
          longitude={form.longitude}
          onChange={(prov, cityName, lon) => {
            setForm({ ...form, province: prov, city: cityName, longitude: lon });
          }}
        />
        <AnimatePresence mode="wait">
          {form.province ? (
            <motion.p
              key="location-info"
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              style={{ fontSize: '12px', color: isDark ? 'rgba(180,210,235,0.85)' : 'rgba(100,70,10,0.5)', marginTop: '5px' }}
            >
              {form.city || '（请选择城市）'} · 经度 {form.longitude.toFixed(1)}°E · 真太阳时 {formatTrueSolarClock(solarInfo)}（校正 {offsetMin > 0 ? '+' : ''}{offsetMin} 分钟）
            </motion.p>
          ) : (
            <>
            <motion.p
              key="location-hint"
              initial={{ opacity: 0 }}
              animate={{ opacity: 1 }}
              exit={{ opacity: 0 }}
              style={{ fontSize: '12px', color: isDark ? 'rgba(165,185,210,0.7)' : 'rgba(140,100,20,0.45)', marginTop: '5px' }}
            >
              * 真太阳时按出生地经度自动校正时辰，不填出生地按北京时间排盘
            </motion.p>
            <div style={{ fontSize: 11, color: 'var(--tx-3)', marginTop: 6, opacity: 0.85 }}>
              草稿会自动保存 —— 误关页面或刷新，填写内容不丢。
            </div>
            </>
          )}
        </AnimatePresence>
      </div>

      {/* ── 出生时间 ── */}
      <div style={{ marginBottom: '16px' }}>
        <label style={{ display: 'block', fontSize: '13px', color: labelClr, marginBottom: '6px', letterSpacing: '0.05em' }}>出生时间（北京时间）</label>
        <div style={{ opacity: form.unknownTime ? 0.45 : 1, pointerEvents: form.unknownTime ? 'none' : 'auto', transition: 'opacity 0.2s' }}>
          <TimePicker
            hour={form.clockHour}
            minute={form.clockMinute}
            onChange={(h, m) => setForm({ ...form, clockHour: h, clockMinute: m })}
          >
          {/* 真太阳时结果 */}
          <div style={{ textAlign: 'center', padding: '4px 0' }}>
            <span style={{ fontSize: '12px', color: isDark ? 'rgba(170,195,220,0.75)' : 'rgba(140,100,20,0.5)' }}>真太阳时 → </span>
            <span style={{ display: 'inline-flex', alignItems: 'center', overflow: 'hidden', verticalAlign: 'middle' }}>
              <motion.span key={branch} initial={{ y: '70%', opacity: 0 }} animate={{ y: 0, opacity: 1 }}
                transition={{ duration: 0.3, ease: [0.22, 1, 0.36, 1] }}
                style={{ display: 'inline-block', fontSize: '17px', color: goldText, fontWeight: 600, letterSpacing: '0.08em', lineHeight: 1.4 }}>
                {SHICHEN_NAMES[branch]}时
              </motion.span>
            </span>
            {shichenInfo && (
              <span style={{ fontSize: '12px', color: isDark ? 'rgba(170,195,220,0.75)' : 'rgba(140,100,20,0.5)', marginLeft: '4px' }}>
                （{shichenInfo.range}）
              </span>
            )}
          </div>
          </TimePicker>
        </div>
        <label style={{ display: 'flex', alignItems: 'center', gap: '8px', marginTop: '8px', cursor: 'pointer' }}>
          <input
            type="checkbox"
            checked={form.unknownTime}
            onChange={e => setForm({ ...form, unknownTime: e.target.checked })}
            style={{ position: 'absolute', opacity: 0, width: 0, height: 0 }}
          />
          <span style={{
            width: '18px', height: '18px', borderRadius: '6px', flexShrink: 0,
            display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
            border: `1px solid ${form.unknownTime ? goldLine : inputBorder}`,
            background: form.unknownTime ? (isDark ? 'rgba(212,168,67,0.16)' : 'rgba(200,160,60,0.18)') : 'transparent',
            transition: 'all 0.2s ease',
          }}>
            <svg width="11" height="11" viewBox="0 0 12 12" aria-hidden="true">
              <motion.path d="M2.5 6.2 L5 8.7 L9.5 3.3" fill="none" stroke={goldText} strokeWidth="1.9"
                strokeLinecap="round" strokeLinejoin="round" initial={false}
                animate={{ pathLength: form.unknownTime ? 1 : 0, opacity: form.unknownTime ? 1 : 0 }}
                transition={{ duration: 0.3, ease: 'easeOut' }} />
            </svg>
          </span>
          <span style={{ fontSize: '12px', color: isDark ? 'rgba(165,185,210,0.7)' : 'rgba(140,100,20,0.45)' }}>
            不知道出生时间，以子时（23:00–01:00）起盘
          </span>
        </label>
      </div>

      {/* ── 性别 ── */}
      <div style={{ marginBottom: '20px' }}>
        <label style={{ display: 'block', fontSize: '13px', color: labelClr, marginBottom: '6px', letterSpacing: '0.05em' }}>性别</label>
        <div style={{ display: 'flex', gap: '10px' }}>
          {(['male', 'female'] as const).map(g => {
            const active = form.gender === g;
            const isMale = g === 'male';
            const accent = isMale ? '37,99,235' : '225,29,72';
            return (
              <motion.button
                key={g}
                type="button"
                onClick={() => setForm({ ...form, gender: g })}
                whileTap={{ scale: 0.97 }}
                data-active={active ? 'true' : 'false'}
                className="moon-gender"
                style={{
                  flex: 1,
                  padding: '11px',
                  borderRadius: '14px',
                  fontSize: '15px',
                  fontWeight: 500,
                  border: `1px solid ${active ? `rgba(${accent},0.6)` : inputBorder}`,
                  background: active ? `rgba(${accent},0.08)` : inputBg,
                  color: active ? `rgba(${accent},0.9)` : (isDark ? 'rgba(190,205,225,0.7)' : 'rgba(100,80,40,0.4)'),
                  transition: 'all 0.2s',
                  cursor: 'pointer',
                }}
              >
                {isMale ? '♂ 男' : '♀ 女'}
              </motion.button>
            );
          })}
        </div>
      </div>

      {/* ── 确认信息 Summary Chip ── */}
      <AnimatePresence>
        {showSummary && (
          <motion.div
            initial={{ opacity: 0, y: -8, height: 0, marginBottom: 0 }}
            animate={{ opacity: 1, y: 0, height: 'auto', marginBottom: 12 }}
            exit={{ opacity: 0, y: -8, height: 0, marginBottom: 0 }}
            transition={{ duration: 0.25, ease: 'easeOut' }}
          >
            <div style={{
              background: summaryBg,
              border: `1px solid ${summaryBorder}`,
              borderRadius: '12px',
              padding: '9px 14px',
              display: 'flex',
              alignItems: 'center',
              gap: '8px',
            }}>
              <span style={{ fontSize: '14px', color: summaryClr }}>✓</span>
              <span style={{ fontSize: '13px', color: summaryClr, letterSpacing: '0.03em', flex: 1 }}>
                {summaryText}
              </span>
            </div>
          </motion.div>
        )}
      </AnimatePresence>

      {/* ── 提交按钮 ── */}
      {!hideSubmit && <motion.button
        type="submit"
        disabled={loading}
        onClick={loading ? undefined : e => spawnRipple(e)}
        className={loading ? undefined : 'cta-breath'}
        whileHover={loading ? {} : { scale: 1.01 }}
        whileTap={loading ? {} : { scale: 0.98 }}
        style={{
          position: 'relative',
          overflow: 'hidden',
          width: '100%',
          padding: '14px',
          borderRadius: '16px',
          fontSize: '15px',
          fontWeight: 600,
          letterSpacing: '0.15em',
          border: 'none',
          cursor: loading ? 'not-allowed' : 'pointer',
          background: loading
            ? (isDark ? 'rgba(212,168,67,0.15)' : 'rgba(180,120,20,0.15)')
            : (isDark
              ? 'linear-gradient(135deg, rgba(180,130,40,0.9), rgba(240,200,80,0.9))'
              : 'linear-gradient(135deg, #9a6210, #c88020)'),
          color: loading ? (isDark ? 'rgba(212,168,67,0.4)' : 'rgba(120,80,10,0.4)') : (isDark ? '#08080a' : '#fff8e8'),
          boxShadow: loading ? 'none' : (isDark ? '0 4px 20px rgba(212,168,67,0.2)' : '0 4px 16px rgba(140,100,20,0.25)'),
          transition: 'all 0.2s',
        }}
      >
        {loading ? (
          <span style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: '8px' }}>
            {[0, 1, 2].map(i => (
              <motion.span key={i}
                animate={{ y: [0, -4, 0], opacity: [0.35, 1, 0.35] }}
                transition={{ repeat: Infinity, duration: 1.1, delay: i * 0.18, ease: 'easeInOut' }}
                style={{ display: 'inline-block', width: '5px', height: '5px', borderRadius: '50%', background: 'currentColor' }}
              />
            ))}
            <span style={{ marginLeft: '8px' }}>起盘中…</span>
          </span>
        ) : '立即起盘'}
      </motion.button>}
    </motion.form>
  );
}
