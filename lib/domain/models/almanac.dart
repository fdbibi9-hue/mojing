/// 每日黄历领域模型：与 `/api/almanac/today` 字段一一对应。
library;

/// 下一节气。
class AlmanacSolarTermNext {
  const AlmanacSolarTermNext({required this.name, required this.date});

  final String name;
  final String date;

  factory AlmanacSolarTermNext.fromJson(Map<String, dynamic>? j) =>
      AlmanacSolarTermNext(
        name: '${j?['name'] ?? ''}',
        date: '${j?['date'] ?? ''}',
      );

  Map<String, dynamic> toJson() => {'name': name, 'date': date};
}

/// 节气：当日所属 + 下一节气。
class AlmanacSolarTerm {
  const AlmanacSolarTerm({required this.current, required this.next});

  final String current;
  final AlmanacSolarTermNext next;

  factory AlmanacSolarTerm.fromJson(Map<String, dynamic>? j) => AlmanacSolarTerm(
        current: '${j?['current'] ?? ''}',
        next: AlmanacSolarTermNext.fromJson(
          j?['next'] is Map ? Map<String, dynamic>.from(j!['next'] as Map) : null,
        ),
      );

  Map<String, dynamic> toJson() => {
        'current': current,
        'next': next.toJson(),
      };
}

/// 五神方位。
class AlmanacDirections {
  const AlmanacDirections({
    required this.xi,
    required this.fu,
    required this.cai,
    required this.yangGui,
    required this.yinGui,
  });

  final String xi;
  final String fu;
  final String cai;
  final String yangGui;
  final String yinGui;

  factory AlmanacDirections.fromJson(Map<String, dynamic>? j) =>
      AlmanacDirections(
        xi: '${j?['xi'] ?? ''}',
        fu: '${j?['fu'] ?? ''}',
        cai: '${j?['cai'] ?? ''}',
        yangGui: '${j?['yangGui'] ?? ''}',
        yinGui: '${j?['yinGui'] ?? ''}',
      );

  Map<String, dynamic> toJson() => {
        'xi': xi,
        'fu': fu,
        'cai': cai,
        'yangGui': yangGui,
        'yinGui': yinGui,
      };
}

/// 一个时辰。
class AlmanacHour {
  const AlmanacHour({
    required this.name,
    required this.zhi,
    required this.range,
    required this.ganZhi,
    required this.luck,
    required this.tianShen,
    required this.tianShenType,
    required this.chongSha,
    required this.suitable,
    required this.avoid,
  });

  final String name;
  final String zhi;
  final String range;
  final String ganZhi;
  final String luck;
  final String tianShen;
  final String tianShenType;
  final String chongSha;
  final List<String> suitable;
  final List<String> avoid;

  factory AlmanacHour.fromJson(Map<String, dynamic> j) => AlmanacHour(
        name: '${j['name'] ?? ''}',
        zhi: '${j['zhi'] ?? ''}',
        range: '${j['range'] ?? ''}',
        ganZhi: '${j['ganZhi'] ?? ''}',
        luck: '${j['luck'] ?? ''}',
        tianShen: '${j['tianShen'] ?? ''}',
        tianShenType: '${j['tianShenType'] ?? ''}',
        chongSha: '${j['chongSha'] ?? ''}',
        suitable: _strList(j['suitable']),
        avoid: _strList(j['avoid']),
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'zhi': zhi,
        'range': range,
        'ganZhi': ganZhi,
        'luck': luck,
        'tianShen': tianShen,
        'tianShenType': tianShenType,
        'chongSha': chongSha,
        'suitable': suitable,
        'avoid': avoid,
      };
}

/// 完整一日黄历。
class AlmanacDay {
  const AlmanacDay({
    required this.date,
    required this.weekday,
    required this.lunarDate,
    required this.lunarMonthDay,
    required this.zodiac,
    required this.yearPillar,
    required this.monthPillar,
    required this.dayPillar,
    required this.solarTerm,
    required this.dayFortune,
    required this.fortuneScore,
    required this.fortuneSummary,
    required this.suitable,
    required this.avoid,
    required this.zhiShen,
    required this.zhiShenName,
    required this.zhiShenType,
    required this.jianChu,
    required this.xiu,
    required this.naYin,
    required this.chongSha,
    required this.pengZu,
    required this.taiShen,
    required this.jiShen,
    required this.xiongSha,
    required this.directions,
    required this.hours,
    required this.festivals,
    required this.updatedAt,
    this.offline = false,
  });

