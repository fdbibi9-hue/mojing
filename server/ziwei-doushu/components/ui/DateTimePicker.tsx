'use client';

/**
 * DateTimePicker — Uiverse Editorial Ink 风格日期时间选择。
 * 用于二级术数起局时间；5 个 InkSelect 组成「年-月-日 时:分」。
 */
import InkSelect, { type InkOption } from './InkSelect';

const pad = (n: number) => String(n).padStart(2, '0');

function parseValue(value: string) {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/.exec(value || '');
  // 没有值时用固定占位，避免 SSR 与客户端各自取 new Date() 造成水合文本不一致。
  return {
    year: m ? m[1] : '2000',
    month: m ? m[2] : '01',
    day: m ? m[3] : '01',
    hour: m ? m[4] : '00',
    minute: m ? m[5] : '00',
  };
}

const yearNow = new Date().getFullYear();
const YEARS: InkOption[] = Array.from({ length: 201 }, (_, i) => {
  const y = yearNow - 120 + i;
  return { value: String(y), label: `${y}年` };
});
const MONTHS: InkOption[] = Array.from({ length: 12 }, (_, i) => ({ value: pad(i + 1), label: `${i + 1}月` }));
const HOURS: InkOption[] = Array.from({ length: 24 }, (_, i) => ({ value: pad(i), label: `${pad(i)}时` }));
const MINUTES: InkOption[] = Array.from({ length: 60 }, (_, i) => ({ value: pad(i), label: `${pad(i)}分` }));

export default function DateTimePicker({ value, onChange }: { value: string; onChange: (value: string) => void }) {
  const p = parseValue(value);
  const maxDay = new Date(Number(p.year), Number(p.month), 0).getDate();
  const days: InkOption[] = Array.from({ length: maxDay }, (_, i) => ({ value: pad(i + 1), label: `${i + 1}日` }));
  const set = (key: keyof typeof p, v: string) => {
    const next = { ...p, [key]: v };
    // 换年/月时把“31 日”收敛到当月最后一天，避免 2 月 31 日这类非法日期
    if (key === 'year' || key === 'month') {
      const nextMax = new Date(Number(next.year), Number(next.month), 0).getDate();
      next.day = pad(Math.min(Number(next.day), nextMax));
    }
    onChange(`${next.year}-${next.month}-${next.day}T${next.hour}:${next.minute}`);
  };
  const setNow = () => {
    const n = new Date();
    onChange(`${n.getFullYear()}-${pad(n.getMonth() + 1)}-${pad(n.getDate())}T${pad(n.getHours())}:${pad(n.getMinutes())}`);
  };
  return (
    <div className="ui-datetime">
      <div className="ui-datetime__date">
        <InkSelect value={p.year} onChange={v => set('year', v)} options={YEARS} ariaLabel="起局年份" placeholder="年" menuMaxHeight={240} />
        <InkSelect value={p.month} onChange={v => set('month', v)} options={MONTHS} ariaLabel="起局月份" placeholder="月" />
        <InkSelect value={p.day} onChange={v => set('day', v)} options={days} ariaLabel="起局日期" placeholder="日" />
      </div>
      <div className="ui-datetime__time">
        <InkSelect value={p.hour} onChange={v => set('hour', v)} options={HOURS} ariaLabel="起局小时" placeholder="时" />
        <span className="ui-time__colon" aria-hidden>:</span>
        <InkSelect value={p.minute} onChange={v => set('minute', v)} options={MINUTES} ariaLabel="起局分钟" placeholder="分" />
        <button type="button" className="ui-time__now" onClick={setNow}>此刻</button>
      </div>
    </div>
  );
}
