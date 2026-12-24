/**
 * lunar-javascript 补充声明（模块声明合并，不改原文件）
 * 术数中心用到的黄历、节气、时辰接口。
 */
declare module 'lunar-javascript' {
  class LunarTime {
    getZhi(): string;
    getGan(): string;
    getGanZhi(): string;
    getMinHm(): string;
    getMaxHm(): string;
    getTianShen(): string;
    getTianShenLuck(): string;
    getYi(): string[];
    getJi(): string[];
    getXunKong(): string;
  }

  class JieQi {
    getName(): string;
    getSolar(): Solar;
  }

  interface Lunar {
    getDayInGanZhi(): string;
    getMonthInGanZhi(): string;
    getTimeInGanZhi(): string;
    getDayXunKong(): string;
    getDayYi(): string[];
    getDayJi(): string[];
    getDayChongDesc(): string;
    getDaySha(): string;
    getXiu(): string;
    getXiuLuck(): string;
    getZhiXing(): string;
    getTimes(): LunarTime[];
    getPrevJieQi(wholeDay?: boolean): JieQi;
    getJieQiTable(): Record<string, Solar>;
  }

  interface Solar {
    getJulianDay(): number;
  }
}
