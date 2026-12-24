'use client';

/**
 * TimePicker — Uiverse Editorial Ink 风格时间选择。
 * 两个 InkSelect 组成「时 : 分」，附「此刻」快捷填入与真太阳时预览位。
 */
import InkSelect, { type InkOption } from './InkSelect';

const HOURS: InkOption[] = Array.from({ length: 24 }, (_, i) => ({
  value: String(i),
  label: `${String(i).padStart(2, '0')}时`,
  hint: i === 0 ? '晚子时' : i === 23 ? '晚子时' : '',
}));
const MINUTES: InkOption[] = Array.from({ length: 60 }, (_, i) => ({
  value: String(i),
  label: `${String(i).padStart(2, '0')}分`,
}));

interface TimePickerProps {
  hour: string;
  minute: string;
  onChange: (hour: string, minute: string) => void;
  children?: React.ReactNode;
}

export default function TimePicker({ hour, minute, onChange, children }: TimePickerProps) {
  const setNow = () => {
    const n = new Date();
    onChange(String(n.getHours()), String(n.getMinutes()));
  };

  return (
    <div className="ui-time">
      <div className="ui-time__row">
        <InkSelect
          value={hour}
          onChange={h => onChange(h, minute)}
          options={HOURS}
          ariaLabel="出生小时"
          placeholder="时"
        />
        <span className="ui-time__colon" aria-hidden>:</span>
        <InkSelect
          value={minute}
          onChange={m => onChange(hour, m)}
          options={MINUTES}
          ariaLabel="出生分钟"
          placeholder="分"
        />
        <button type="button" className="ui-time__now" onClick={setNow}>此刻</button>
      </div>
      {children}
    </div>
  );
}
