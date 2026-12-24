import type { MetadataRoute } from 'next';

export const dynamic = 'force-static';

const SITE = process.env.NEXT_PUBLIC_SITE_URL || 'https://shushu.cyou';

export default function sitemap(): MetadataRoute.Sitemap {
  const now = new Date();
  const paths: { p: string; priority: number }[] = [
    { p: '/', priority: 1 },
    { p: '/chart', priority: 0.9 },
    { p: '/bazi', priority: 0.9 },
    { p: '/vedic', priority: 0.9 },
    { p: '/qizheng', priority: 0.9 },
    { p: '/buqua', priority: 0.85 },
    { p: '/heming', priority: 0.7 },
    { p: '/catalog', priority: 0.7 },
    { p: '/knowledge', priority: 0.7 },
    { p: '/knowledge-datasets', priority: 0.6 },
    { p: '/library', priority: 0.6 },
    { p: '/v4', priority: 0.6 },
    { p: '/nihai', priority: 0.6 },
    { p: '/terms', priority: 0.3 },
    { p: '/privacy', priority: 0.3 },
  ];
  return paths.map(({ p, priority }) => ({
    url: `${SITE}${p}`,
    lastModified: now,
    changeFrequency: 'weekly' as const,
    priority,
  }));
}
