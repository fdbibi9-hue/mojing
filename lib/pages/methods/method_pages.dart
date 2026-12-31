/// 墨荆 · 逐门独立页面路由（v1.7.6）。
///
/// 每一门术数都有自己独立的页面文件与页面骨架（见本目录下的 *\_page.dart），
/// 不再共用一套带风格参数的通用工作台外壳。
library;

import 'package:flutter/material.dart';

import '../../engine/types.dart';
import '../shushu_workbench_page.dart';
import 'method_chrome.dart';
import 'liuyao_page.dart';
import 'meihua_page.dart';
import 'qimen_page.dart';
import 'daliuren_page.dart';
import 'taiyi_page.dart';
import 'jinkou_page.dart';
import 'xiaoliuren_page.dart';
import 'bazi_reverse_page.dart';
import 'astrology_page.dart';
import 'qizheng_page.dart';
import 'qizheng_bu_page.dart';
import 'huangli_page.dart';
import 'huangji_page.dart';
import 'wuyun_page.dart';
import 'xuankong_page.dart';
import 'bazhai_page.dart';
import 'xiangshu_page.dart';
import 'xiangtu_page.dart';
import 'tarot_page.dart';
import 'lenormand_page.dart';
import 'lingqian_page.dart';
import 'mbti_page.dart';
import 'name_page.dart';
import 'heluo_page.dart';
import 'yizhangjing_page.dart';
import 'chenggu_page.dart';
import 'numerology_page.dart';
import 'rune_page.dart';
import 'dice_page.dart';
import 'ask_page.dart';
import 'dream_page.dart';
import 'mianxiang_page.dart';
import 'shouxiang_page.dart';
import 'cezi_page.dart';
import 'mengzhan_page.dart';
import 'kabbalah_page.dart';
import 'west_palm_page.dart';
import 'west_face_page.dart';
import 'symbol_page.dart';
import 'crystal_page.dart';
import 'sky_page.dart';
import 'horary_astro_page.dart';
import 'cup_page.dart';
import 'candle_page.dart';
import 'electional_page.dart';

Widget buildMethodPage(
  String id, {
  String? trial,
  BirthInfo? initialBirth,
  DateTime? initialMoment,
  int? initialHourBranch,
  String? initialQuestion,
  bool autoCast = false,
}) {
  final page = _buildMethodPageInner(id, trial: trial);
  if (initialBirth == null &&
      initialMoment == null &&
      initialHourBranch == null &&
      (initialQuestion == null || initialQuestion.isEmpty) &&
      !autoCast) {
    return page;
  }
  return MjMethodPrefillScope(
    prefill: MjMethodPrefill(
      initialBirth: initialBirth,
      initialMoment: initialMoment,
      initialHourBranch: initialHourBranch,
      initialQuestion: initialQuestion,
      autoCast: autoCast,
    ),
    child: page,
  );
}

