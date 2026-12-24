import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "子平八字 · 四柱 / 十神 / 真太阳时 / 大运流年",
  description: "四柱、十神、藏干、纳音、真太阳时、旺衰、刑冲合害、神煞与大运流年，代码排盘后由 AI 解读。",
};

export default function BaziLayout({ children }: { children: React.ReactNode }) {
  return children;
}
