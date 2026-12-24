import V4Viewer from './V4Viewer';

export const metadata = {
  title: '数据参考 · 全文查阅 · 紫微斗数',
  description:
    '紫微斗数数据参考（674,976 张命盘 × 13 维，8,774,688 段解读）在线查阅：按出生日期、时辰、性别检索命格总览、性格、感情、事业、财运、健康等 13 维原文。',
};

export default function V4Page() {
  return <V4Viewer />;
}
