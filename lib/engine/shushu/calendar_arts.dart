/// 历法类术数：玄空飞星、八宅、五运六气、皇极经世、黄历择日。
///
/// 这一组共性是「以时间/方位为输入，落九宫或十二支」，
/// 不需要星历，纯查表与推算，精度完全取决于表是否抄对。
library;

import '../iztro/constants.dart' show fixIndex;
import 'models.dart';

// ===========================================================================
// 一、玄空飞星
// ===========================================================================

/// 二十四山（自子山起，顺时针）
const List<String> k24Mountains = [
  '子', '癸', '丑', '艮', '寅', '甲', '卯', '乙',
  '辰', '巽', '巳', '丙', '午', '丁', '未', '坤',
  '申', '庚', '酉', '辛', '戌', '乾', '亥', '壬',
];

/// 二十四山阴阳：阳顺飞、阴逆飞。
///
/// 阳山：甲庚丙壬、乾坤艮巽、寅申巳亥
/// 阴山：子午卯酉、乙辛丁癸、辰戌丑未
const Set<String> kYangMountains = {
  '甲', '庚', '丙', '壬', '乾', '坤', '艮', '巽', '寅', '申', '巳', '亥',
};

/// 玄空宅盘
class XuanKongChart {
  const XuanKongChart({
    required this.yun,
    required this.mountain,
    required this.facing,
    required this.yunPan,
    required this.mountainPan,
    required this.facingPan,
  });

  /// 运（几运宅）
  final int yun;

  /// 坐山
  final String mountain;

  /// 朝向
  final String facing;

  /// 运星盘（九宫，索引 0–8 对应 1–9 宫）
  final List<int> yunPan;

  /// 山星盘
  final List<int> mountainPan;

  /// 向星盘
  final List<int> facingPan;
}

/// 九宫飞星：某星入中，按顺/逆飞布九宫。
///
/// 洛书轨迹：中(5) → 乾(6) → 兑(7) → 艮(8) → 离(9) → 坎(1) → 坤(2) → 震(3) → 巽(4)
const List<int> _flightOrder = [4, 5, 6, 3, 0, 7, 2, 1, 8];

List<int> flyStars(int center, {required bool forward}) {
  final out = List<int>.filled(9, 0);
  for (var i = 0; i < 9; i++) {
    final star = ((center - 1 + (forward ? i : -i)) % 9) + 1;
    out[_flightOrder[i]] = star <= 0 ? star + 9 : star;
  }
  return out;
}

/// 玄空宅盘。
///
/// [yun]：当运（下元八运 = 8，2024 起为九运）
/// [sittingMountain]：坐山（二十四山之一）
XuanKongChart buildXuanKong({
  required int yun,
  required String sittingMountain,
  required String facingMountain,
}) {
  if (yun < 1 || yun > 9) {
    throw ShushuException('运只能是 1–9，收到 $yun');
  }
  if (!k24Mountains.contains(sittingMountain)) {
    throw ShushuException('「$sittingMountain」不在二十四山之列');
  }
  if (!k24Mountains.contains(facingMountain)) {
    throw ShushuException('「$facingMountain」不在二十四山之列');
  }

  final yunPan = flyStars(yun, forward: true);

  // 坐山所在宫（24 山每 3 山一宫，子癸丑 → 坎宫）
  final sitIdx = k24Mountains.indexOf(sittingMountain);
  final sitPalace = _mountainPalace(sitIdx);
  final faceIdx = k24Mountains.indexOf(facingMountain);
  final facePalace = _mountainPalace(faceIdx);

  final sitStar = yunPan[sitPalace];
  final faceStar = yunPan[facePalace];

  final mountainPan = flyStars(
    sitStar,
    forward: kYangMountains.contains(sittingMountain),
  );
  final facingPan = flyStars(
    faceStar,
    forward: kYangMountains.contains(facingMountain),
  );

  return XuanKongChart(
    yun: yun,
    mountain: sittingMountain,
    facing: facingMountain,
    yunPan: yunPan,
    mountainPan: mountainPan,
    facingPan: facingPan,
  );
}

