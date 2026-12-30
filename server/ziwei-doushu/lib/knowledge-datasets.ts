/**
 * 术数专题资料目录。正文与目录优先从数据节点 manifest/json 热读。
 */
export type DatasetCategory = '西玄' | '东玄' | '通用';
export type DatasetId = string;
export interface DatasetMeta {
  id: string; name: string; en: string; category: DatasetCategory; icon: string;
  source: string; desc: string; tags: string[]; chunkCount: number; route: string; routeLabel: string;
}
export const DATASET_SETS: DatasetMeta[] = [
  {
    "name": "塔罗 78 牌与经典牌阵",
    "en": "TAROT",
    "category": "西玄",
    "icon": "塔",
    "route": "/tarot",
    "routeLabel": "去抽塔罗",
    "source": "塔罗史料与牌义整理",
    "desc": "先看白话导读，再查 78 张牌与常用牌阵。",
    "id": "tarot",
    "tags": [
      "西玄"
    ],
    "chunkCount": 126
  },
  {
    "name": "古典与现代西洋占星",
    "en": "WESTERN ASTROLOGY",
    "category": "西玄",
    "icon": "星",
    "route": "/astrology",
    "routeLabel": "去排占星盘",
    "source": "西洋占星文献整理",
    "desc": "星座、行星、宫位与推运的白话速查。",
    "id": "western_astro",
    "tags": [
      "西玄"
    ],
    "chunkCount": 56
  },
  {
    "name": "雷诺曼 36 牌全解",
    "en": "LENORMAND",
    "category": "西玄",
    "icon": "雷",
    "route": "/lenormand",
    "routeLabel": "去抽雷诺曼",
    "source": "雷诺曼文献整理",
    "desc": "36 张牌逐张说明与两张连读法。",
    "id": "lenormand",
    "tags": [
      "西玄"
    ],
    "chunkCount": 51
  },
  {
    "name": "北欧卢恩 24 符文",
    "en": "RUNES",
    "category": "西玄",
    "icon": "符",
    "route": "/runes",
    "routeLabel": "去抽卢恩",
    "source": "古弗萨克文献整理",
    "desc": "24 符文逐枚说明，含无逆位提示。",
    "id": "runes",
    "tags": [
      "西玄"
    ],
    "chunkCount": 35
  },
  {
    "name": "生命灵数与数字周期",
    "en": "NUMEROLOGY",
    "category": "西玄",
    "icon": "数",
    "route": "/numerology",
    "routeLabel": "去算灵数",
    "source": "数字命理文献整理",
    "desc": "生命路径数与流年节奏白话说明。",
    "id": "numerology",
    "tags": [
      "西玄"
    ],
    "chunkCount": 24
  },
  {
    "name": "占星骰子三维速断",
    "en": "ASTRO DICE",
    "category": "西玄",
    "icon": "骰",
    "route": "/astro_dice",
    "routeLabel": "去掷占星骰",
    "source": "占星骰子实务整理",
    "desc": "行星×星座×宫位一句话速断。",
    "id": "astro_dice",
    "tags": [
      "西玄"
    ],
    "chunkCount": 12
  },
  {
    "name": "卡巴拉生命之树",
    "en": "KABBALAH",
    "category": "西玄",
    "icon": "树",
    "route": "/tarot",
    "routeLabel": "去抽塔罗",
    "source": "生命之树文献整理",
    "desc": "十个站点从上到下看愿景到落地。",
    "id": "kabbalah",
    "tags": [
      "西玄"
    ],
    "chunkCount": 18
  },
  {
    "name": "西方地占术十六卦",
    "en": "GEOMANCY",
    "category": "西玄",
    "icon": "地",
    "route": "/astrology",
    "routeLabel": "去排占星盘",
    "source": "地占术文献整理",
    "desc": "16 图案与最终结论怎么读。",
    "id": "geomancy",
    "tags": [
      "西玄"
    ],
    "chunkCount": 22
  },
  {
    "name": "人类图入门",
    "en": "HUMAN DESIGN",
    "category": "西玄",
    "icon": "图",
    "route": "/astrology",
    "routeLabel": "去排占星盘",
    "source": "人类图公开文献整理",
    "desc": "类型、策略、内在权威先学会。",
    "id": "human_design",
    "tags": [
      "西玄"
    ],
    "chunkCount": 16
  },
  {
    "name": "印度吠陀占星",
    "en": "VEDIC",
    "category": "西玄",
    "icon": "印",
    "route": "/vedic",
    "routeLabel": "去排吠陀盘",
    "source": "吠陀占星文献整理",
    "desc": "上升、月亮星宿与大运阶段。",
    "id": "vedic_astro",
    "tags": [
      "西玄"
    ],
    "chunkCount": 8
  },
  {
    "name": "凯尔特欧甘树文",
    "en": "OGHAM",
    "category": "西玄",
    "icon": "木",
    "route": "/runes",
    "routeLabel": "去抽符文",
    "source": "欧甘文献整理",
    "desc": "树文木签含义与三支看法。",
    "id": "ogham",
    "tags": [
      "西玄"
    ],
    "chunkCount": 8
  },
  {
    "name": "玛雅卓尔金历",
    "en": "TZOLKIN",
    "category": "西玄",
    "icon": "玛",
    "route": "/numerology",
    "routeLabel": "去算灵数",
    "source": "卓尔金历文献整理",
    "desc": "13 节奏 × 20 图腾的日子历。",
    "id": "mayan_tzolkin",
    "tags": [
      "西玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "天使数字",
    "en": "ANGEL NUMBERS",
    "category": "西玄",
    "icon": "使",
    "route": "/numerology",
    "routeLabel": "去算灵数",
    "source": "数字共时性整理",
    "desc": "111 到 999 白话行动提示。",
    "id": "angel_numbers",
    "tags": [
      "西玄"
    ],
    "chunkCount": 15
  },
  {
    "name": "灵摆占卜",
    "en": "PENDULUM",
    "category": "西玄",
    "icon": "摆",
    "route": "/tarot",
    "routeLabel": "去抽塔罗",
    "source": "探测术文献整理",
    "desc": "校准与是非提问规范。",
    "id": "pendulum",
    "tags": [
      "西玄"
    ],
    "chunkCount": 6
  },
  {
    "name": "水晶与脉轮",
    "en": "CRYSTALS",
    "category": "西玄",
    "icon": "晶",
    "route": "/astrology",
    "routeLabel": "去排占星盘",
    "source": "水晶文化整理",
    "desc": "七个情绪区域与常见水晶白话对应。",
    "id": "crystal_healing",
    "tags": [
      "西玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "茶叶咖啡渣占卜",
    "en": "TASSEOGRAPHY",
    "category": "西玄",
    "icon": "茶",
    "route": "/tarot",
    "routeLabel": "去抽塔罗",
    "source": "杯象传统整理",
    "desc": "杯区远近与常见图案说明。",
    "id": "tasseography",
    "tags": [
      "西玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "易经西传与共时性",
    "en": "I CHING WEST",
    "category": "西玄",
    "icon": "易",
    "route": "/liuyao",
    "routeLabel": "去起卦",
    "source": "卫礼贤与荣格文献整理",
    "desc": "三枚硬币摇卦的西方读法。",
    "id": "iching_west",
    "tags": [
      "西玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "紫微斗数",
    "en": "ZIWEI",
    "category": "东玄",
    "icon": "紫",
    "route": "/",
    "routeLabel": "去排紫微",
    "source": "紫微文献整理",
    "desc": "十二宫与十四主星、四化白话入门。",
    "id": "ziwei",
    "tags": [
      "东玄"
    ],
    "chunkCount": 38
  },
  {
    "name": "八字命理",
    "en": "BAZI",
    "category": "东玄",
    "icon": "八",
    "route": "/bazi",
    "routeLabel": "去排八字",
    "source": "子平古籍与导读",
    "desc": "日主、十神、大运流年白话 + 原典。",
    "id": "bazi",
    "tags": [
      "东玄"
    ],
    "chunkCount": 563
  },
  {
    "name": "奇门遁甲",
    "en": "QIMEN",
    "category": "东玄",
    "icon": "奇",
    "route": "/qimen",
    "routeLabel": "去起奇门局",
    "source": "奇门文献整理",
    "desc": "九宫、三奇六仪、八门白话与断局步骤。",
    "id": "qimen",
    "tags": [
      "东玄"
    ],
    "chunkCount": 14
  },
  {
    "name": "大六壬",
    "en": "DA LIU REN",
    "category": "东玄",
    "icon": "壬",
    "route": "/qimen",
    "routeLabel": "去起奇门局",
    "source": "大六壬文献整理",
    "desc": "四课三传与十二天将白话。",
    "id": "daliuren",
    "tags": [
      "东玄"
    ],
    "chunkCount": 8
  },
  {
    "name": "太乙神数入门",
    "en": "TAIYI",
    "category": "东玄",
    "icon": "乙",
    "route": "/qimen",
    "routeLabel": "去起奇门局",
    "source": "太乙文献整理",
    "desc": "三式观天：九宫与大势看法。",
    "id": "taiyi",
    "tags": [
      "东玄"
    ],
    "chunkCount": 8
  },
  {
    "name": "六爻纳甲",
    "en": "LIUYAO",
    "category": "东玄",
    "icon": "爻",
    "route": "/liuyao",
    "routeLabel": "去起六爻卦",
    "source": "六爻文献整理",
    "desc": "用神、动爻、应期白话。",
    "id": "liuyao",
    "tags": [
      "东玄"
    ],
    "chunkCount": 12
  },
  {
    "name": "梅花易数",
    "en": "MEIHUA",
    "category": "东玄",
    "icon": "梅",
    "route": "/meihua",
    "routeLabel": "去起梅花卦",
    "source": "梅花易数整理",
    "desc": "起卦与体用生克白话 + 原典。",
    "id": "meihua",
    "tags": [
      "东玄"
    ],
    "chunkCount": 47
  },
  {
    "name": "择吉通书",
    "en": "ZEJI",
    "category": "东玄",
    "icon": "吉",
    "route": "/almanac",
    "routeLabel": "去看黄历",
    "source": "协纪辨方整理",
    "desc": "建除黄道与挑日子四步法。",
    "id": "zeji",
    "tags": [
      "东玄"
    ],
    "chunkCount": 11
  },
  {
    "name": "皇极经世",
    "en": "HUANGJI",
    "category": "东玄",
    "icon": "皇",
    "route": "/huangji",
    "routeLabel": "去看皇极",
    "source": "皇极文献整理",
    "desc": "元会运世大周期，适合看大势。",
    "id": "huangji",
    "tags": [
      "东玄"
    ],
    "chunkCount": 426
  },
  {
    "name": "面相手相",
    "en": "FACE",
    "category": "东玄",
    "icon": "相",
    "route": "/xiangtu",
    "routeLabel": "去看相",
    "source": "相学文献整理",
    "desc": "观察顺序与十二宫白话 + 原典。",
    "id": "face",
    "tags": [
      "东玄"
    ],
    "chunkCount": 255
  },
  {
    "name": "铁板神数入门",
    "en": "TIEBAN",
    "category": "东玄",
    "icon": "铁",
    "route": "/bazi",
    "routeLabel": "去排八字",
    "source": "铁板文献整理",
    "desc": "细断传统入门与校时提醒。",
    "id": "tieban",
    "tags": [
      "东玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "测字拆字入门",
    "en": "CEZI",
    "category": "东玄",
    "icon": "字",
    "route": "/meihua",
    "routeLabel": "去起梅花卦",
    "source": "测字传统整理",
    "desc": "一个汉字怎么拆、怎么说成建议。",
    "id": "cezi",
    "tags": [
      "东玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "称骨算命入门",
    "en": "CHENGGU",
    "category": "东玄",
    "icon": "骨",
    "route": "/bazi",
    "routeLabel": "去排八字",
    "source": "称骨歌整理",
    "desc": "年月日时称骨与读诗方法。",
    "id": "chenggu",
    "tags": [
      "东玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "姓名学五格入门",
    "en": "XINGMING",
    "category": "东玄",
    "icon": "名",
    "route": "/bazi",
    "routeLabel": "去排八字",
    "source": "姓名学整理",
    "desc": "五格三才白话，强调规则一致。",
    "id": "xingming",
    "tags": [
      "东玄"
    ],
    "chunkCount": 7
  },
  {
    "name": "风水阳宅入门",
    "en": "FENGSHUI",
    "category": "东玄",
    "icon": "风",
    "route": "/almanac",
    "routeLabel": "去看黄历",
    "source": "风水文献整理",
    "desc": "先形后理：八宅与玄空入门。",
    "id": "fengshui",
    "tags": [
      "东玄"
    ],
    "chunkCount": 8
  },
  {
    "name": "解梦入门",
    "en": "JIEMENG",
    "category": "东玄",
    "icon": "梦",
    "route": "/tarot",
    "routeLabel": "去抽塔罗",
    "source": "解梦文化整理",
    "desc": "常见梦象与情绪对照，不作医疗诊断。",
    "id": "jiemeng",
    "tags": [
      "东玄"
    ],
    "chunkCount": 7
  }
];
export function getDatasetMeta(id: string | null | undefined, sets: DatasetMeta[] = DATASET_SETS) {
  return sets.find((item) => item.id === id);
}
export function isDatasetId(id: string, sets: DatasetMeta[] = DATASET_SETS) {
  return sets.some((item) => item.id === id);
}
