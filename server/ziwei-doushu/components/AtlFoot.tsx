import Link from 'next/link';

/** 内页页脚：和首页同一条蓝宝石—冰纸语言，给短页面一个收束。 */
export default function AtlFoot() {
  return (
    <footer className="atl-subfoot">
      <div className="atl-subfoot__brand">
        <b>墨荆</b>
        <span>MOJING STUDIO · MOON LEDGER 16 · V1.0.18</span>
      </div>
      <div className="atl-subfoot__links">
        <Link href="/terms">服务条款</Link>
        <Link href="/privacy">隐私政策</Link>
        <a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener noreferrer">工信部备案查询</a>
      </div>
      <p>盘由本地算法计算，AI 生成内容仅供传统文化研究与娱乐参考，不具预测效力，不构成医疗、投资、法律或重大决策建议。</p>
    </footer>
  );
}