/// 24 山索引 → 宫位索引（0=坎1宫 … 8=离9宫）
int _mountainPalace(int idx) {
  // 每三山一宫，自坎宫起顺时针：坎(子癸丑) 艮(艮寅甲) 震(卯乙辰)
  // 巽(巽巳丙) 离(午丁未) 坤(坤申庚) 兑(酉辛戌) 乾(乾亥壬)
  const palaceOfGroup = [0, 7, 6, 5, 4, 3, 2, 1];
  return palaceOfGroup[idx ~/ 3];
}

/// 玄空 → 通用结果
ShushuResult xuanKongResult(XuanKongChart c, {required String houseLabel}) {
  const visual = [3, 8, 1, 2, 4, 6, 7, 0, 5];
  final grid = <String>[];
  for (final p in visual) {
    grid.add(
      '${p + 1}宫\n运${c.yunPan[p]} 山${c.mountainPan[p]} 向${c.facingPan[p]}',
    );
  }

  // 双星到向 / 旺山旺向 之类属于格局判断，这里只标出山向星同宫的情况
  final sameCount = <int>[];
  for (var i = 0; i < 9; i++) {
    if (c.mountainPan[i] == c.facingPan[i]) sameCount.add(i + 1);
  }

  return ShushuResult(
    kind: 'xuankong',
    title: '玄空飞星',
    headline: '${c.yun}运宅 · 坐${c.mountain}向${c.facing}',
    subtitle: houseLabel,
    diagram: ShushuDiagram.nineGrid,
    grid: grid,
    sections: [
      ShushuSection(
        title: '宅盘',
        rows: [
          ShushuRow('运', '${c.yun} 运'),
          ShushuRow('坐山', c.mountain),
          ShushuRow('朝向', c.facing),
          ShushuRow(
            '山向同宫',
            sameCount.isEmpty ? '无' : '${sameCount.join('、')} 宫',
            accent: sameCount.isNotEmpty,
          ),
        ],
      ),
      ShushuSection(
        title: '九宫飞星',
        columns: 1,
        rows: [
          for (var i = 0; i < 9; i++)
            ShushuRow(
              '${i + 1}宫',
              '运 ${c.yunPan[i]} · 山 ${c.mountainPan[i]} · 向 ${c.facingPan[i]}',
            ),
        ],
      ),
    ],
    disclaimer: '飞星按洛书轨迹，山向星以二十四山阴阳定顺逆。'
        '未含替卦、兼向、七星打劫等特殊处理。',
    aiContext: {
      'yun': c.yun,
      'mountain': c.mountain,
      'facing': c.facing,
      'yunPan': c.yunPan,
      'mountainPan': c.mountainPan,
      'facingPan': c.facingPan,
    },
  );
}

// ===========================================================================
// 二、八宅
// ===========================================================================

/// 八宅九星（按吉凶顺序）
const List<String> kBaZhaiStars = [
  '生气', '延年', '天医', '伏位', '绝命', '五鬼', '六煞', '祸害',
];

/// 八卦配数（后天）：坎1 坤2 震3 巽4 中5 乾6 兑7 艮8 离9
const Map<int, String> kNumberToTrigram = {
  1: '坎', 2: '坤', 3: '震', 4: '巽', 5: '中', 6: '乾', 7: '兑', 8: '艮', 9: '离',
};

