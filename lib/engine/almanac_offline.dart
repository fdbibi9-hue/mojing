/// 离线黄历推演：`defaultLunarBridge` 取农历与节气口径干支，
/// 再以 lunar 包补齐建除、值神、宜忌、时辰与方位。
library;

import 'package:lunar/lunar.dart';

import '../domain/models/almanac.dart';
import 'lunar_impl.dart';

const List<String> _hourNames = [
  '子时', '丑时', '寅时', '卯时', '辰时', '巳时',
  '午时', '未时', '申时', '酉时', '戌时', '亥时',
];

const List<String> _hourZhi = [
  '子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥',
];

const List<String> _hourRange = [
  '23:00-01:00',
  '01:00-03:00',
  '03:00-05:00',
  '05:00-07:00',
  '07:00-09:00',
  '09:00-11:00',
  '11:00-13:00',
  '13:00-15:00',
  '15:00-17:00',
  '17:00-19:00',
  '19:00-21:00',
  '21:00-23:00',
];

const List<String> _stems = [
  '甲', '乙', '丙', '丁', '戊', '己', '庚', '辛', '壬', '癸',
];

const List<String> _branches = [
  '子', '丑', '寅', '卯', '辰', '巳', '午', '未', '申', '酉', '戌', '亥',
];

/// 用本地历法生成一日可用黄历，并标记 [AlmanacDay.offline]。
AlmanacDay buildOfflineAlmanac(DateTime date) {
  final y = date.year;
  final m = date.month;
  final d = date.day;
  final snap = defaultLunarBridge.fromSolar(y, m, d, 0);
  final solar = Solar.fromYmd(y, m, d);
  final lunar = solar.getLunar();

  final yearPillar =
      '${_stems[snap.baziYearStem]}${_branches[snap.baziYearBranch]}';
  final monthPillar =
      '${_stems[snap.baziMonthStem]}${_branches[snap.baziMonthBranch]}';
  final dayPillar =
      '${_stems[snap.dayStemIndex]}${_branches[snap.dayBranchIndex]}';

  final lunarMonthDay =
      '${lunar.getMonthInChinese()}月${lunar.getDayInChinese()}';
  final lunarDate = '${lunar.getYearInGanZhi()}年 $lunarMonthDay';

  String currentTerm = snap.jieQiName ?? '';
  if (currentTerm.isEmpty) {
    try {
      currentTerm = lunar.getJieQi();
    } catch (_) {}
  }
  String nextName = '';
  String nextDate = '';
  try {
    final next = lunar.getNextJieQi(true);
    nextName = next.getName();
    nextDate = next.getSolar().toYmd();
  } catch (_) {}

  final yi = _safeList(lunar.getDayYi);
  final ji = _safeList(lunar.getDayJi);
  final tianShen = _safeStr(lunar.getDayTianShen);
  final tianShenType = _safeStr(lunar.getDayTianShenType);
  final tianShenLuck = _safeStr(lunar.getDayTianShenLuck);
  final jianChu = _safeStr(lunar.getZhiXing);
  final xiuLuck = _safeStr(lunar.getXiuLuck);
  final xiu =
      '${_safeStr(lunar.getXiu)}日${_safeStr(lunar.getAnimal)}（$xiuLuck）';

  final hours = <AlmanacHour>[];
  List<LunarTime> times = const [];
  try {
    times = lunar.getTimes();
  } catch (_) {}
  // getTimes() 首项是 0 点，其后 12 时辰从 1 点起；子时取 0 点那条。
  for (var i = 0; i < 12; i++) {
    LunarTime? t;
    if (times.isNotEmpty) {
      t = i == 0 ? times.first : (i < times.length ? times[i] : null);
    }
    hours.add(_hourOf(i, t, lunar));
  }

  final score = _score(
    huangDao: tianShenType == '黄道',
    jianChu: jianChu,
    xiuLuck: xiuLuck,
    yi: yi.length,
    ji: ji.length,
  );
  final fortune = _fortuneOf(score);
  final summary = _summary(
    fortune: fortune,
    tianShen: tianShen,
    tianShenType: tianShenType,
    tianShenLuck: tianShenLuck,
    jianChu: jianChu,
  );

  final festivals = <String>{
    ..._safeList(lunar.getFestivals),
    ..._safeList(solar.getFestivals),
  }.toList();

  return AlmanacDay(
    date: formatYmd(DateTime(y, m, d)),
    weekday: '星期${solar.getWeekInChinese()}',
    lunarDate: lunarDate,
    lunarMonthDay: lunarMonthDay,
    zodiac: _safeStr(lunar.getYearShengXiaoByLiChun).isEmpty
        ? _safeStr(lunar.getYearShengXiao)
        : lunar.getYearShengXiaoByLiChun(),
    yearPillar: yearPillar,
    monthPillar: monthPillar,
    dayPillar: dayPillar,
    solarTerm: AlmanacSolarTerm(
      current: currentTerm,
      next: AlmanacSolarTermNext(name: nextName, date: nextDate),
    ),
    dayFortune: fortune,
    fortuneScore: score,
    fortuneSummary: summary,
    suitable: yi,
    avoid: ji,
    zhiShen: tianShen.isEmpty
        ? ''
        : '$tianShen（$tianShenType·$tianShenLuck）',
    zhiShenName: tianShen,
    zhiShenType: tianShenType,
    jianChu: jianChu,
    xiu: xiu,
    naYin: _safeStr(lunar.getDayNaYin),
    chongSha:
        '冲${_safeStr(lunar.getDayChongDesc)} 煞${_safeStr(lunar.getDaySha)}',
    pengZu: '${_safeStr(lunar.getPengZuGan)} ${_safeStr(lunar.getPengZuZhi)}'
        .trim(),
    taiShen: _safeStr(lunar.getDayPositionTai),
    jiShen: _safeList(lunar.getDayJiShen),
    xiongSha: _safeList(lunar.getDayXiongSha),
    directions: AlmanacDirections(
      xi: _safeStr(lunar.getDayPositionXiDesc),
      fu: _safeStr(lunar.getDayPositionFuDesc),
      cai: _safeStr(lunar.getDayPositionCaiDesc),
      yangGui: _safeStr(lunar.getDayPositionYangGuiDesc),
      yinGui: _safeStr(lunar.getDayPositionYinGuiDesc),
    ),
    hours: hours,
    festivals: festivals,
    updatedAt: DateTime.now().toUtc().toIso8601String(),
    offline: true,
  );
}

