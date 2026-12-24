import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "二级术数 · 六爻 / 梅花 / 奇门 / 六壬 / 塔罗 / 黄历",
  description: "六爻、梅花易数、奇门遁甲、大六壬、小六壬、塔罗、雷诺曼、黄历择日、八宅飞星、五运六气、西洋占星、周公解梦、MBTI，在线起盘并由 AI 解读。",
};

export default function ShushuLayout({ children }: { children: React.ReactNode }) {
  return children;
}
