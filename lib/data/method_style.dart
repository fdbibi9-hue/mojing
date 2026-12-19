/// 逐门术数的个性化视觉与文案口径（v1.7.5）。
///
/// 每一门排盘页都有自己的「门印 + 门色 + 一句话门风 + 三条提示」，
/// 与紫微斗数排盘页的卷首结构对齐；色彩全部落在墨金 / 朱砂 / 松烟 / 赭石
/// 等中式色系，不使用蓝色。
library;

import 'package:flutter/material.dart';

class MethodStyle {
  const MethodStyle({
    required this.seal,
    required this.accent,
    required this.motto,
    required this.tips,
    required this.questionHint,
  });

  /// 门印单字（卷首方印）
  final String seal;

  /// 门色（强调色，用于门印、分隔线与提示点）
  final Color accent;

  /// 一句话门风
  final String motto;

  /// 三条排盘前提示
  final List<String> tips;

  /// 提问框占位
  final String questionHint;
}

const _gold = Color(0xFFC8A96A);
const _cinnabar = Color(0xFFB5523B);
const _pine = Color(0xFF6E8F74);
const _ochre = Color(0xFFB07A4A);
const _violet = Color(0xFF8C7299);
const _bronze = Color(0xFF9C8C5E);
const _jade = Color(0xFF5E9C8B);
const _amber = Color(0xFFD29A4E);
const _slate = Color(0xFF8A7F72);