/// 从 [start] 起连续 [days] 天的离线黄历（含当日）。
List<AlmanacDay> buildOfflineAlmanacRange(DateTime start, {int days = 30}) {
  return [
    for (var i = 0; i < days; i++)
      buildOfflineAlmanac(DateTime(start.year, start.month, start.day + i)),
  ];
}

AlmanacHour _hourOf(int i, LunarTime? t, Lunar lunar) {
  String ganZhi = '';
  String luck = '平';
  String tianShen = '';
  String tianShenType = '';
  String chongSha = '';
  List<String> yi = const [];
  List<String> ji = const [];
  if (t != null) {
    ganZhi = _safeStr(t.getGanZhi);
    tianShen = _safeStr(t.getTianShen);
    tianShenType = _safeStr(t.getTianShenType);
    luck = _safeStr(t.getTianShenLuck);
    chongSha = '冲${_safeStr(t.getChongDesc)} 煞${_safeStr(t.getSha)}';
    yi = _safeList(t.getYi);
    ji = _safeList(t.getJi);
  } else {
    try {
      final hourLunar = Solar.fromYmdHms(
        lunar.getSolar().getYear(),
        lunar.getSolar().getMonth(),
        lunar.getSolar().getDay(),
        i == 0 ? 0 : i * 2 - 1,
        0,
        0,
      ).getLunar();
      ganZhi = hourLunar.getTimeInGanZhi();
      tianShen = hourLunar.getTimeTianShen();
      tianShenType = hourLunar.getTimeTianShenType();
      luck = hourLunar.getTimeTianShenLuck();
      chongSha =
          '冲${hourLunar.getTimeChongDesc()} 煞${hourLunar.getTimeSha()}';
      yi = hourLunar.getTimeYi();
      ji = hourLunar.getTimeJi();
    } catch (_) {}
  }
  return AlmanacHour(
    name: _hourNames[i],
    zhi: _hourZhi[i],
    range: _hourRange[i],
    ganZhi: ganZhi,
    luck: luck.isEmpty ? '平' : luck,
    tianShen: tianShen,
    tianShenType: tianShenType,
    chongSha: chongSha,
    suitable: yi,
    avoid: ji,
  );
}

int _score({
  required bool huangDao,
  required String jianChu,
  required String xiuLuck,
  required int yi,
  required int ji,
}) {
  var s = 52;
  s += huangDao ? 22 : -16;
  s += switch (jianChu) {
    '成' || '开' => 12,
    '定' || '执' => 6,
    '建' || '满' || '平' || '收' => 0,
    '除' || '危' => -4,
    '破' || '闭' => -14,
    _ => 0,
  };
  s += xiuLuck == '吉' ? 6 : (xiuLuck == '凶' ? -6 : 0);
  s += (yi.clamp(0, 10) - ji.clamp(0, 10));
  return s.clamp(0, 100);
}

String _fortuneOf(int score) {
  if (score >= 85) return '大吉';
  if (score >= 70) return '中吉';
  if (score >= 50) return '平';
  if (score >= 35) return '小凶';
  return '凶';
}

String _summary({
  required String fortune,
  required String tianShen,
  required String tianShenType,
  required String tianShenLuck,
  required String jianChu,
}) {
  final shen = tianShen.isEmpty ? '值神未明' : '$tianShen$tianShenType';
  return switch (fortune) {
    '大吉' => '今日$shen值日，建除为「$jianChu」，诸事较顺，宜把握时机推进要事。',
    '中吉' => '今日$shen值日，建除为「$jianChu」，大体平稳向好，可办日常要务。',
    '平' => '今日$shen值日，建除为「$jianChu」，吉凶相抵，宜守常、忌躁进。',
    '小凶' => '今日$shen值日，建除为「$jianChu」，小有阻滞，宜谨慎行事、避免争执。',
    _ =>
      '今日$shen值日（$tianShenLuck），建除为「$jianChu」，忌动大事，宜修身养性、复盘整理。',
  };
}

String _safeStr(String Function() read) {
  try {
    return read();
  } catch (_) {
    return '';
  }
}

List<String> _safeList(List<String> Function() read) {
  try {
    return read();
  } catch (_) {
    return const [];
  }
}
