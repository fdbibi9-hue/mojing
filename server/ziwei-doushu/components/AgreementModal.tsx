'use client';
/**
 * AgreementModal — 首次进入主页面时的协议同意弹窗。
 * 服务条款 + 隐私政策同时展示，分两个区块，一起滚动阅读到底部后同意。
 * 同意后写入 localStorage（zwAgreedLegal），全站不再弹出。
 * 使用 mounted 模式避免 SSR hydration mismatch。
 */
import { useEffect, useRef, useState } from 'react';

const STORAGE_KEY = 'zwAgreedLegal';

const TERMS_CLAUSES = [
  { h: '一、服务定位与内容性质', t: '本平台定位为「中国传统文化（术数）研究与文化娱乐参考平台」，弘扬传统文化、破除迷信宿命。所有命理内容仅供文化研究与自我参考，所有 AI 生成内容均为娱乐性质的趣味参考，不具备预测效力，不构成任何医疗、投资、法律、心理咨询或人生重大决策建议；严禁以本平台名义从事「改运消灾」等迷信收费行为。' },
  { h: '二、AI 解读声明', t: 'AI 解读由第三方大语言模型基于您的命盘事实与本地知识库生成，属文化参考性质的辅助内容，不保证真实性、准确性或完整性，不应作为重大决策的唯一依据。本平台按《生成式人工智能服务管理暂行办法》及属地网信部门要求履行备案/安全评估等义务；具体备案状态以实际公示为准，未完成前不作已完成宣传。' },
  { h: '三、账号与付费', t: '排盘、本地解读、快速解读与完整解读均按积分计费，具体价格以积分面板和购买页面公示为准；积分可通过签到、邀请或购买获得。涉及有偿信息服务时，将按适用规定公示价格、服务内容、有效期与退款规则。' },
];

const PRIVACY_CLAUSES = [
  { h: '一、我们收集的信息', t: '命盘必要信息（姓名选填、出生年月日时、性别、出生地）；面相/手相照片（敏感个人信息，仅主动上传时收集）；如未来开通账号，可能涉及手机号；站内浏览与命盘历史记录（保存在您浏览器）；反馈信息。AI 解读时，命盘事实、问题与必要上下文会发送给第三方大模型；面相/手相照片仅发送给视觉 AI 服务商作当次识别，不发送姓名等非必要字段。' },
  { h: '二、面相手相照片的处理', t: '属敏感个人信息（生物识别），仅在您主动上传时收集，压缩后发第三方视觉 AI 当次识别，不长期保存原图、不用于训练、不向其他第三方共享。处理前须取得您的单独同意，可随时撤回。' },
  { h: '三、你的权利', t: '您有权查询、更正、删除自己的信息，撤回同意，以及注销账号。不满 14 周岁的未成年人个人信息属敏感信息，须监护人单独同意；本平台面向 18 岁以上用户。系统日志依《网络安全法》留存不少于 6 个月（当前实际约 180 天）；部分模型服务商可能位于境外，如涉及跨境传输将依法取得单独同意或开展安全评估。' },
];

