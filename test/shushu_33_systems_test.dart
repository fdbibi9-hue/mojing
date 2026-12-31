/// 2.7.2 核心目标三：33 种术数均有独立本地排盘逻辑。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/data/catalog.dart';
import 'package:mojing_app/engine/bazi/bazi_engine.dart';
import 'package:mojing_app/engine/iztro/chart_builder.dart';
import 'package:mojing_app/engine/lunar_impl.dart';
import 'package:mojing_app/engine/shushu/astro_arts.dart';
import 'package:mojing_app/engine/shushu/calendar_arts.dart';
import 'package:mojing_app/engine/shushu/cards.dart';
import 'package:mojing_app/engine/shushu/eastern_extended.dart';
import 'package:mojing_app/engine/shushu/folk_arts.dart';
import 'package:mojing_app/engine/shushu/guides.dart';
import 'package:mojing_app/engine/shushu/hexagram.dart';
import 'package:mojing_app/engine/shushu/misc_arts.dart';
import 'package:mojing_app/engine/shushu/models.dart';
import 'package:mojing_app/engine/shushu/qimen.dart';
import 'package:mojing_app/engine/shushu/registry.dart';
import 'package:mojing_app/engine/shushu/western_extended.dart';
import 'package:mojing_app/engine/shushu/western_lifestyle.dart';
import 'package:mojing_app/engine/types.dart';
import 'package:mojing_app/engine/vedic/vedic_engine.dart';

const _west17 = [
  'tarot',
  'astrology',
  'lenormand',
  'rune',
  'numerology',
  'dice',
  'vedic',
  'kabbalah',
  'geomancy',
  'human_design',
  'ogham',
  'mayan_tzolkin',
  'angel_numbers',
  'iching_west',
  'pendulum',
  'crystal_healing',
  'tasseography',
];

const _east16 = [
  'ziwei',
  'bazi',
  'qimen',
  'daliuren',
  'taiyi',
  'liuyao',
  'meihua',
  'huangli',
  'huangji',
  'chenggu',
  'name',
  'bazhai',
  'tieban',
  'cezi',
  'face',
  'jiemeng',
];

const _sampleBirth = BirthInfo(
  year: 1990,
  month: 5,
  day: 17,
  hour: 5,
  gender: 'male',
  name: '测试',
  longitude: 104.07,
  origInput: OrigInput(
    year: 1990,
    month: 5,
    day: 17,
    clockHour: 10,
    clockMinute: 30,
  ),
);

void _expectChart(ShushuResult r, String id) {
  expect(r.kind, anyOf(id, 'mianxiang', 'shouxiang', 'face'));
  expect(r.headline.trim(), isNotEmpty, reason: '$id 缺主结论');
  expect(r.sections, isNotEmpty, reason: '$id 缺盘面区块');
  final hasGuide = r.sections.any((s) => s.title == kGuideTitle);
  expect(
    hasGuide || shushuHowToGuide(r.kind) != null,
    isTrue,
    reason: '$id 缺少「怎么排出来 / 怎么看」白话说明',
  );
}

