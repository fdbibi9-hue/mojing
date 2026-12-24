import type { Metadata } from 'next';
import './globals.css';
import { ThemeProvider } from '@/components/ThemeProvider';
import AuthProvider from '@/components/AuthProvider';
import OfflineBridge from '@/components/OfflineBridge';
import PageTransition from '@/components/PageTransition';
import MusicPlayer from '@/components/MusicPlayer';
import PwaRegister from '@/components/PwaRegister';
import DesktopUpdater from '@/components/DesktopUpdater';
import AndroidUpdater from '@/components/AndroidUpdater';
import BottomNav from '@/components/BottomNav';
import V5Opening from '@/components/V5Opening';
import WebHotUpdate from '@/components/WebHotUpdate';
import DeviceOptimizer from '@/components/DeviceOptimizer';
import { SITE_URL } from '@/lib/site';

export const metadata: Metadata = {
  title: '墨荆 · 东方术数研究台 · 月衡档案',
  description: '三盘立命，各有其位：紫微斗数、子平八字、吠陀占星；七政四余别参，不列入主盘排序。盘由本地引擎计算，资料由主库校验，解读由多模型协同完成。',
  keywords: '传统文化, 术数研究, 历法算法, 文化知识库, 趣味性格参考, 娱乐',
  metadataBase: new URL(SITE_URL),
  alternates: {
    canonical: '/',
  },
  openGraph: {
    title: '墨荆 · 传统文化研究与算法演示',
    description: '传统术数文化的算法演示与知识库，AI 生成娱乐性趣味解读，仅供参考。',
    url: SITE_URL,
    siteName: '墨荆',
    locale: 'zh_CN',
    type: 'website',
  },
  // 站长平台验证（拿到 verification code 后填入对应字段，重新部署即可）
  verification: {
    // Google Search Console: 在 https://search.google.com/search-console 添加站点后获取
    google: process.env.NEXT_PUBLIC_GOOGLE_VERIFICATION || undefined,
    // Bing Webmaster Tools: 在 https://www.bing.com/webmasters 添加站点后获取
    other: {
      'msvalidate.01': process.env.NEXT_PUBLIC_BING_VERIFICATION || '808FFC6023A2C359B375DD860FEDA856',
      // 百度站长（等执照下来后）
      'baidu-site-verification': process.env.NEXT_PUBLIC_BAIDU_VERIFICATION || '',
      // 360 站长（等执照下来后）
      '360-site-verification': process.env.NEXT_PUBLIC_360_VERIFICATION || '',
    },
  },
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="zh-CN" suppressHydrationWarning data-scroll-behavior="smooth" data-theme="dark" data-ui="concrete">
      <head>
        <script dangerouslySetInnerHTML={{ __html: `window.__ZW_INIT_SEARCH__=location.search;` }} />
        <script dangerouslySetInnerHTML={{ __html: `(function(){try{var K='zwOfflineMode';var off=/[?&]offline=1/.test(location.search)||location.hostname==='appassets.local'||location.hostname==='appassets.androidplatform.net'||localStorage.getItem(K)==='1';if(!off)return;try{localStorage.setItem(K,'1');}catch(e0){}window.__ZW_OFFLINE__=true;var base=window.__ZW_API_BASE__||'${process.env.NEXT_PUBLIC_API_BASE || 'https://shushu.cyou'}';var of=window.fetch;window.fetch=function(input,init){try{var u=typeof input==='string'?input:(input&&input.url)||'';if(u.indexOf('/api/')===0){var full=base+u;if(typeof input==='string'){input=full;}else if(typeof Request!=='undefined'&&input instanceof Request){try{input=new Request(full,input);}catch(e2){input=full;}}}}catch(e1){}return of.call(this,input,init);};}catch(e){}})();` }} />
        <script dangerouslySetInnerHTML={{ __html: `(function(){try{var d=document.documentElement;var t=localStorage.getItem('ziwei-theme');if(t==='light'||t==='dark')d.setAttribute('data-theme',t);else d.setAttribute('data-theme','dark');var shell=false;if(/[?&]shell=desktop/.test(location.search)){shell=true;try{localStorage.setItem('zwShell','desktop');}catch(e2){}}else{try{shell=localStorage.getItem('zwShell')==='desktop';}catch(e3){}}if(shell)d.setAttribute('data-shell','desktop');var p=null;try{p=JSON.parse(localStorage.getItem('zwDeviceProfileV3'));}catch(e4){}var o='auto';try{o=localStorage.getItem('zwPerfOverride')||'auto';}catch(e5){}var autoTier=(p&&p.tier)?p.tier:'';var tier=(o==='ultralow'||o==='minimal'||o==='low'||o==='mid'||o==='high'||o==='ultra'||o==='extreme')?o:autoTier;if(tier)d.setAttribute('data-perf',tier);
     var fo='auto';try{fo=localStorage.getItem('zwFpsOverride')||'auto';}catch(e6){}
     var fps='';if(fo==='30'||fo==='60'||fo==='120'||fo==='0'){fps=fo;}else if(p&&p.tier){fps=(p.tier==='low'||p.tier==='minimal'||p.tier==='ultralow')?'30':'60';}
     if(fps!=='')d.setAttribute('data-fps',fps);if(p&&p.kind)d.setAttribute('data-device',p.kind);if(p&&p.osFamily)d.setAttribute('data-os',String(p.osFamily).toLowerCase());
     if(p&&p.soc)d.setAttribute('data-soc',p.soc);if(p&&p.socFx)d.setAttribute('data-soc-fx',p.socFx);if(p&&p.soc)d.setAttribute('data-soc-blur',p.soc==='snapdragon'?'1':'0');
     if(p&&p.soc){var fxp={kirin:'0.5',dimensity:'0.7',snapdragon:'1'}[p.soc]||'0.75';d.style.setProperty('--soc-star-scale',fxp);}
     var sw=Math.round(window.innerWidth||390),sh=Math.round(window.innerHeight||844);
     var sm=sw<360?'compact':sw<430?'standard':sw<600?'large':sw<1024?'tablet':'desktop';
     d.setAttribute('data-screen',sm);d.setAttribute('data-orientation',sh>=sw?'portrait':'landscape');
     d.style.setProperty('--screen-w',sw+'px');d.style.setProperty('--screen-h',sh+'px');d.style.setProperty('--screen-vw',(sw/100).toFixed(2)+'px');}catch(e){}})();` }} />
      <link rel="preload" href="/fonts/ZWSansSC.woff2" as="font" type="font/woff2" crossOrigin="anonymous" /><link rel="preload" href="/fonts/ZWWenKai-Regular.woff2" as="font" type="font/woff2" crossOrigin="anonymous" /><link rel="stylesheet" href="/ink-design.css?v=20261209a" /><script src="/offline-bridge.js?v=4.2.6"></script><script src="/desktop-hot-update.js?v=1.0.0.0-hot2" defer></script><link rel="stylesheet" href="/v3-edition.css?v=1.0.0.0" /><link rel="stylesheet" href="/impeccable-edition.css?v=1.0.0.0" /><link rel="stylesheet" href="/v5-ocean.css?v=1.0.0.0" /><link rel="stylesheet" href="/v6-atelier.css?v=1.0.0.0" /><link rel="stylesheet" href="/v8-moon.css?v=1.0.0.0-hot2" /><link rel="stylesheet" href="/v9-inkgold.css?v=1.0.0.0-hot2" /><link rel="manifest" href="/manifest.json" /><link rel="stylesheet" href="/v10-inkgold-global.css?v=1.0.0.3" /><link rel="stylesheet" href="/v11-inkgold-95.css?v=1.0.0" /><link rel="stylesheet" href="/liquid-glass-inkgold.css?v=1.0.0" /><link rel="stylesheet" href="/v12-inkgold-100.css?v=1.0.4f" /><link rel="stylesheet" href="/v13-color-guard.css?v=1.0.4h" /><link rel="stylesheet" href="/v13-kline.css?v=1.0.7" /><script src="/v13-color-guard.js?v=1.0.4f" defer></script><script src="/v13-kline.js?v=1.0.6" defer></script><link rel="stylesheet" href="/legacy-compat.css?v=1.0.17" /><link rel="stylesheet" href="/auth-inkgold-fix.css?v=1.0.17" /><link rel="stylesheet" href="/v14-inkgold-force.css?v=1.0.17" /><script src="/legacy-boot.js?v=1.0.17"></script><link rel="stylesheet" href="/v16-editorial-ink.css?v=1.7.6" /></head>
      <body className="min-h-screen">
        <V5Opening />
        <ThemeProvider>
          <OfflineBridge />
          <AuthProvider>
            <DeviceOptimizer />
            <PageTransition>
              {children}
            </PageTransition>
            <BottomNav />
          <WebHotUpdate />
          <MusicPlayer />
          <PwaRegister />
          <DesktopUpdater />
            <AndroidUpdater />
          </AuthProvider>
        </ThemeProvider>
      </body>
    </html>
  );
}