export default function AgreementModal() {
  const [mounted, setMounted] = useState(false);
  const [agreed, setAgreed] = useState(false);
  const [read, setRead] = useState(false);
  const scrollRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    setMounted(true);
    try {
      if (localStorage.getItem(STORAGE_KEY) === '1') setAgreed(true);
    } catch { /* ignore */ }
  }, []);

  if (!mounted || agreed) return null;

  const onScroll = () => {
    const el = scrollRef.current;
    if (!el) return;
    if (el.scrollTop + el.clientHeight >= el.scrollHeight - 4) setRead(true);
  };

  const agree = () => {
    try { localStorage.setItem(STORAGE_KEY, '1'); } catch { /* ignore */ }
    setAgreed(true);
  };

  const renderClauses = (clauses: typeof TERMS_CLAUSES, startNum: number) =>
    clauses.map((c, i) => (
      <div key={i} style={{ marginBottom: 14 }}>
        <div style={{ fontWeight: 700, color: 'var(--ac)', marginBottom: 4, fontSize: 13.5, letterSpacing: '0.03em' }}>
          {startNum + i}. {c.h}
        </div>
        <div style={{ fontSize: 13, lineHeight: 1.85, color: 'var(--tx-2)' }}>{c.t}</div>
      </div>
    ));

  return (
    <div
      style={{
        position: 'fixed', inset: 0, zIndex: 10000,
        background: 'rgba(8,12,24,0.72)', backdropFilter: 'blur(3px)',
        display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 20,
      }}
      role="dialog"
      aria-modal="true"
      aria-label="服务条款与隐私政策"
    >
      <div
        style={{
          width: 'min(640px, 100%)', maxHeight: '86vh', display: 'flex', flexDirection: 'column',
          background: 'var(--bg-1)', border: '1px solid var(--bdr-med)', borderRadius: 18,
          boxShadow: '0 24px 80px rgba(0,0,0,0.4)', overflow: 'hidden',
        }}
      >
        {/* 头部 */}
        <div className="flex items-center gap-4 px-6 py-5" style={{ borderBottom: '1px solid var(--bdr)' }}>
          <div
            style={{
              width: 40, height: 40, borderRadius: '50%', flexShrink: 0,
              display: 'flex', alignItems: 'center', justifyContent: 'center',
              background: 'var(--ac-bg)', border: '1px solid var(--ac-bdr)',
              color: 'var(--ac)', fontSize: 18,
            }}
          >
            ✦
          </div>
          <div>
            <div style={{ fontSize: 17, fontWeight: 700, letterSpacing: '0.1em', color: 'var(--tx-0)' }}>
          使用前请阅读并同意
        </div>
            <div style={{ fontSize: 12, color: 'var(--tx-3)', marginTop: 4 }}>
          服务条款 · 隐私政策（请滚动阅读全文）
        </div>
          </div>
        </div>

        {/* 可滚动正文 */}
        <div
          ref={scrollRef}
          onScroll={onScroll}
          style={{
            overflowY: 'auto', padding: '18px 24px', flex: 1, minHeight: 0,
          }}
        >
          {/* 服务条款 */}
          <div style={{ fontSize: 15, fontWeight: 700, color: 'var(--ac)', marginBottom: 10, letterSpacing: '0.06em' }}>
            服务条款
          </div>
          {renderClauses(TERMS_CLAUSES, 1)}

          {/* 分隔线 */}
          <div style={{ height: 1, background: 'var(--bdr)', margin: '16px 0' }} />

          {/* 隐私政策 */}
          <div style={{ fontSize: 15, fontWeight: 700, color: 'var(--ac)', marginBottom: 10, letterSpacing: '0.06em' }}>
            隐私政策
          </div>
          {renderClauses(PRIVACY_CLAUSES, 1)}

          {/* 底部链接 */}
          <div style={{ fontSize: 12, color: 'var(--tx-3)', paddingTop: 12, borderTop: '1px solid var(--bdr)', marginTop: 4 }}>
          完整文本：
          <a href="/terms" target="_blank" rel="noopener noreferrer" style={{ color: 'var(--ac)', marginRight: 16 }}>《服务条款》</a>
          <a href="/privacy" target="_blank" rel="noopener noreferrer" style={{ color: 'var(--ac)' }}>《隐私政策》</a>
        </div>
        </div>

        {/* 底部 */}
        <div className="flex items-center justify-between gap-4 px-6 py-5" style={{ borderTop: '1px solid var(--bdr)' }}>
          <span style={{ fontSize: 12, color: read ? 'rgb(30,150,85)' : 'var(--tx-3)', fontWeight: 500 }}>
            {read ? '✓ 已阅读完全文' : '请滚动阅读完全文后同意'}
          </span>
          <button
            type="button"
            onClick={agree}
            disabled={!read}
            style={{
              padding: '11px 32px', borderRadius: 999, border: 'none',
              cursor: read ? 'pointer' : 'not-allowed',
              background: read ? 'var(--ac)' : 'var(--bg-2)',
              color: read ? '#fff' : 'var(--tx-3)',
              fontSize: 13.5, fontWeight: 600, letterSpacing: '0.12em',
              opacity: read ? 1 : 0.55, transition: 'all 0.2s ease',
            }}
          >
            同意并继续
          </button>
        </div>
      </div>
    </div>
  );
}
