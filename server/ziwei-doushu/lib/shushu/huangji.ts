/**
 * 皇极经世（元会运世）
 * 1 元 = 12 会 = 360 运 = 4320 世 = 129600 年；1 会 = 10800 年，1 运 = 360 年，1 世 = 30 年。
 * 起算：以公元前 2357 年（尧即位甲辰）为元首，属通行口径之一，页面明确标注。
 */
import { Solar } from 'lunar-javascript';
import { parseDT, type CalcResult, type ShushuInput } from './core';

export function calcHuangji(input: ShushuInput): CalcResult {
  const dt = parseDT(input.datetime);
  const lunar = Solar.fromYmdHms(dt.y, dt.mo, dt.d, 12, 0, 0).getLunar();
  const EPOCH = -2357;
  const total = dt.y - EPOCH;

  const yuan = Math.floor(total / 129600) + 1;
  const remYuan = ((total % 129600) + 129600) % 129600;
  const hui = Math.floor(remYuan / 10800) + 1;
  const remHui = remYuan % 10800;
  const yun = Math.floor(remHui / 360) + 1;
  const remYun = remHui % 360;
  const shi = Math.floor(remYun / 30) + 1;
  const yearInShi = (remYun % 30) + 1;

  const facts = [
    `公元：${dt.y} 年（${lunar.getYearInGanZhi()}年）`,
    `起算：公元前 2357 年为元首（通行口径之一）`,
    `第 ${yuan} 元 · 第 ${hui} 会 · 第 ${yun} 运 · 第 ${shi} 世 · 第 ${yearInShi} 年`,
    `距元首 ${total} 年；1 元 129600 年，1 会 10800 年，1 运 360 年，1 世 30 年`,
  ].join('\n');

  return {
    method: 'huangji',
    title: `第 ${hui} 会 · 第 ${yun} 运 · 第 ${shi} 世`,
    subtitle: `${dt.y} 年 · 元会运世第 ${yearInShi} 年`,
    blocks: [
      { type: 'kv', items: [
        { k: '元', v: `第 ${yuan} 元（129600 年）` },
        { k: '会', v: `第 ${hui} 会（10800 年）` },
        { k: '运', v: `第 ${yun} 运（360 年）` },
        { k: '世', v: `第 ${shi} 世（30 年）· 第 ${yearInShi} 年` },
      ] },
      { type: 'lines', title: '口径', lines: [
        '以公元前 2357 年（尧即位甲辰）为元首，是《皇极经世》常见起算之一。',
        '元会运世是宏观时间框架，不用来断具体个人事件；具体事项仍需结合本命盘与当下盘。',
      ] },
    ],
    facts,
  };
}