/// 二十四山 → 后天八卦（八宅坐山用）。
///
/// 壬子癸→坎，丑艮寅→艮，甲卯乙→震，辰巽巳→巽，
/// 丙午丁→离，未坤申→坤，庚酉辛→兑，戌乾亥→乾。
String mountainToBaGua(String mountain) {
  const map = {
    '壬': '坎', '子': '坎', '癸': '坎',
    '丑': '艮', '艮': '艮', '寅': '艮',
    '甲': '震', '卯': '震', '乙': '震',
    '辰': '巽', '巽': '巽', '巳': '巽',
    '丙': '离', '午': '离', '丁': '离',
    '未': '坤', '坤': '坤', '申': '坤',
    '庚': '兑', '酉': '兑', '辛': '兑',
    '戌': '乾', '乾': '乾', '亥': '乾',
  };
  return map[mountain] ?? mountain;
}

/// 命卦：男 `(100 − 年后两位) mod 9`，女 `(年后两位 − 4) mod 9`；
/// 余 0 作 9；得 5 时男寄坤、女寄艮。
int mingGuaNumber({required int year, required String gender}) {
  final yy = year % 100;
  final raw = gender == 'male' ? (100 - yy) % 9 : (yy - 4) % 9;
  var n = raw == 0 ? 9 : raw;
  if (n == 5) n = gender == 'male' ? 2 : 8;
  return n;
}

/// 八宅 → 通用结果
ShushuResult baZhaiResult({
  required int birthYear,
  required String gender,
  required String houseSitting,
}) {
  final n = mingGuaNumber(year: birthYear, gender: gender);
  final gua = kNumberToTrigram[n] ?? '坎';

  // 东西四宅：坎离震巽为东四，乾坤艮兑为西四
  const eastGroup = {'坎', '离', '震', '巽'};
  final isEast = eastGroup.contains(gua);

  // 宅卦按坐山
  final houseGua = houseSitting;
  final houseIsEast = eastGroup.contains(houseGua);
  final match = isEast == houseIsEast;

  return ShushuResult(
    kind: 'bazhai',
    title: '八宅',
    headline: '命卦 $gua · ${isEast ? '东四命' : '西四命'}',
    subtitle: '宅卦 $houseGua（${houseIsEast ? '东四宅' : '西四宅'}）· '
        '${match ? '命宅相配' : '命宅不配'}',
    sections: [
      ShushuSection(
        title: '命卦',
        rows: [
          ShushuRow('出生年', '$birthYear 年'),
          ShushuRow('性别', gender == 'male' ? '男' : '女'),
          ShushuRow('命卦', '$gua（$n 数）', accent: true),
          ShushuRow('四宅', isEast ? '东四命' : '西四命'),
        ],
      ),
      ShushuSection(
        title: '宅卦',
        rows: [
          ShushuRow('坐山', houseSitting),
          ShushuRow('宅卦', '$houseGua（${houseIsEast ? '东四宅' : '西四宅'}）'),
          ShushuRow('配属', match ? '相配，可久居' : '不配，宜调整坐向', accent: true),
        ],
      ),
      ShushuSection(
        title: '九星吉凶位',
        columns: 2,
        rows: [
          for (var i = 0; i < kBaZhaiStars.length; i++)
            ShushuRow(
              kBaZhaiStars[i],
              i < 4 ? '吉' : '凶',
              accent: i < 4,
            ),
        ],
        note: '生气、延年、天医、伏位为四吉；'
            '绝命、五鬼、六煞、祸害为四凶。具体方位随宅卦变。',
      ),
    ],
    disclaimer: '命卦用通行三元法，遇 5 数男寄坤、女寄艮。'
        '八宅重门主灶，本页只出命宅配属与九星吉凶次序。',
    aiContext: {
      'birthYear': birthYear,
      'gender': gender,
      'mingGua': gua,
      'houseGua': houseGua,
      'match': match,
    },
  );
}

// ===========================================================================
// 三、五运六气
// ===========================================================================

/// 五运六气
class WuYunLiuQi {
  const WuYunLiuQi({
    required this.yearStem,
    required this.yearBranch,
    required this.yun,
    required this.yunState,
    required this.siTian,
    required this.zaiQuan,
    required this.zhuQi,
    required this.keQi,
  });

