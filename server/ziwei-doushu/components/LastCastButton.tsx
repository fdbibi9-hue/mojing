'use client';
import { timeAgo } from '@/lib/ziwei/history';

/** 主盘表单页的“继续上次排盘”卡片：名字、生日、时间、地点分两行，手机上不再挤成一条。 */
export default function LastCastButton({
  label, ts, onClick,
}: {
  label: string;
  ts?: number;
  onClick: () => void;
}) {
  return (
    <button type="button" onClick={onClick} className="last-cast-card">
      <span className="last-cast-card__main">
        <span className="last-cast-card__kicker">继续上次排盘</span>
        <span className="last-cast-card__label">{label}</span>
      </span>
      <span className="last-cast-card__side">
        {ts ? <span className="last-cast-card__time">{timeAgo(ts)}</span> : null}
        <span aria-hidden className="last-cast-card__arrow">→</span>
      </span>
    </button>
  );
}