  final String date;
  final String weekday;
  final String lunarDate;
  final String lunarMonthDay;
  final String zodiac;
  final String yearPillar;
  final String monthPillar;
  final String dayPillar;
  final AlmanacSolarTerm solarTerm;
  final String dayFortune;
  final int fortuneScore;
  final String fortuneSummary;
  final List<String> suitable;
  final List<String> avoid;
  final String zhiShen;
  final String zhiShenName;
  final String zhiShenType;
  final String jianChu;
  final String xiu;
  final String naYin;
  final String chongSha;
  final String pengZu;
  final String taiShen;
  final List<String> jiShen;
  final List<String> xiongSha;
  final AlmanacDirections directions;
  final List<AlmanacHour> hours;
  final List<String> festivals;
  final String updatedAt;
  final bool offline;

  String get pillarsLine => '$yearPillar年 $monthPillar月 $dayPillar日';

  factory AlmanacDay.fromJson(Map<String, dynamic> j, {bool offline = false}) {
    final hoursRaw = j['hours'];
    return AlmanacDay(
      date: '${j['date'] ?? ''}',
      weekday: '${j['weekday'] ?? ''}',
      lunarDate: '${j['lunarDate'] ?? ''}',
      lunarMonthDay: '${j['lunarMonthDay'] ?? ''}',
      zodiac: '${j['zodiac'] ?? ''}',
      yearPillar: '${j['yearPillar'] ?? ''}',
      monthPillar: '${j['monthPillar'] ?? ''}',
      dayPillar: '${j['dayPillar'] ?? ''}',
      solarTerm: AlmanacSolarTerm.fromJson(
        j['solarTerm'] is Map
            ? Map<String, dynamic>.from(j['solarTerm'] as Map)
            : null,
      ),
      dayFortune: '${j['dayFortune'] ?? '平'}',
      fortuneScore: _asInt(j['fortuneScore'], 50).clamp(0, 100),
      fortuneSummary: '${j['fortuneSummary'] ?? ''}',
      suitable: _strList(j['suitable']),
      avoid: _strList(j['avoid']),
      zhiShen: '${j['zhiShen'] ?? ''}',
      zhiShenName: '${j['zhiShenName'] ?? ''}',
      zhiShenType: '${j['zhiShenType'] ?? ''}',
      jianChu: '${j['jianChu'] ?? ''}',
      xiu: '${j['xiu'] ?? ''}',
      naYin: '${j['naYin'] ?? ''}',
      chongSha: '${j['chongSha'] ?? ''}',
      pengZu: '${j['pengZu'] ?? ''}',
      taiShen: '${j['taiShen'] ?? ''}',
      jiShen: _strList(j['jiShen']),
      xiongSha: _strList(j['xiongSha']),
      directions: AlmanacDirections.fromJson(
        j['directions'] is Map
            ? Map<String, dynamic>.from(j['directions'] as Map)
            : null,
      ),
      hours: [
        if (hoursRaw is List)
          for (final h in hoursRaw)
            if (h is Map) AlmanacHour.fromJson(Map<String, dynamic>.from(h)),
      ],
      festivals: _strList(j['festivals']),
      updatedAt: '${j['updatedAt'] ?? ''}',
      offline: offline || j['offline'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'weekday': weekday,
        'lunarDate': lunarDate,
        'lunarMonthDay': lunarMonthDay,
        'zodiac': zodiac,
        'yearPillar': yearPillar,
        'monthPillar': monthPillar,
        'dayPillar': dayPillar,
        'solarTerm': solarTerm.toJson(),
        'dayFortune': dayFortune,
        'fortuneScore': fortuneScore,
        'fortuneSummary': fortuneSummary,
        'suitable': suitable,
        'avoid': avoid,
        'zhiShen': zhiShen,
        'zhiShenName': zhiShenName,
        'zhiShenType': zhiShenType,
        'jianChu': jianChu,
        'xiu': xiu,
        'naYin': naYin,
        'chongSha': chongSha,
        'pengZu': pengZu,
        'taiShen': taiShen,
        'jiShen': jiShen,
        'xiongSha': xiongSha,
        'directions': directions.toJson(),
        'hours': [for (final h in hours) h.toJson()],
        'festivals': festivals,
        'updatedAt': updatedAt,
        'offline': offline,
      };

  AlmanacDay copyWith({bool? offline}) => AlmanacDay(
        date: date,
        weekday: weekday,
        lunarDate: lunarDate,
        lunarMonthDay: lunarMonthDay,
        zodiac: zodiac,
        yearPillar: yearPillar,
        monthPillar: monthPillar,
        dayPillar: dayPillar,
        solarTerm: solarTerm,
        dayFortune: dayFortune,
        fortuneScore: fortuneScore,
        fortuneSummary: fortuneSummary,
        suitable: suitable,
        avoid: avoid,
        zhiShen: zhiShen,
        zhiShenName: zhiShenName,
        zhiShenType: zhiShenType,
        jianChu: jianChu,
        xiu: xiu,
        naYin: naYin,
        chongSha: chongSha,
        pengZu: pengZu,
        taiShen: taiShen,
        jiShen: jiShen,
        xiongSha: xiongSha,
        directions: directions,
        hours: hours,
        festivals: festivals,
        updatedAt: updatedAt,
        offline: offline ?? this.offline,
      );

  /// 一键复制用的纯文本。
  String toPlainText() {
    final buf = StringBuffer()
      ..writeln('墨荆每日黄历')
      ..writeln('$date $weekday')
      ..writeln('$lunarDate · 属$zodiac')
      ..writeln(pillarsLine)
      ..writeln('吉凶：$dayFortune  评分：$fortuneScore')
      ..writeln(fortuneSummary)
      ..writeln('宜：${suitable.join('、')}')
      ..writeln('忌：${avoid.join('、')}')
      ..writeln('值神：$zhiShen  建除：$jianChu  星宿：$xiu')
      ..writeln('纳音：$naYin  冲煞：$chongSha')
      ..writeln('彭祖：$pengZu')
      ..writeln('胎神：$taiShen')
      ..writeln('吉神：${jiShen.join('、')}')
      ..writeln('凶煞：${xiongSha.join('、')}')
      ..writeln(
        '方位：喜${directions.xi} 福${directions.fu} 财${directions.cai} '
        '阳贵${directions.yangGui} 阴贵${directions.yinGui}',
      );
    if (solarTerm.current.isNotEmpty) {
      buf.writeln('节气：${solarTerm.current}');
    }
    if (solarTerm.next.name.isNotEmpty) {
      buf.writeln('下一节气：${solarTerm.next.name} ${solarTerm.next.date}');
    }
    if (festivals.isNotEmpty) buf.writeln('节日：${festivals.join('、')}');
    if (offline) buf.writeln('（离线推演）');
    return buf.toString().trim();
  }
}

/// 择吉事项与黄历「宜」条目的对应。
const Map<String, List<String>> kLuckyActivityAliases = {
  '嫁娶': ['嫁娶', '订盟', '纳采', '结婚', '订婚'],
  '搬家': ['移徙', '入宅', '搬家', '搬移', '迁徙'],
  '开业': ['开市', '开业', '开张', '开仓'],
  '签约': ['立券', '交易', '签约', '订盟', '纳财'],
  '出行': ['出行'],
  '动土': ['动土', '起基'],
  '祈福': ['祈福', '祭祀', '斋醮'],
  '安床': ['安床'],
  '装修': ['修造', '装修', '修饰垣墙', '盖屋', '修门'],
  '纳财': ['纳财', '求财', '开市', '收财'],
};

const List<String> kLuckyActivities = [
  '嫁娶',
  '搬家',
  '开业',
  '签约',
  '出行',
  '动土',
  '祈福',
  '安床',
  '装修',
  '纳财',
];

/// 某日是否适合该事项：宜中命中别名，且忌中未直接禁止该事项。
bool almanacMatchesActivity(AlmanacDay day, String activity) {
  final aliases = kLuckyActivityAliases[activity] ?? [activity];
  final yiHit = day.suitable.any(aliases.contains);
  if (!yiHit) return false;
  if (day.avoid.contains(activity)) return false;
  if (aliases.any(day.avoid.contains) && !day.suitable.contains(activity)) {
    // 宜里只有近义、忌里却写了近义时仍排除
    if (aliases.any((a) => day.avoid.contains(a) && !day.suitable.contains(a))) {
      return false;
    }
  }
  return true;
}

/// 未来若干日按事项筛选，评分高者优先，同分按日期。
List<AlmanacDay> filterLuckyDays(
  List<AlmanacDay> days,
  String activity,
) {
  final hit = [
    for (final d in days)
      if (almanacMatchesActivity(d, activity)) d,
  ];
  hit.sort((a, b) {
    final s = b.fortuneScore.compareTo(a.fortuneScore);
    if (s != 0) return s;
    return a.date.compareTo(b.date);
  });
  return hit;
}

/// 北京时间（UTC+8）。
DateTime beijingNow([DateTime? now]) {
  final utc = (now ?? DateTime.now()).toUtc();
  return utc.add(const Duration(hours: 8));
}

String beijingYmd([DateTime? now]) {
  final d = beijingNow(now);
  return formatYmd(d);
}

String formatYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime parseYmd(String ymd) {
  final p = ymd.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

/// 北京时刻对应的时辰地支索引 0-11（子=0）。23 点起为子时。
int beijingHourBranch([DateTime? now]) {
  final h = beijingNow(now).hour;
  if (h == 23 || h == 0) return 0;
  return (h + 1) ~/ 2;
}

List<String> _strList(dynamic raw) {
  if (raw is! List) return const [];
  return [for (final e in raw) '$e'];
}

int _asInt(dynamic v, int fallback) {
  if (v is int) return v;
  if (v is num) return v.round();
  return int.tryParse('$v') ?? fallback;
}