  final String yearStem;
  final String yearBranch;

  /// 岁运五行
  final String yun;

  /// 太过 / 不及
  final String yunState;

  /// 司天
  final String siTian;

  /// 在泉
  final String zaiQuan;

  /// 主气六步
  final List<String> zhuQi;

  /// 客气六步
  final List<String> keQi;
}

/// 年干 → 岁运
const List<String> _yunOfStem = [
  '土', '金', '水', '木', '火', '土', '金', '水', '木', '火',
];

/// 年支 → 司天（三阴三阳）
const List<String> _siTianOfBranch = [
  '太阳寒水', '厥阴风木', '少阴君火', '太阴湿土', '少阳相火', '阳明燥金',
  '太阳寒水', '厥阴风木', '少阴君火', '太阴湿土', '少阳相火', '阳明燥金',
];

/// 主气六步（固定顺序）
const List<String> _zhuQiOrder = [
  '厥阴风木', '少阴君火', '少阳相火', '太阴湿土', '阳明燥金', '太阳寒水',
];

/// 五运六气排布
WuYunLiuQi buildWuYunLiuQi({
  required int yearStem,
  required int yearBranch,
}) {
  final s = fixIndex(yearStem, 10);
  final b = fixIndex(yearBranch);
  final yun = _yunOfStem[s];
  // 阳干太过、阴干不及
  final state = s.isEven ? '太过' : '不及';

  final siTian = _siTianOfBranch[b];
  // 在泉与司天相对（三阴三阳对冲）
  final zaiQuan = _oppositeQi(siTian);

  // 客气：以司天为三之气，顺布六步
  final startIdx = _zhuQiOrder.indexOf(siTian);
  final keQi = <String>[
    for (var i = 0; i < 6; i++)
      _zhuQiOrder[fixIndex((startIdx < 0 ? 0 : startIdx) - 2 + i, 6)],
  ];

  return WuYunLiuQi(
    yearStem: const ['甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸'][s],
    yearBranch: const [
      '子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥',
    ][b],
    yun: yun,
    yunState: state,
    siTian: siTian,
    zaiQuan: zaiQuan,
    zhuQi: _zhuQiOrder,
    keQi: keQi,
  );
}

/// 三阴三阳对冲：太阳↔太阴、少阳↔厥阴、阳明↔少阴
String _oppositeQi(String qi) {
  if (qi.contains('太阳')) return '太阴湿土';
  if (qi.contains('太阴')) return '太阳寒水';
  if (qi.contains('少阳')) return '厥阴风木';
  if (qi.contains('厥阴')) return '少阳相火';
  if (qi.contains('阳明')) return '少阴君火';
  return '阳明燥金';
}

/// 五运六气 → 通用结果
ShushuResult wuYunResult(WuYunLiuQi c, {required int year}) {
  return ShushuResult(
    kind: 'wuyun',
    title: '五运六气',
    headline: '$year 年 · 岁运${c.yun}${c.yunState}',
    subtitle: '${c.yearStem}${c.yearBranch}年 · 司天${c.siTian} · 在泉${c.zaiQuan}',
    diagram: ShushuDiagram.table,
    sections: [
      ShushuSection(
        title: '岁运',
        rows: [
          ShushuRow('年干支', '${c.yearStem}${c.yearBranch}'),
          ShushuRow('岁运', c.yun, accent: true),
          ShushuRow('太过/不及', c.yunState),
          ShushuRow('司天', c.siTian),
          ShushuRow('在泉', c.zaiQuan),
        ],
      ),
      ShushuSection(
        title: '六气（主 / 客）',
        columns: 1,
        rows: [
          for (var i = 0; i < 6; i++)
            ShushuRow(
              '第 ${i + 1} 步',
              '主 ${c.zhuQi[i]} · 客 ${c.keQi[i]}',
            ),
        ],
        note: '客气以司天为三之气顺布。客主加临的顺逆，'
            '要看客主之气的生克，本页只列气位。',
      ),
    ],
    disclaimer: '岁运按年干五行，太过不及按阳干阴干。'
        '未做运气相临、平气之纪的判定。',
    aiContext: {
      'year': year,
      'ganZhi': '${c.yearStem}${c.yearBranch}',
      'yun': '${c.yun}${c.yunState}',
      'siTian': c.siTian,
      'zaiQuan': c.zaiQuan,
      'zhuQi': c.zhuQi,
      'keQi': c.keQi,
    },
  );
}

