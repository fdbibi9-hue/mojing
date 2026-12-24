'use client';

import { useEffect } from 'react';
import { useRouter } from 'next/navigation';
import Link from 'next/link';

/** 旧入口保留兼容：知识库只有一个去处 /knowledge。 */
export default function KnowledgeBasesRedirect() {
  const router = useRouter();
  useEffect(() => { router.replace('/knowledge'); }, [router]);
  return (
    <div className="atl-page" style={{ minHeight: '100vh', display: 'grid', placeItems: 'center' }}>
      <Link href="/knowledge" className="atl-btn atl-btn--ink">知识库已合并，进入资料总目 →</Link>
    </div>
  );
}
