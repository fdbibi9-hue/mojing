/// 新手引导、大白话提示与错误翻译（支持云端 remote-config 的 copy 字段热更新）。
///
/// 服务端在 `app-remote-config.json` 的 `copy` 中配置同名键即可实时覆盖，
/// 未配置或断网时全部回退本地默认值。
library;

import 'dart:async';
import 'dart:io';

import '../remote/api_client.dart';
import 'remote_config.dart';

class MjUxCopy {
  MjUxCopy._();

  static String _pick(String key, String fallback) {
    final map = RemoteConfigService.instance.config.copy;
    final raw = map[key];
    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return fallback;
  }

  // ---- 首页引导与三盘大白话 ----
  static String get homeGuideTitle =>
      _pick('ux.homeGuideTitle', '第一次用墨荆？3 步就能上手');
  static String get homeGuideBody => _pick(
        'ux.homeGuideBody',
        '点上方「开始排盘」填好出生日期就能出盘；往下滑可直接看今日黄历、切换三大主盘，或回看历史记录。',
      );
  static String get homePanZiwei => _pick(
        'ux.homePanZiwei',
        '看性格特质、大运起伏与感情人际，宫位细节最丰富',
      );
  static String get homePanBazi => _pick(
        'ux.homePanBazi',
        '看五行喜忌、事业财运与流年节奏，上手最快',
      );
  static String get homePanVedic => _pick(
        'ux.homePanVedic',
        '古印度星盘体系，侧重人生阶段与星曜行运',
      );
  static String get homeEmptyRecordsTitle =>
      _pick('ux.homeEmptyRecordsTitle', '还没有排盘记录');
  static String get homeEmptyRecordsBody => _pick(
        'ux.homeEmptyRecordsBody',
        '点上方「开始排盘」填好出生时间，就能生成你的第一张命盘，之后随时都能回来复看。',
      );

  // ---- 解读页新手提示与耗时说明 ----
  static String get interpretGuideTitle =>
      _pick('ux.interpretGuideTitle', '放心切换档位，不会自动扣积分');
  static String get interpretGuideBody => _pick(
        'ux.interpretGuideBody',
        '点下方按钮才会真正开始解读：「本地摘要」免费且断网可用；「快速」与「完整」由 AI 生成，会按按钮标注消耗对应积分。',
      );
  static String get interpretQuickWait => _pick(
        'ux.interpretQuickWait',
        '快速解读不少于 1000 字，通常需要 15～40 秒，请稍候。',
      );
  static String get interpretFullWait => _pick(
        'ux.interpretFullWait',
        '完整解读内容较长（不少于 5000 字），通常需要 1～3 分钟，请耐心等待。',
      );
  static String get loginNeededForAi => _pick(
        'ux.loginNeededForAi',
        '登录后就能使用 AI 解读、云端同步与每日签到；不登录也可以先免费看「本地摘要」。',
      );
  static String get pointsInsufficientTip => _pick(
        'ux.pointsInsufficientTip',
        '当前积分不够本次解读，可先去「每日黄历」签到领积分，或前往积分充值。',
      );
  static String get modelGroupLockedTip => _pick(
        'ux.modelGroupLockedTip',
        '该模型属于未解锁群组，可切换免费模型，或点此前往解锁对应模型群组。',
      );

  // ---- 画质与特效 · 掉帧温和提示 ----
  static String get jankSuggestTitle => _pick(
        'ux.jankSuggestTitle',
        '检测到画面有点卡，要不要降低一档特效让它更流畅？',
      );
  static String get jankAutoDowngraded => _pick(
        'ux.jankAutoDowngraded',
        '检测到画面有点卡，已自动降低一档特效以保持流畅',
      );
  static String get jankLoweredDone => _pick(
        'ux.jankLoweredDone',
        '已降低一档特效，画面会更流畅',
      );

  // ---- 模型介绍与黄历 ----
  static String get modelIntroTip => _pick(
        'ux.modelIntroTip',
        '不知道选哪个模型？直接用默认的「智能推荐」就行，系统会自动按当前解读场景为你挑最合适的。',
      );
  static String get almanacPersonTip => _pick(
        'ux.almanacPersonTip',
        '选一位已排盘的命主，就能看到专属于他的今日个人运势与未来趋势曲线。',
      );