Widget _buildMethodPageInner(String id, {String? trial}) {
  switch (id) {
    case 'liuyao':
      return LiuyaoMethodPage(trial: trial);
    case 'meihua':
      return MeihuaMethodPage(trial: trial);
    case 'qimen':
      return QimenMethodPage(trial: trial);
    case 'daliuren':
      return DaliurenMethodPage(trial: trial);
    case 'taiyi':
      return TaiyiMethodPage(trial: trial);
    case 'jinkou':
      return JinkouMethodPage(trial: trial);
    case 'xiaoliuren':
      return XiaoliurenMethodPage(trial: trial);
    case 'bazi-reverse':
      return BaziReverseMethodPage(trial: trial);
    case 'astrology':
      return AstrologyMethodPage(trial: trial);
    case 'qizheng':
      return QizhengMethodPage(trial: trial);
    case 'qizheng-bu':
      return QizhengBuMethodPage(trial: trial);
    case 'huangli':
      return HuangliMethodPage(trial: trial);
    case 'huangji':
      return HuangjiMethodPage(trial: trial);
    case 'wuyun':
      return WuyunMethodPage(trial: trial);
    case 'xuankong':
      return XuankongMethodPage(trial: trial);
    case 'bazhai':
      return BazhaiMethodPage(trial: trial);
    case 'xiangshu':
      return XiangshuMethodPage(trial: trial);
    case 'xiangtu':
      return XiangtuMethodPage(trial: trial);
    case 'tarot':
      return TarotMethodPage(trial: trial);
    case 'lenormand':
      return LenormandMethodPage(trial: trial);
    case 'lingqian':
      return LingqianMethodPage(trial: trial);
    case 'mbti':
      return MbtiMethodPage(trial: trial);
    case 'name':
      return NameMethodPage(trial: trial);
    case 'heluo':
      return HeluoMethodPage(trial: trial);
    case 'yizhangjing':
      return YizhangjingMethodPage(trial: trial);
    case 'chenggu':
      return ChengguMethodPage(trial: trial);
    case 'numerology':
      return NumerologyMethodPage(trial: trial);
    case 'rune':
      return RuneMethodPage(trial: trial);
    case 'dice':
      return DiceMethodPage(trial: trial);
    case 'ask':
      return AskMethodPage(trial: trial);
    case 'dream':
      return DreamMethodPage(trial: trial);
    case 'mianxiang':
      return MianxiangMethodPage(trial: trial);
    case 'shouxiang':
      return ShouxiangMethodPage(trial: trial);
    case 'cezi':
      return CeziMethodPage(trial: trial);
    case 'mengzhan':
      return MengzhanMethodPage(trial: trial);
    case 'kabbalah':
      return KabbalahMethodPage(trial: trial);
    case 'west-palm':
      return WestPalmMethodPage(trial: trial);
    case 'west-face':
      return WestFaceMethodPage(trial: trial);
    case 'symbol':
      return SymbolMethodPage(trial: trial);
    case 'crystal':
      return CrystalMethodPage(trial: trial);
    case 'sky':
      return SkyMethodPage(trial: trial);
    case 'horary-astro':
      return HoraryAstroMethodPage(trial: trial);
    case 'cup':
      return CupMethodPage(trial: trial);
    case 'candle':
      return CandleMethodPage(trial: trial);
    case 'electional':
      return ElectionalMethodPage(trial: trial);
    case 'geomancy':
      return MjMethodPage(id: id, fallbackName: '西方地占术', no: 48, header: MjMethodHeaderKind.atlas, trial: trial);
    case 'human_design':
      return MjMethodPage(id: id, fallbackName: '人类图', no: 49, header: MjMethodHeaderKind.arcBanner, trial: trial);
    case 'ogham':
      return MjMethodPage(id: id, fallbackName: '凯尔特欧甘', no: 50, header: MjMethodHeaderKind.sealRoll, trial: trial);
    case 'mayan_tzolkin':
      return MjMethodPage(id: id, fallbackName: '玛雅卓尔金历', no: 51, header: MjMethodHeaderKind.folio, trial: trial);
    case 'angel_numbers':
      return MjMethodPage(id: id, fallbackName: '天使数字', no: 52, header: MjMethodHeaderKind.tablet, trial: trial);
    case 'iching_west':
      return MjMethodPage(id: id, fallbackName: '易经西传', no: 53, header: MjMethodHeaderKind.folio, trial: trial);
    case 'pendulum':
      return MjMethodPage(id: id, fallbackName: '灵摆占卜', no: 54, header: MjMethodHeaderKind.sealRoll, trial: trial);
    case 'crystal_healing':
      return MjMethodPage(id: id, fallbackName: '水晶与脉轮', no: 55, header: MjMethodHeaderKind.atlas, trial: trial);
    case 'tasseography':
      return MjMethodPage(id: id, fallbackName: '茶叶咖啡渣', no: 56, header: MjMethodHeaderKind.tablet, trial: trial);
    case 'tieban':
      return MjMethodPage(id: id, fallbackName: '铁板神数', no: 57, header: MjMethodHeaderKind.folio, trial: trial);
    case 'jiemeng':
      return MjMethodPage(id: id, fallbackName: '周公解梦', no: 58, header: MjMethodHeaderKind.sealRoll, trial: trial);
    case 'face':
      return MjMethodPage(id: id, fallbackName: '面相手相', no: 59, header: MjMethodHeaderKind.atlas, trial: trial);
    default:
      return ShushuWorkbenchPage(id: id, trial: trial);
  }
}