const Map<String, MethodStyle> kMethodStyles = {
  'ziwei': MethodStyle(
    seal: '紫',
    accent: _gold,
    motto: '十二宫垣，十四主星，以命身二宫定格局',
    tips: ['需要出生年月日时与性别', '闰月按设置里的口径处理', '点宫位可看星曜与四化明细'],
    questionHint: '例如：今年事业运如何？',
  ),
  'bazi': MethodStyle(
    seal: '庚',
    accent: _ochre,
    motto: '四柱八字的十神生克，看日主与月令的消长',
    tips: ['出生时辰不确定可用「八字 · 时辰反推」', '大运顺逆按年干阴阳判定', '可先看本地解读再决定是否用 AI'],
    questionHint: '例如：我适合什么行业？',
  ),
  'vedic': MethodStyle(
    seal: '梵',
    accent: _amber,
    motto: '恒星黄道 · 整宫制 · 二十七宿与大运',
    tips: ['吠陀占星使用恒星黄道，与西洋占星不同', '需要精确出生时间才能定准上升', '大运按月亮宿起运'],
    questionHint: '例如：我的当前大运主题是什么？',
  ),
  'heming': MethodStyle(
    seal: '合',
    accent: _cinnabar,
    motto: '双盘对读，看两宫呼应之处与磨合处',
    tips: ['需要双方的出生信息', '合盘看相处模式，不论吉凶成败', '合盘按双人倍率计费'],
    questionHint: '例如：我们的相处模式有什么特点？',
  ),
  'liuyao': MethodStyle(
    seal: '爻',
    accent: _bronze,
    motto: '一事一占，以铜钱摇出六爻，看动爻与用神',
    tips: ['起卦前先在心里默念所问之事', '一卦只问一事，问得越具体越好', '六爻适合问近期具体事项'],
    questionHint: '例如：这周的合作能否顺利？',
  ),
  'meihua': MethodStyle(
    seal: '梅',
    accent: _cinnabar,
    motto: '以时起卦，观体用生克与卦象吉凶',
    tips: ['可直接用当前时辰起课', '梅花易数重「象」与「体用」', '同一时刻起课会得到同一结果'],
    questionHint: '例如：这次出行顺遂吗？',
  ),
  'buqua': MethodStyle(
    seal: '卦',
    accent: _jade,
    motto: '字里取数，落成一卦，问近期一事',
    tips: ['输入脑海中浮现的字词或数字', '一卦只问一事', '结果只作参考，不宜反复占问'],
    questionHint: '例如：这次求职能否成功？',
  ),
  'qimen': MethodStyle(
    seal: '遁',
    accent: _pine,
    motto: '九宫八门，时辰定局，看天时地利',
    tips: ['奇门按节气定局，需要当日节气数据', '起课时间越精准局越准', '看用神落宫与门星神组合'],
    questionHint: '例如：这笔合作该不该现在推进？',
  ),
  'daliuren': MethodStyle(
    seal: '壬',
    accent: _slate,
    motto: '天地盘与四课三传，三传定事之始中末',
    tips: ['大六壬按起课时的日干支与时辰成课', '三传是断事的核心线索', '适合问复杂的人事与进程'],
    questionHint: '例如：这件事的起因与结果如何？',
  ),
  'taiyi': MethodStyle(
    seal: '乙',
    accent: _amber,
    motto: '太乙神数，以年层推演大势与主客',
    tips: ['太乙以年为单位推演，适合看大势', '看主客算与格局组合', '结果偏宏观，不宜硬套具体小事'],
    questionHint: '例如：今年的大势与我何干？',
  ),
  'jinkou': MethodStyle(
    seal: '金',
    accent: _gold,
    motto: '金口诀以地分起课，四位五行定吉凶',
    tips: ['金口诀讲究取地分与时辰', '四位五行生克是判断核心', '适合问具体而明确的事'],
    questionHint: '例如：此事能否办成？',
  ),
  'xiaoliuren': MethodStyle(
    seal: '小',
    accent: _cinnabar,
    motto: '月日时三数一掐，小六壬看当下吉凶',
    tips: ['最轻量、上手最快的占法', '用当下时辰即可起课', '适合问眼前小事与当下状态'],
    questionHint: '例如：今天出门顺利吗？',
  ),
  'bazi-reverse': MethodStyle(
    seal: '反',
    accent: _ochre,
    motto: '已知人生几件大事，反推最可能的出生时辰',
    tips: ['先填已知的事件年份', '适合出生时辰不清楚的情况', '结果列出最吻合的时辰供核对'],
    questionHint: '例如：哪一年搬家、升学或换工作？',
  ),
  'heluo': MethodStyle(
    seal: '洛',
    accent: _gold,
    motto: '河图洛书化数，看先天后天之数理',
    tips: ['需要出生四柱信息', '河洛理数重卦与数的对应', '适合做性情与整体格局参考'],
    questionHint: '例如：我的性格底色如何？',
  ),
  'yizhangjing': MethodStyle(
    seal: '掌',
    accent: _ochre,
    motto: '达摩一掌经，以月日时定十二宫',
    tips: ['按农历月日时排盘', '看十二宫与流年', '与紫微一样按出生时间起盘'],
    questionHint: '例如：我今年的关键词是什么？',
  ),
  'chenggu': MethodStyle(
    seal: '骨',
    accent: _slate,
    motto: '袁天罡称骨，以骨重配歌诀看一生概貌',
    tips: ['以农历年、月、日、时的重量相加', '歌诀是古本原文，按图索骥即可', '重在概览，不必逐句较真'],
    questionHint: '例如：这个骨重的整体含义是什么？',
  ),
  'numerology': MethodStyle(
    seal: '数',
    accent: _violet,
    motto: '以姓名与生日取数，看生命数与天赋数',
    tips: ['输入常用姓名与本名即可', '数字只作性格与阶段参考', '可结合西洋占星一起看'],
    questionHint: '例如：我的生命数适合怎样的工作？',
  ),
  'astrology': MethodStyle(
    seal: '星',
    accent: _amber,
    motto: '回归黄道，行星落入十二宫与相位',
    tips: ['需要精确出生时间与出生地', '看日月上升与个人行星为主', '相位比单一星座更重要'],
    questionHint: '例如：我的上升与命主星告诉我什么？',
  ),
  'qizheng': MethodStyle(
    seal: '政',
    accent: _bronze,
    motto: '七政四余，十一曜落宫与二十八宿',
    tips: ['中国古代星命学的集大成', '看命主、命宫与七政强弱', '四余为虚星，象征精神层面'],
    questionHint: '例如：我的命主星落在什么位置？',
  ),
  'qizheng-bu': MethodStyle(
    seal: '卜',
    accent: _bronze,
    motto: '七政补，以七政四余占问当下人事',
    tips: ['适合问具体人事', '看问时的星曜落宫', '与七政命盘呼应参考'],
    questionHint: '例如：眼下这件事的走向如何？',
  ),
  'huangli': MethodStyle(
    seal: '黄',
    accent: _gold,
    motto: '择日看黄历，建除十二神与宜忌直读',
    tips: ['选一个日期即可查当日宜忌', '看冲煞与十二时辰吉凶', '大事还需结合个人命盘再定'],
    questionHint: '例如：这天适合签约吗？',
  ),
  'huangji': MethodStyle(
    seal: '极',
    accent: _cinnabar,
    motto: '皇极经世，元会运世看时代周期',
    tips: ['按年份推演世运', '偏宏观历史周期', '用于建立长时段视角'],
    questionHint: '例如：这一年的世运主题是什么？',
  ),
  'wuyun': MethodStyle(
    seal: '运',
    accent: _pine,
    motto: '五运六气，岁运与主客运比对时节气候',
    tips: ['按年份推岁运', '看六步主客气', '可用于时令养生等参考'],
    questionHint: '例如：今年主运为什么？',
  ),
  'xuankong': MethodStyle(
    seal: '空',
    accent: _jade,
    motto: '玄空飞星，九宫排运看空间吉凶',
    tips: ['需要坐山与向首', '默认按九运推排', '看宅命盘与流年飞星'],
    questionHint: '例如：这个朝向的宅盘格局如何？',
  ),
  'bazhai': MethodStyle(
    seal: '宅',
    accent: _ochre,
    motto: '八宅明镜，以东四西四命定吉方',
    tips: ['需要出生年份与性别', '看命卦与四吉四凶方', '用于居家布局参考'],
    questionHint: '例如：我的吉方在哪个方位？',
  ),
  'xiangshu': MethodStyle(
    seal: '相',
    accent: _gold,
    motto: '相由心生，观眉眼鼻口与气色',
    tips: ['可以上传清晰正面照', '照片仅用于本次分析', '相术只讲趋势，不贴标签'],
    questionHint: '例如：我的眉眼给出了什么气质线索？',
  ),
  'xiangtu': MethodStyle(
    seal: '图',
    accent: _slate,
    motto: '相图对照，看五官比例与气色分布',
    tips: ['按图对照自己的五官比例', '对照图册读特征', '可配合手相互参'],
    questionHint: '例如：我的鼻型对应哪种特征？',
  ),
  'tarot': MethodStyle(
    seal: '塔',
    accent: _violet,
    motto: '大阿卡纳与小阿卡纳，三牌看事态脉络',
    tips: ['先深呼吸，默念问题再抽牌', '三张牌分别对应过去 / 现在 / 趋势', '塔罗更适合看当下与选择，不作宿命论'],
    questionHint: '例如：我该如何看待这次转机？',
  ),
  'lenormand': MethodStyle(
    seal: '雷',
    accent: _violet,
    motto: '雷诺曼三十六牌，直指具体人事线索',
    tips: ['雷诺曼重牌与牌之间的组合', '问得具体，答案越直白', '适合问日常俗务'],
    questionHint: '例如：这次沟通会有什么结果？',
  ),
  'rune': MethodStyle(
    seal: '如',
    accent: _bronze,
    motto: '北欧如尼符文，一石千面看当下启示',
    tips: ['同一时刻起课得同一结果', '如尼重当下的提醒', '适合问下一步的行动'],
    questionHint: '例如：我现在最需要知道什么？',
  ),
  'dice': MethodStyle(
    seal: '骰',
    accent: _amber,
    motto: '骰子占卜，以点数随机映射卦象',
    tips: ['同一时刻起课得同一结果', '适合快速求一句提示', '可重问，但不宜频繁占问'],
    questionHint: '例如：今天适合推进这件事吗？',
  ),
  'ask': MethodStyle(
    seal: '问',
    accent: _cinnabar,
    motto: '问事解读，把你最想问的写下来，由 AI 结合术数知识作答',
    tips: ['问题越具体，回答越有针对性', '可以把背景与困扰一并写明', 'AI 解读仅供参考，重要决定请自行判断'],
    questionHint: '把你想问的事完整写下来…',
  ),
  'lingqian': MethodStyle(
    seal: '签',
    accent: _gold,
    motto: '灵签一支，取签诗与典故看吉凶',
    tips: ['可随时随机抽取一签', '签诗是古本文字，先读原文', '签意重劝诫，不必执着上中下'],
    questionHint: '例如：这支签对我的提醒是什么？',
  ),
};

const MethodStyle kFallbackMethodStyle = MethodStyle(
  seal: '术',
  accent: _gold,
  motto: '本地推算 · 可复核 · 可追溯',
  tips: ['填好所需信息后起课', '结果可保存为历史记录', '重要决定请理性判断'],
  questionHint: '写下你想问的问题…',
);

MethodStyle methodStyleOf(String id) => kMethodStyles[id] ?? kFallbackMethodStyle;