  // ---- 本地结论卡（标题 / 按钮 / 兜底提示，可热更新）----
  static String get conclusionTitleDefault =>
      _pick('ux.conclusionTitleDefault', '先看结论');
  static String get conclusionTitleBazi =>
      _pick('ux.conclusionTitleBazi', '八字 · 先看结论');
  static String get conclusionTitleZiwei =>
      _pick('ux.conclusionTitleZiwei', '紫微 · 先看结论');
  static String get conclusionTitleVedic =>
      _pick('ux.conclusionTitleVedic', '吠陀 · 先看结论');
  static String get conclusionTitleAlmanac =>
      _pick('ux.conclusionTitleAlmanac', '黄历 · 先看结论');
  static String get conclusionTitleHeming =>
      _pick('ux.conclusionTitleHeming', '合盘 · 先看结论');
  static String get conclusionTitleLot =>
      _pick('ux.conclusionTitleLot', '灵签 · 先看结论');
  static String get conclusionTitleBuqua =>
      _pick('ux.conclusionTitleBuqua', '卜卦 · 先看结论');
  static String get conclusionGuideButton =>
      _pick('ux.conclusionGuideButton', '带我看懂这张盘');
  static String get conclusionFallbackTip => _pick(
        'ux.conclusionFallbackTip',
        '下面还有更细的说明，可对照自己的情况来看',
      );
  static String get birthUnknownTimeHelp => _pick(
        'ux.birthUnknownTimeHelp',
        '不确定具体几点也没关系：先按子时（夜里 23 点到凌晨 1 点）排出一张可用的盘，大部分结论仍有参考价值；'
        '以后若能问到大概时段（比如「大概下午」），再回来改时间即可。'
        '如果填写了出生地，下面会显示「真太阳时」（按当地太阳位置校正的时间），比普通钟表更贴近传统排盘习惯。',
      );
  static String get todayOverviewTitle =>
      _pick('ux.todayOverviewTitle', '今日概览');
  static String get todayOverviewSubtitle => _pick(
        'ux.todayOverviewSubtitle',
        '免费即时生成 · 一眼看懂今天怎么安排',
      );
  static String get comprehensiveEmptyCta => _pick(
        'ux.comprehensiveEmptyCta',
        '立即去排盘（免费 · 无需注册）',
      );
  static String get knowledgeEasternLabel =>
      _pick('ux.knowledgeEasternLabel', '东方命理');
  static String get knowledgeWesternLabel =>
      _pick('ux.knowledgeWesternLabel', '西洋占星');

  /// 把底层异常翻译成普通用户能看懂的白话提示。
  static String friendlyError(
    Object error, {
    String fallback = '操作暂时没有成功，请点「重试」再试一次。',
  }) =>
      friendlyErrorText(error, fallback: fallback);
}

/// 把底层异常翻译成小白能看懂的大白话，并给出可执行建议。
String friendlyErrorText(Object error, {String fallback = '操作暂时没有成功，请点「重试」再试一次。'}) {
  if (error is MjApiException) {
    try {
      final m = RegExp(r'"message"\s*:\s*"([^"]+)"').firstMatch(error.body);
      if (m != null && m.group(1)!.trim().isNotEmpty) {
        return m.group(1)!.trim();
      }
      final e = RegExp(r'"error"\s*:\s*"([^"]+)"').firstMatch(error.body);
      if (e != null && e.group(1)!.trim().isNotEmpty) {
        final raw = e.group(1)!.trim();
        if (!raw.contains('Exception') && !raw.contains('Error:')) return raw;
      }
    } catch (_) {}
    if (error.statusCode == 401) return '登录状态已过期，请重新登录后再试。';
    if (error.statusCode == 402) return '当前积分不足，请先签到领取积分或前往充值。';
    if (error.statusCode == 403) return '当前账号暂无权限使用此功能，可先登录或解锁对应模型群组。';
    if (error.statusCode == 404) return '请求的内容暂时找不到，请返回上一页刷新试试。';
    if (error.statusCode == 429) return '操作有点频繁，请稍等几秒再试。';
    if (error.statusCode >= 500) return '服务这会儿有点忙，请稍等片刻后点「重试」。';
    return fallback;
  }
  if (error is TimeoutException) {
    return '网络响应超时了，请检查网络是否通畅后点「重试」。';
  }
  if (error is SocketException || error is HandshakeException || error is HttpException) {
    return '当前网络连接不太稳定，请确认已联网后点「重试」。';
  }
  final s = '$error';
  if (s.contains('SocketException') || s.contains('Failed host lookup')) {
    return '网络暂时连不上，请检查手机网络后点「重试」。';
  }
  if (s.contains('TimeoutException') || s.contains('timed out')) {
    return '网络等待超时了，请点「重试」再试一次。';
  }
  return fallback;
}