void main() {
  const lunar = LunarBridgeImpl();

  test('西玄 17 + 东玄 16 共 33 门，本地均可排盘', () {
    expect(_west17.toSet().length, 17);
    expect(_east16.toSet().length, 16);
    expect({..._west17, ..._east16}.length, 33);

    for (final id in [..._west17, ..._east16]) {
      if (id == 'ziwei' || id == 'bazi' || id == 'vedic') continue;
      final def = shushuById(id);
      expect(def, isNotNull, reason: '$id 未注册');
      expect(def!.aiOnly, isFalse, reason: '$id 仍被标成纯 AI');
    }
    expect(shushuById('zeji')?.id, 'huangli');
    expect(shushuById('xingming')?.id, 'name');
    expect(shushuById('xuankong'), isNotNull);
    expect(shushuById('xuankong')!.aiOnly, isFalse);
  });

  test('知识库 / 目录路由全部指向本门，不再跳到别的术数', () {
    const routes = {
      '/tarot': 'tarot',
      '/astrology': 'astrology',
      '/lenormand': 'lenormand',
      '/rune': 'rune',
      '/runes': 'rune',
      '/numerology': 'numerology',
      '/dice': 'dice',
      '/astro_dice': 'dice',
      '/kabbalah': 'kabbalah',
      '/geomancy': 'geomancy',
      '/human_design': 'human_design',
      '/ogham': 'ogham',
      '/mayan_tzolkin': 'mayan_tzolkin',
      '/angel_numbers': 'angel_numbers',
      '/iching_west': 'iching_west',
      '/pendulum': 'pendulum',
      '/crystal_healing': 'crystal_healing',
      '/tasseography': 'tasseography',
      '/qimen': 'qimen',
      '/daliuren': 'daliuren',
      '/taiyi': 'taiyi',
      '/liuyao': 'liuyao',
      '/meihua': 'meihua',
      '/huangli': 'huangli',
      '/zeji': 'huangli',
      '/huangji': 'huangji',
      '/chenggu': 'chenggu',
      '/name': 'name',
      '/xingming': 'name',
      '/bazhai': 'bazhai',
      '/xuankong': 'xuankong',
      '/tieban': 'tieban',
      '/cezi': 'cezi',
      '/face': 'face',
      '/mianxiang': 'mianxiang',
      '/shouxiang': 'shouxiang',
      '/jiemeng': 'jiemeng',
    };
    for (final e in routes.entries) {
      expect(kRouteToWorkbenchId[e.key], e.value, reason: '${e.key} 分发错误');
    }
    expect(kSystems.any((s) => s.route == '/geomancy'), isTrue);
    expect(kSystems.any((s) => s.route == '/human_design'), isTrue);
    expect(kSystems.any((s) => s.route == '/tieban'), isTrue);
    expect(kSystems.any((s) => s.route == '/jiemeng'), isTrue);
  });

  group('西玄 17 门排盘', () {
    test('塔罗 / 雷诺曼 / 卢恩 / 骰子', () {
      _expectChart(
        drawTarot(spread: kTarotSpreads[1], seed: 42, question: '问'),
        'tarot',
      );
      _expectChart(drawLenormand(count: 3, seed: 7, question: '问'), 'lenormand');
      _expectChart(runeCast(seed: 9, question: '问'), 'rune');
      _expectChart(diceCast(seed: 11, question: '问'), 'dice');
    });

    test('西洋占星 / 生命灵数', () {
      final utc = DateTime.utc(1990, 5, 17, 2, 30);
      _expectChart(
        westernResult(buildWestern(utc: utc, latitude: 30.67, longitude: 104.07), dateLabel: '1990-05-17'),
        'astrology',
      );
      _expectChart(
        numerology(date: DateTime(1990, 5, 17), label: '1990-05-17'),
        'numerology',
      );
    });

    test('吠陀占星排出九曜与大运', () {
      final chart = VedicEngine.build(_sampleBirth, now: DateTime(2026, 1, 1));
      expect(chart.grahas, isNotEmpty);
      expect(chart.currentDashaLine, isNotEmpty);
    });

    test('卡巴拉生命之树：十质点与路径', () {
      final r = kabbalahTree(birth: DateTime(1990, 5, 17), name: '测试');
      _expectChart(r, 'kabbalah');
      expect(r.aiContext['dominant'], inInclusiveRange(1, 10));
      expect(r.sections.any((s) => s.title.contains('十质点')), isTrue);
    });

    test('西方地占术：15 宫奇偶守恒，裁决卦必为偶数卦', () {
      for (var seed = 1; seed <= 40; seed++) {
        final r = geomancyCast(seed: seed * 97, question: '问');
        expect(r.aiContext['judgeEven'], isTrue, reason: 'seed $seed 裁决卦不是偶数卦');
        expect((r.aiContext['houses'] as List).length, 15);
      }
      // 手工母卦：全奇 Via → 转置后女卦仍为 Via，裁决卦 Populus（偶）
      final via = const GeomancyFigure(1, 1, 1, 1);
      final shield = buildGeomancyShield([via, via, via, via]);
      expect(shield.judge.isEvenFigure, isTrue);
      expect(geomancyNameOf(shield.judge).$1, 'Populus');
      _expectChart(geomancyResult(shield, question: '校验'), 'geomancy');
    });

    test('人类图：64 闸门黄道映射与五大类型', () {
      expect(hdGateLineOf(302.0), (41, 1));
      expect(hdGateLineOf(307.625), (19, 1));
      expect(hdGateLineOf(223.25).$1, 1); // 天蝎 13°15′ = 闸门 1
      for (var g in kHdGateOrder) {
        expect(g, inInclusiveRange(1, 64));
      }
      expect(kHdGateOrder.toSet().length, 64);
      expect(kHdChannels.length, 36);
      expect(kHdCenters.length, 9);

      final utc = DateTime.utc(1990, 5, 17, 2, 30);
      final chart = buildHumanDesign(birthUtc: utc);
      expect(
        ['显示者', '生产者', '显示生产者', '投射者', '反映者'].contains(chart.type),
        isTrue,
      );
      expect(chart.profile, matches(RegExp(r'^[1-6]/[1-6]$')));
      final r = humanDesignFromBirth(
        birthLocal: DateTime(1990, 5, 17, 10, 30),
        longitude: 104.07,
      );
      _expectChart(r, 'human_design');
      expect(r.aiContext['type'], chart.type);
    });

    test('欧甘 20 枝不放回', () {
      final r = oghamCast(seed: 123, count: 3, question: '问');
      _expectChart(r, 'ogham');
      expect(r.cards.length, 3);
      expect(r.cards.map((c) => c.name).toSet().length, 3);
    });

    test('玛雅卓尔金历 GMT 584283：2012-12-21 = Kin 160 · 4 Ahau 黄太阳', () {
      expect(gregorianToJdn(2012, 12, 21), 2456283);
      expect(gregorianToJdn(2000, 1, 1), 2451545);
      final k = tzolkinOf(2012, 12, 21);
      expect(k.kin, 160);
      expect(k.tone, 4);
      expect(k.seal, 20);
      expect(k.sealName, 'Ahau');
      expect(k.sealPlain, '太阳');
      expect(k.colorName, '黄');
      final r = mayanTzolkin(date: DateTime(2012, 12, 21));
      _expectChart(r, 'mayan_tzolkin');
      expect(r.headline, contains('Kin 160'));
      expect(r.disclaimer, contains('GMT 584283'));
    });

    test('天使数字：重复、镜像、递增、主数字', () {
      final a = angelNumbers(raw: '111');
      expect(a.aiContext['repeating'], isTrue);
      expect(a.aiContext['root'], 3);
      _expectChart(a, 'angel_numbers');
      expect(angelNumbers(raw: '1221').aiContext['mirror'], isTrue);
      expect(angelNumbers(raw: '1234').aiContext['ascending'], isTrue);
      expect(angelNumbers(raw: '11').aiContext['master'], isTrue);
    });

    test('易经西传：6/7/8/9 成爻，动爻出变卦', () {
      final r = ichingWestCast(coinSums: [7, 8, 9, 6, 7, 8], question: '问');
      _expectChart(r, 'iching_west');
      expect(r.lines.length, 6);
      expect(r.lines.where((l) => l.moving).length, 2);
      expect(r.aiContext['moving'], [3, 4]);
    });
  });

  group('西玄生活 3 门', () {
    test('灵摆四类摆向', () {
      final r = pendulumCast(question: '这件事现在推进合适吗？', seed: 5);
      _expectChart(r, 'pendulum');
      expect(
        ['clockwise', 'counterclockwise', 'horizontal', 'vertical']
            .contains(r.aiContext['swing']),
        isTrue,
      );
    });

    test('水晶脉轮按主题定位，文案不用蓝色', () {
      final r = crystalHealing(theme: '焦虑失眠不安全');
      _expectChart(r, 'crystal_healing');
      expect(r.aiContext['lead'], 'root');
      expect(r.headline.toLowerCase().contains('blue'), isFalse);
      expect(r.headline.contains('蓝'), isFalse);
    });

    test('茶渣 36 符号与三区', () {
      final r = tasseography(description: '山 桥 鸟');
      _expectChart(r, 'tasseography');
      expect(r.headline, contains('山'));
      final empty = tasseography(description: '', seed: 3);
      expect((empty.aiContext['symbols'] as List).length, 3);
    });
  });

  group('东玄 16 门排盘', () {
    test('紫微 / 八字 / 奇门 / 大六壬 / 太乙', () {
      final now = DateTime(2026, 6, 1);
      final zw = generateChart(_sampleBirth, lunar: lunar, now: now);
      expect(zw.palaces.length, 12);

      final bz = BaziEngine.build(_sampleBirth, lunar: lunar, now: now);
      expect(bz.fourPillars.length, 4);

      final snap = lunar.fromSolar(1990, 5, 17, 5);
      final jq = snap.jieQiName ?? '冬至';
      _expectChart(
        qiMenResult(
          buildQiMen(
            jieQi: jq,
            dayGanZhiIndex: 0,
            hourStemIndex: snap.hourStemIndex,
            hourBranchIndex: 5,
          ),
          dateLabel: '1990-05-17',
        ),
        'qimen',
      );

      final utc = DateTime.utc(1990, 5, 17, 2);
      _expectChart(
        daLiuRenResult(
          buildDaLiuRen(
            utc: utc,
            dayStem: snap.dayStemIndex,
            dayBranch: snap.dayBranchIndex,
            hourBranch: 5,
          ),
          dateLabel: '1990-05-17',
        ),
        'daliuren',
      );
      _expectChart(
        taiYiResult(buildTaiYi(year: 1990, dayOfYear: 137), dateLabel: '1990-05-17'),
        'taiyi',
      );
    });

    test('六爻 / 梅花 / 黄历 / 皇极 / 称骨 / 五格', () {
      _expectChart(
        sixYaoResult(
          cast: castSixYao(
            yangLines: const [true, false, true, true, false, true],
            moving: {3},
            dayStem: 0,
            questionDateLabel: '1990-05-17',
          ),
          dateLabel: '1990-05-17',
        ),
        'liuyao',
      );
      final snap = lunar.fromSolar(1990, 5, 17, 5);
      _expectChart(
        meihuaByTime(
          yearBranch: snap.yearBranchIndex,
          lunarMonth: snap.lunarMonth.abs(),
          lunarDay: snap.lunarDay,
          hourBranch: 5,
          dateLabel: '1990-05-17',
        ),
        'meihua',
      );
      _expectChart(
        huangLiResult(
          buildHuangLiDay(
            date: DateTime(1990, 5, 17),
            ganZhi: '甲子',
            monthBranch: snap.baziMonthBranch,
            dayBranch: snap.dayBranchIndex,
          ),
        ),
        'huangli',
      );
      _expectChart(huangJiResult(buildHuangJi(1990), year: 1990), 'huangji');
      _expectChart(
        chengGu(
          yearStem: snap.baziYearStem,
          yearBranch: snap.baziYearBranch,
          lunarMonth: snap.lunarMonth.abs(),
          lunarDay: snap.lunarDay,
          hourBranch: 5,
          birthLabel: '1990-5-17 巳时',
        ),
        'chenggu',
      );
      _expectChart(
        nameWuGe(surnameStrokes: [11], givenStrokes: [3], displayName: '张三'),
        'name',
      );
    });

    test('八宅与玄空分别返回各自盘面，坐山按八卦换算', () {
      expect(mountainToBaGua('子'), '坎');
      expect(mountainToBaGua('午'), '离');
      expect(mountainToBaGua('乾'), '乾');
      final bz = baZhaiResult(birthYear: 1990, gender: 'male', houseSitting: mountainToBaGua('子'));
      expect(bz.kind, 'bazhai');
      expect(bz.title, '八宅');
      _expectChart(bz, 'bazhai');

      final xk = xuanKongResult(
        buildXuanKong(yun: 9, sittingMountain: '子', facingMountain: '午'),
        houseLabel: '坐子向午',
      );
      expect(xk.kind, 'xuankong');
      expect(xk.title, '玄空飞星');
      expect(xk.kind, isNot(bz.kind));
    });

    test('铁板神数太玄数口诀：甲己子午九、巳亥加四', () {
      expect(taiXuanStem(0), 9); // 甲
      expect(taiXuanStem(5), 9); // 己
      expect(taiXuanBranch(0), 9); // 子
      expect(taiXuanBranch(6), 9); // 午
      expect(taiXuanBranch(5), 4); // 巳
      expect(taiXuanBranch(11), 4); // 亥
      final snap = lunar.fromSolar(1990, 5, 17, 5);
      final r = tieBanShenShu(
        yearStem: snap.baziYearStem,
        yearBranch: snap.baziYearBranch,
        monthStem: snap.baziMonthStem,
        monthBranch: snap.baziMonthBranch,
        dayStem: snap.dayStemIndex,
        dayBranch: snap.dayBranchIndex,
        hourStem: snap.hourStemIndex,
        hourBranch: 5,
        male: true,
        birthLabel: '1990-5-17 巳时',
        clockHour: 10,
        clockMinute: 30,
        hasClock: true,
      );
      _expectChart(r, 'tieban');
      expect(r.aiContext['total'], greaterThan(0));
      expect(r.disclaimer, contains('万二'));
    });

    test('测字笔画五行与梅花起卦', () {
      expect(strokeCountOf('木').strokes, 4);
      expect(strokeCountOf('木').estimated, isFalse);
      expect(wuxingOfStrokeCount(4), '火');
      expect(strokeCountOf('一').strokes, 1);
      expect(wuxingOfStrokeCount(1), '木');
      expect(strokeCountOf('好').strokes, 6);
      expect(wuxingOfStrokeCount(6), '土');
      final r = ceziCast(character: '木', question: '事业', hourBranch: 0);
      _expectChart(r, 'cezi');
      expect(r.aiContext['strokes'], 4);
      expect(r.aiContext['wuxing'], '火');
      expect(r.lines.length, 6);
    });

    test('面相手相结构化盘兼容 face / mianxiang / shouxiang', () {
      final face = faceChart(description: '额头宽广 鼻梁挺直', kind: 'face');
      _expectChart(face, 'face');
      expect(face.kind, anyOf('face', 'mianxiang'));
      final palm = faceChart(description: '掌厚指长 生命线深长', kind: 'palm');
      expect(palm.kind, anyOf('shouxiang', 'face'));
      final empty = faceChart(description: '', kind: 'face');
      expect(empty.headline, contains('三停'));
    });

    test('周公解梦五行分类', () {
      final r = jiemengCast(dream: '梦见飞翔又掉牙', hourBranch: 0);
      _expectChart(r, 'jiemeng');
      expect(r.aiContext['hits'], isNotEmpty);
      expect(shushuById('jiemeng')!.aiOnly, isFalse);
      expect(shushuById('mengzhan')!.aiOnly, isFalse);
    });
  });

  test('33 门均有白话导读可取', () {
    for (final id in [
      ..._west17,
      ..._east16,
      'xuankong',
      'mianxiang',
      'shouxiang',
      'zeji',
      'mengzhan',
    ]) {
      expect(
        shushuHowToGuide(id),
        isNotNull,
        reason: '$id 缺导读',
      );
    }
  });
}
