import type { Metadata } from "next";

export const metadata: Metadata = {
  title: "吠陀占星 · 上升 / 27 宿 / Vimshottari 大运",
  description: "Swiss Ephemeris 真星历，True Chitra 岁差，上升、九曜、27 宿、D10 与 Vimshottari 大运，AI 解读。",
};

export default function VedicLayout({ children }: { children: React.ReactNode }) {
  return children;
}
