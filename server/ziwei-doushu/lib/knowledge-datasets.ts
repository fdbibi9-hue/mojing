/**
 * 术数专题资料 — 知识库里的五套结构化资料。
 *
 * 只描述“有哪些资料、对应哪个入口”，不把正文塞进客户端核心包。
 * 正文由主服务器 /api/knowledge/dataset 受控读取，离线壳再从资料包
 * /datasets/shushu/*.json 兜底，数据节点不直接对公网暴露。
 */

export type DatasetId = 'bazi' | 'meihua' | 'huangji' | 'tarot' | 'face';

export interface DatasetMeta {
  id: DatasetId;
  name: string;
  en: string;
  icon: string;
  source: string;
  desc: string;
  tags: string[];
  /** 对应排盘/解读页，方便从资料回到实盘 */
  route: string;
  routeLabel: string;
}

export const DATASET_SETS: DatasetMeta[] = [
  {
    id: 'bazi',
    name: '八字古籍资料',
    en: 'BAZI TEXTS',
    icon: '八',
    source: '《子平真诠》《玉照定真经》《三命通会》',
    desc: '子平总纲、古籍原文与白话译文，按章节与页码收录，可用于对照四柱盘。',
    tags: ['东玄 · 命', '古籍原文', '白话译文'],
    route: '/bazi',
    routeLabel: '去排八字',
  },
  {
    id: 'meihua',
    name: '梅花易数资料',
    en: 'MEI HUA TEXTS',
    icon: '梅',
    source: '《梅花易数白话解》',
    desc: '体用总纲与六十四卦、起卦、断卦原文，适合配合时间/数字起卦查阅。',
    tags: ['东玄 · 卜', '体用', '白话解'],
    route: '/meihua',
    routeLabel: '去起梅花卦',
  },
  {
    id: 'huangji',
    name: '皇极经世资料',
    en: 'HUANG JI TEXTS',
    icon: '皇',
    source: '《皇极经世通变（易通变）》',
    desc: '元会运世与易通变原文，按卷次与图表排列；宏观时间框架，不硬套个人小事。',
    tags: ['东玄 · 命', '元会运世', '易通变'],
    route: '/huangji',
    routeLabel: '去看皇极',
  },
  {
    id: 'tarot',
    name: '塔罗牌义资料',
    en: 'TAROT TEXTS',
    icon: '塔',
    source: '《塔罗葵花宝典》',
    desc: '78 张牌逐张牌面、正逆位与牌义推演，另收塔罗基础章节。',
    tags: ['西玄 · 卜', '78 张', '牌义'],
    route: '/tarot',
    routeLabel: '去抽塔罗',
  },
  {
    id: 'face',
    name: '面相手相资料',
    en: 'PHYSIOGNOMY TEXTS',
    icon: '相',
    source: '《麻衣神相》《紫微面相学》《面相手相宝典》《面相过三关》',
    desc: '三停五官、十二宫、手相三大主线与气色骨相，原文与相术通则合编。',
    tags: ['东玄 · 相', '面相', '手相'],
    route: '/xiangtu',
    routeLabel: '去看相',
  },
];

export function getDatasetMeta(id: string | null | undefined): DatasetMeta | undefined {
  return DATASET_SETS.find((item) => item.id === id);
}

export function isDatasetId(id: string): id is DatasetId {
  return DATASET_SETS.some((item) => item.id === id);
}