// ===========================================================================
// 四、皇极经世
// ===========================================================================

/// 皇极经世：元会运世。
///
/// 1 元 = 12 会 = 360 运 = 4320 世 = 129600 年。
/// 以公元前 2357 年（尧帝甲辰）为元起点，这是通行取法。
class HuangJi {
  const HuangJi({
    required this.yuan,
    required this.hui,
    required this.yun,
    required this.shi,
    required this.yearInYuan,
  });

  final int yuan;
  final int hui;
  final int yun;
  final int shi;
  final int yearInYuan;
}

/// 皇极经世推算
HuangJi buildHuangJi(int year) {
  const startYear = -2357;
  final diff = year - startYear;
  final yuan = diff ~/ 129600 + 1;
  final inYuan = diff % 129600;
  final hui = inYuan ~/ 10800 + 1;
  final yun = (inYuan % 10800) ~/ 360 + 1;
  final shi = (inYuan % 360) ~/ 30 + 1;
  return HuangJi(
    yuan: yuan,
    hui: hui,
    yun: yun,
    shi: shi,
    yearInYuan: inYuan,
  );
}

/// 皇极经世 → 通用结果
ShushuResult huangJiResult(HuangJi h, {required int year}) {
  return ShushuResult(
    kind: 'huangji',
    title: '皇极经世',
    headline: '$year 年 · 第${h.yuan}元 第${h.hui}会',
    subtitle: '第${h.yun}运 第${h.shi}世',
    sections: [
      ShushuSection(
        title: '元会运世',
        rows: [
          ShushuRow('元', '第 ${h.yuan} 元', accent: true),
          ShushuRow('会', '第 ${h.hui} 会'),
          ShushuRow('运', '第 ${h.yun} 运'),
          ShushuRow('世', '第 ${h.shi} 世'),
          ShushuRow('元内年数', '${h.yearInYuan}'),
        ],
        note: '1 元 12 会、1 会 30 运、1 运 12 世、1 世 30 年。',
      ),
    ],
    disclaimer: '以公元前 2357 年为元起点，属通行取法。'
        '皇极经世另有以卦气值年的细法，本页只出元会运世。',
    aiContext: {
      'year': year,
      'yuan': h.yuan,
      'hui': h.hui,
      'yun': h.yun,
      'shi': h.shi,
    },
  );
}

// ===========================================================================
// 五、黄历（建除十二神 + 二十八宿）
// ===========================================================================

/// 建除十二值日
const List<String> kJianChu = [
  '建', '除', '满', '平', '定', '执', '破', '危', '成', '收', '开', '闭',
];

/// 二十八宿（自角宿起）
const List<String> k28Mansions = [
  '角', '亢', '氐', '房', '心', '尾', '箕',
  '斗', '牛', '女', '虚', '危', '室', '壁',
  '奎', '娄', '胃', '昴', '毕', '觜', '参',
  '井', '鬼', '柳', '星', '张', '翼', '轸',
];

/// 黄历结果
class HuangLiDay {
  const HuangLiDay({
    required this.dateLabel,
    required this.ganZhi,
    required this.jianChu,
    required this.mansion,
    required this.yi,
    required this.ji,
  });

  final String dateLabel;
  final String ganZhi;
  final String jianChu;
  final String mansion;
  final List<String> yi;
  final List<String> ji;
}

