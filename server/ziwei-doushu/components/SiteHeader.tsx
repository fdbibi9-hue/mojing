'use client';
/**
 * SiteHeader — 全站统一顶栏：悬浮玻璃胶囊 + 页面标签。
 * 目录改为东玄/西玄 · 命/相/卜，知识库与「我的」进入底部主导航。
 */
import { useState } from 'react';
import AccountButton from './AccountButton';
import Link from 'next/link';
import CatalogDrawer from './CatalogDrawer';

function SiteHeader({ label, current }: { label: string; current?: string }) {
  const [open, setOpen] = useState(false);
  return (
    <>
      <div className="imp-subnav-spacer" aria-hidden />
      <div className="imp-subnav-wrap">
        <header className="imp-nav liquid-glass imp-subnav">
          <div className="imp-nav__left">
            <NavToggle onClick={() => setOpen(true)} />
            <Link href="/" className="imp-brand" aria-label="返回墨荆首页">
              <span className="imp-brand__seal">术</span>
              <span className="imp-brand__word">
                墨荆
                <small>SHUSHU STUDIO</small>
              </span>
            </Link>
          </div>
          <div className="imp-subnav__label">{label}</div>
          <div className="imp-nav__right">
            <AccountButton compact />
          </div>
        </header>
      </div>
      {open && <CatalogDrawer current={current} onClose={() => setOpen(false)} />}
    </>
  );
}

export default SiteHeader;

/** 固定导航栏用的目录入口按钮：可被任何页面单独复用 */
export function NavToggle({ onClick }: { onClick: () => void }) {
  return (
    <button type="button" className="zsnav-toggle" onClick={onClick}
      aria-label="打开术数目录" title="东玄 / 西玄 · 命 / 相 / 卜">
      <span style={{ fontSize: 14, lineHeight: 1 }}>☰</span><span className="hidden sm:inline"> 术数目录</span>
    </button>
  );
}

/** 抽屉本体：主页/内页共用 */
export function NavDrawerPanel({ current, onClose }: { current?: string; onClose: () => void }) {
  return <CatalogDrawer current={current} onClose={onClose} />;
}
