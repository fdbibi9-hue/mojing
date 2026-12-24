/**
 * 图片类术数统一注册：这些方法的输入必须是照片，由视觉模型当次识别。
 * 与文字类术数不同，它们不走本地排盘 / 文本队列。
 */
export type VisionMethodProfile = {
  /** 结果标题与模型 meta 标题 */
  title: string;
  /** 给视觉模型的法门要点 */
  focus: string;
};

const VISION_RULES = `你是传统术数与相术的图像解读助手，服务对象是中文用户。

铁律：
1. 只描述照片中真实可见的特征；模糊、遮挡、角度或光线导致看不清的部分必须明确说「看不清」，不得臆测。
2. 不评价外貌美丑，不做歧视性描述；对照片中的人物与物品保持尊重与克制。
3. 传统术数属于民俗文化：聚焦传统文化解读与可执行的自我观察建议，不做宿命论断言，不预测生死与具体灾祸，不做医疗诊断；如涉及身体异常，只建议就医。
4. 每个判断都要能指回照片中的具体部位、纹路、形态或颜色。
5. 先复述看到的关键特征，再给解读；语言平实，术语首次出现给白话解释。`;

export const VISION_METHOD_PROFILES: Record<string, VisionMethodProfile> = {
  xiangtu: {
    title: '相图识别',
    focus: '面相看三停、五官、气色；手相看三大主线、掌丘与掌形指形；结合用户所问侧重取象。',
  },
  mianxiang: {
    title: '面相解读',
    focus: '传统面相：三停五官、五岳四渎、十二宫；兼看气色、骨相与痣相。优先看整体格局，再看局部特征。',
  },
  shouxiang: {
    title: '手相解读',
    focus: '传统手相：生命线、智慧线、感情线三大主线，掌丘、掌型、指纹与掌色；左右手可分别说明（如只拍到一只则只读这只）。',
  },
  'west-palm': {
    title: '西方手相解读',
    focus: '西方手相：四元素掌型（火土风水）、八大掌丘、主线与辅助线、指形与指纹；以性格天赋与行为模式为主。',
  },
  'west-face': {
    title: '西方面相 · 颅相解读',
    focus: '西方面相与颅相：五官比例、面部轮廓、头骨凸起与神态；只做性格倾向与气场风格的趣味解读，不做种族或健康判断。',
  },
  symbol: {
    title: '符号与徽相解读',
    focus: '符号与徽相：徽记、图腾、纹章、动物/植物/器物象征与物象固有征象；先识别符号结构与图中元素，再说传统象征义。',
  },
  crystal: {
    title: '水晶宝石相法解读',
    focus: '水晶宝石相法：晶体形态、通透度、内含物、颜色与纹路；结合传统物相象征，不做医疗功效宣称。',
  },
  sky: {
    title: '天象征象解读',
    focus: '天象征象：恒星、彗星、日月食、云象与光晕等天空可见形态；先客观描述天象，再用传统天象取象作文化解读。',
  },
  cup: {
    title: '杯占解读',
    focus: '杯占（咖啡渣/茶渣占）：观察杯底渣滓的形状、位置、疏密与象征图案；按传统杯占取象，说明你依据的是哪一团图案。',
  },
  candle: {
    title: '烛占解读',
    focus: '烛占 · 烟占 · 蜡占：观察火焰形态、烟走向、蜡液凝固形状与烛泪位置；据此作传统取象与启示。',
  },
};

export function isVisionMethod(method: string | undefined | null): boolean {
  return !!method && Object.prototype.hasOwnProperty.call(VISION_METHOD_PROFILES, method);
}

export function visionSystemPrompt(method: string): string {
  const p = VISION_METHOD_PROFILES[method];
  return `${VISION_RULES}\n\n本门要点：${p ? p.focus : ''}`;
}