/// 建除十二神：日支与月建同支为「建」，依次顺推。
String jianChuOf({required int monthBranch, required int dayBranch}) {
  final idx = fixIndex(dayBranch - monthBranch, 12);
  return kJianChu[idx];
}

/// 二十八宿值日：以 1900-01-01 为角宿起算的通行近似。
String mansionOf(DateTime date) {
  final base = DateTime.utc(1900, 1, 1);
  final days = date.difference(base).inDays;
  return k28Mansions[fixIndex(days, 28)];
}

/// 建除对应的宜忌（精简版：只取通用条目，不做法事类细目）
const Map<String, List<String>> _yiOfJianChu = {
  '建': ['出行', '上任', '祈福'],
  '除': ['除服', '疗病', '扫舍'],
  '满': ['祭祀', '修造', '开市'],
  '平': ['修饰垣墙', '平治道涂'],
  '定': ['冠笄', '嫁娶', '安床'],
  '执': ['捕捉', '纳畜', '造屋'],
  '破': ['破屋', '坏垣', '求医'],
  '危': ['安床', '纳畜'],
  '成': ['嫁娶', '开市', '入学'],
  '收': ['纳财', '捕捉', '进人口'],
  '开': ['开市', '出行', '求财'],
  '闭': ['筑堤', '埋穴', '塞穴'],
};

const Map<String, List<String>> _jiOfJianChu = {
  '建': ['动土', '开仓'],
  '除': ['出行', '嫁娶'],
  '满': ['服药', '栽种'],
  '平': ['开渠', '栽种'],
  '定': ['诉讼', '出行'],
  '执': ['开市', '移徙'],
  '破': ['嫁娶', '开市'],
  '危': ['登高', '行船'],
  '成': ['诉讼'],
  '收': ['开仓', '安葬'],
  '开': ['安葬', '破土'],
  '闭': ['开市', '出行'],
};

/// 黄历排布
ShushuResult huangLiResult(HuangLiDay d) {
  return ShushuResult(
    kind: 'huangli',
    title: '黄历',
    headline: '${d.dateLabel} · ${d.ganZhi}日',
    subtitle: '建除${d.jianChu}日 · ${d.mansion}宿',
    sections: [
      ShushuSection(
        title: '日课',
        rows: [
          ShushuRow('公历', d.dateLabel),
          ShushuRow('日干支', d.ganZhi, accent: true),
          ShushuRow('建除', '${d.jianChu}日'),
          ShushuRow('值宿', '${d.mansion}宿'),
        ],
      ),
      ShushuSection(
        title: '宜',
        rows: [ShushuRow('宜', d.yi.isEmpty ? '诸事不宜' : d.yi.join(' · '))],
      ),
      ShushuSection(
        title: '忌',
        rows: [ShushuRow('忌', d.ji.isEmpty ? '无' : d.ji.join(' · '))],
      ),
    ],
    disclaimer: '建除按日支与月建推，宜忌取通用条目。'
        '完整黄历还要看神煞、彭祖百忌、冲煞，本页不作择日依据。',
    aiContext: {
      'date': d.dateLabel,
      'ganZhi': d.ganZhi,
      'jianChu': d.jianChu,
      'mansion': d.mansion,
      'yi': d.yi,
      'ji': d.ji,
    },
  );
}

/// 组装黄历日课
HuangLiDay buildHuangLiDay({
  required DateTime date,
  required String ganZhi,
  required int monthBranch,
  required int dayBranch,
}) {
  final jc = jianChuOf(monthBranch: monthBranch, dayBranch: dayBranch);
  return HuangLiDay(
    dateLabel: '${date.year}-${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}',
    ganZhi: ganZhi,
    jianChu: jc,
    mansion: mansionOf(date),
    yi: _yiOfJianChu[jc] ?? const [],
    ji: _jiOfJianChu[jc] ?? const [],
  );
}
