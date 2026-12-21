/// 系统画质与液态玻璃 —— 与网页端同一套策略。
///
/// 网页端口径（`lib/client/device-profile.ts` + `components/DevicePerfSetting.tsx`
/// + `components/liquid-glass/GlassSettings.tsx`），本端照搬：
///
/// **画质**：7 档 + 自动。检测只给 high / mid / low 三档，
/// **自动 = 检测档位再降三档**（网页原话「自动模式在检测档位基础上降三档」）。
/// 手动选择优先于自动。
///
/// **帧率上限**：自动 / 30 / 60 / 120 / 无限制。自动按当前档位取：
/// 低三档 30，其余 60，且不超过屏幕刷新率。
///
/// **液态玻璃**：四个滑杆——玻璃不透明度、色散强度、弹性强度、统一圆角；
/// 只存本机，不上传。
///
/// 各档位关掉什么，与网页 CSS 一致：
///   low / minimal / ultralow —— 关模糊、关阴影、关动画、关柔光、按压不变形
///   mid                      —— 模糊轻轻降档（基准 σ 16，随强度缩放）
///   high / ultra / extreme   —— 全效果（基准 σ 22，随强度缩放）
library;

import 'dart:io' show Platform;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../app_flavor.dart';

/// 画质档位（顺序与网页 TIER_ORDER 一致）
enum PerfTier { ultralow, minimal, low, mid, high, ultra, extreme }

extension PerfTierX on PerfTier {
  String get label => switch (this) {
        PerfTier.ultralow => '超低画质',
        PerfTier.minimal => '极低画质',
        PerfTier.low => '低画质',
        PerfTier.mid => '中画质',
        PerfTier.high => '高画质',
        PerfTier.ultra => '超高画质',
        PerfTier.extreme => '极高画质',
      };

  /// 选项卡下的说明（与网页 QUALITY_OPTIONS.desc 一致）
  String get desc => switch (this) {
        PerfTier.ultralow => '纯静态，关星空/模糊/阴影/动画',
        PerfTier.minimal => '关星空/模糊/动画，很省电',
        PerfTier.low => '去毛玻璃与动画，省电',
        PerfTier.mid => '保留主要效果，日常推荐',
        PerfTier.high => '全部模糊、光影与动画',
        PerfTier.ultra => '更多星空粒子，全特效',
        PerfTier.extreme => '最多星空粒子，全特效拉满',
      };

  static PerfTier? byName(String name) {
    for (final t in PerfTier.values) {
      if (t.name == name) return t;
    }
    return null;
  }
}

/// 自动模式在检测档位基础上降三档（高→极低、中/低→超低，最低档封底）
const int kAutoDowngradeSteps = 3;

PerfTier downgradeTier(PerfTier t, [int steps = kAutoDowngradeSteps]) {
  final i = PerfTier.values.indexOf(t);
  return PerfTier.values[math.max(0, i - math.max(0, steps))];
}

/// 特效自动适配：在已生效的档位基础上再降一档（高→中、中→低、低→极低）。
/// 自动画质先降三档，再由本规则在降档后的档位上取特效强度，绝不回读检测档位，
/// 避免把已关闭的模糊/动画/柔光重新打开。
const int kAutoEffectDowngradeSteps = 1;

PerfTier autoEffectTierFor(PerfTier base) =>
    downgradeTier(base, kAutoEffectDowngradeSteps);

/// 特效自动档位的有效强度 0–1：中档 0.68 / 高档 0.90；低三档由 [_fxOn] 统一关闭。
double autoEffectStrengthFor(PerfTier effectTier) => switch (effectTier) {
      PerfTier.ultralow => 0.0,
      PerfTier.minimal => 0.0,
      PerfTier.low => 0.35,
      PerfTier.mid => 0.68,
      PerfTier.high => 0.90,
      PerfTier.ultra => 0.97,
      PerfTier.extreme => 1.0,
    };

/// 自动模式的帧率上限：默认 60 帧（用户 2026-12-14 拍板，不再随档位降到 30）
const int kDefaultFps = 60;

/// 帧率上限选项（-1 = 自动，0 = 无限制）
const List<(int, String, String)> kFpsOptions = [
  (-1, '自动', '默认 60 帧'),
  (30, '30 帧', '省电'),
  (60, '60 帧', '常规'),
  (120, '120 帧', '高刷屏'),
  (0, '无限制', '跟随屏幕'),
];

String fpsLabel(int fps) => fps == 0 ? '无限制' : '$fps 帧';

/// 液态玻璃外观（网页 STORAGE_KEY: mojing-liquid-glass-v1）
class GlassSettings {
  const GlassSettings({
    this.opacity = 0.85,
    this.dispersion = 0.60,
    this.elasticity = 0.70,
    this.radius = 24,
    this.strength = 0.80,
    this.autoAdapt = true,
  });

  /// 玻璃不透明度 0.50–1
  final double opacity;

  /// 色散强度 0–1
  final double dispersion;

  /// 弹性强度 0–1
  final double elasticity;

  /// 统一圆角 8–36
  final double radius;

  /// 液态玻璃「全特效」总强度 0–1：统一缩放模糊/高光/色散/折射光带/内阴影。
  /// [autoAdapt] 为 true 时忽略此值，改由画质档位自动推导（低三档为 0）。
  final double strength;

  /// 自动适配：按当前画质档位自动决定强度（低三档关特效 / 中档半开 / 高档全开）
  final bool autoAdapt;

  static const GlassSettings defaults = GlassSettings();

  static double _clamp(double v, double lo, double hi, double fallback) =>
      v.isFinite ? v.clamp(lo, hi) : fallback;

  GlassSettings copyWith({
    double? opacity,
    double? dispersion,
    double? elasticity,
    double? radius,
    double? strength,
    bool? autoAdapt,
  }) =>
      GlassSettings(
        opacity: _clamp(opacity ?? this.opacity, 0.5, 1, 0.85),
        dispersion: _clamp(dispersion ?? this.dispersion, 0, 1, 0.6),
        elasticity: _clamp(elasticity ?? this.elasticity, 0, 1, 0.7),
        radius: _clamp(radius ?? this.radius, 8, 36, 24),
        strength: _clamp(strength ?? this.strength, 0, 1, 0.8),
        autoAdapt: autoAdapt ?? this.autoAdapt,
      );

  Map<String, dynamic> toJson() => {
        'opacity': opacity,
        'dispersion': dispersion,
        'elasticity': elasticity,
        'radius': radius,
        'strength': strength,
        'autoAdapt': autoAdapt,
      };

  factory GlassSettings.fromJson(Map<String, dynamic> j) => GlassSettings(
        opacity: _clamp((j['opacity'] as num?)?.toDouble() ?? 0.85, 0.5, 1, 0.85),
        dispersion:
            _clamp((j['dispersion'] as num?)?.toDouble() ?? 0.6, 0, 1, 0.6),
        elasticity:
            _clamp((j['elasticity'] as num?)?.toDouble() ?? 0.7, 0, 1, 0.7),
        radius: _clamp((j['radius'] as num?)?.toDouble() ?? 24, 8, 36, 24),
        strength: _clamp((j['strength'] as num?)?.toDouble() ?? 0.8, 0, 1, 0.8),
        autoAdapt: j['autoAdapt'] is bool ? j['autoAdapt'] as bool : true,
      );
}

/// 本机信息（只取原生能拿到的；芯片 / GPU 原生无公开接口，标「未公开」）
class DeviceProfile {
  const DeviceProfile({
    required this.kind,
    required this.osName,
    required this.osVersion,
    this.model = '',
    required this.cores,
    required this.width,
    required this.height,
    required this.dpr,
    required this.refreshHz,
    required this.screenMode,
    required this.score,
    required this.tier,
    required this.reasons,
  });

  final String kind;
  final String osName;
  final String osVersion;

  /// 机型（Android 的 operatingSystemVersion 首段就是型号，如 GLA-AL00）
  final String model;
  final int cores;
  final double width;
  final double height;
  final double dpr;
  final double refreshHz;
  final String screenMode;
  final int score;

  /// 检测档位：只会是 high / mid / low
  final PerfTier tier;
  final List<String> reasons;

  String get screenText {
    final physW = (width * dpr).round();
    final physH = (height * dpr).round();
    return '$physW×$physH（逻辑 ${width.round()}×${height.round()} @${dpr.toStringAsFixed(2)}x）';
  }

  String get line => [
        kind == 'tablet' ? '平板' : '手机',
        if (model.isNotEmpty) model,
        '$osName $osVersion',
        '$cores 核',
      ].join(' · ');
}

/// 屏幕分档（与网页 screenModeOf 同口径，只决定排版）
String screenModeOf(double width, double height) {
  final w = math.max(1, width.round());
  final h = math.max(1, height.round());
  final shortSide = math.min(w, h);
  if (w >= 1024 || (h >= 700 && shortSide >= 900)) return 'desktop';
  if (shortSide >= 600 || w >= 700) return 'tablet';
  if (w < 360) return 'compact';
  if (w < 430) return 'standard';
  if (w < 600) return 'large';
  return 'tablet';
}

const Map<String, String> kScreenModeLabel = {
  'compact': '紧凑小屏 · 单列',
  'standard': '标准手机 · 单列',
  'large': '大屏手机 · 单列',
  'tablet': '平板 · 宽版',
  'desktop': '桌面 · 多列',
};

/// 检测本机档位。打分口径与网页一致：基础 50，核数加减分；
/// 原生拿不到内存与 GPU，两项按「未公开」处理，不给高分也不重罚。
DeviceProfile detectProfile() {
  final view = ui.PlatformDispatcher.instance.views.first;
  final dpr = view.devicePixelRatio;
  final size = view.physicalSize / dpr;
  final width = size.width;
  final height = size.height;
  final cores = Platform.numberOfProcessors;
  final refreshHz = view.display.refreshRate > 0
      ? view.display.refreshRate
      : 60.0;

  var score = 50;
  final reasons = <String>[];
  if (cores >= 12) {
    score += 18;
  } else if (cores >= 8) {
    score += 14;
  } else if (cores >= 6) {
    score += 8;
  } else if (cores >= 4) {
    score += 2;
  } else if (cores >= 3) {
    score -= 4;
  } else {
    score -= 16;
  }
  reasons.add('$cores 核 CPU');

  // 原生无 GPU / 内存公开接口：按中端计，保守但不误判成软件渲染
  score += 8;
  reasons.add('GPU 与内存未公开，按中端计');

  if (math.min(width, height) <= 430 && dpr >= 3) {
    score -= 3;
    reasons.add('高像素密度小屏');
  }

  score = score.clamp(0, 100);
  final tier = score >= 76
      ? PerfTier.high
      : score >= 52
          ? PerfTier.mid
          : PerfTier.low;

  // Android：operatingSystemVersion 形如 "GLA-AL00 4.2.0.199(C00E182R3P5)"
  final rawVersion = Platform.operatingSystemVersion.trim();
  var model = '';
  var osVersion = rawVersion;
  final parts = rawVersion.split(RegExp(r'\s+'));
  if (parts.length >= 2 && RegExp(r'^[A-Za-z0-9-]{4,}$').hasMatch(parts.first)) {
    model = parts.first;
    osVersion = parts.sublist(1).join(' ');
  }

  final shortSide = math.min(width, height);
  return DeviceProfile(
    kind: shortSide >= 600 ? 'tablet' : 'phone',
    osName: Platform.operatingSystem == 'android' ? 'Android' : Platform.operatingSystem,
    osVersion: osVersion,
    model: model,
    cores: cores,
    width: width,
    height: height,
    dpr: dpr,
    refreshHz: refreshHz,
    screenMode: screenModeOf(width, height),
    score: score,
    tier: tier,
    reasons: reasons,
  );
}

/// 解析后的效果开关，供组件直接读
class PerfFlags {
  const PerfFlags({
    required this.tier,
    required this.fps,
    required this.glass,
    this.detectedTier,
    this.isAuto = true,
  });

  final PerfTier tier;

  /// 帧率上限（0 = 无限制）
  final int fps;
  final GlassSettings glass;

  /// 检测到的档位（自动模式下 tier 是它降三档的结果）
  final PerfTier? detectedTier;
  final bool isAuto;

  static const PerfFlags fallback = PerfFlags(
    tier: PerfTier.mid,
    fps: 60,
    glass: GlassSettings.defaults,
  );

  /// 低三档关掉的效果（手动档位语义，与网页 CSS 一致）
  bool get isLow => tier.index <= PerfTier.low.index;

  /// 是否处于「自动画质 + 已检测机型」。
  ///
  /// 注意：自动特效只能以「已降三档后的 tier」为基准再降，不能回退到检测档位；
  /// 否则检测高档在中低端机上会把已关闭的模糊/动画/柔光重新打开，自动降画质等于失效。
  bool get hasAutoEffect => isAuto && detectedTier != null;

  /// 当前生效的特效档位：自动 = 降档后的画质档位再降一档（绝不高于画质档位）；
  /// 手动/回退 = 画质档位本身。
  PerfTier get effectTier =>
      hasAutoEffect ? autoEffectTierFor(tier) : tier;

  /// 无特效构建（32 位版本）固定关闭所有特效。
  bool get noEffectsBuild => kNoEffectsBuild;

  /// 特效总开关：以实际生效的画质档位为准，低三档（超低/极低/低）一律关闭。
  /// 自动模式检测高/中/低档降三档后都会落到低三档，因此模糊/动画/柔光/按压变形全部关闭。
  bool get _fxOn => !kNoEffectsBuild && !isLow;

  bool get blurEnabled => _fxOn;

  /// 液态玻璃「全特效」有效强度 0–1。
  ///
  /// 自动适配（默认）：按生效档位（自动模式 = 检测档位降三档后再降一档）取强度，
  /// 中档 0.68 / 高 0.90 / 超高 0.97 / 极高 1.0；低三档直接为 0；
  /// 手动画质档位按档位映射；关闭自动适配则直接用滑杆 [GlassSettings.strength]。
  double get effectiveStrength {
    if (kNoEffectsBuild || !_fxOn) return 0;
    if (!glass.autoAdapt) return glass.strength;
    if (hasAutoEffect) return autoEffectStrengthFor(effectTier);
    return autoEffectStrengthFor(tier);
  }

  /// 全特效是否生效（强度 > 0 且特效开关打开）
  bool get glassFxEnabled => _fxOn && effectiveStrength > 0.01;

  /// 模糊半径：低特效档基准 12（轻量玻璃）、中 16、高及以上 22；随强度线性缩放
  double get blurSigma {
    if (kNoEffectsBuild) return 0;
    final base = switch (effectTier) {
      PerfTier.ultralow || PerfTier.minimal || PerfTier.low => 12.0,
      PerfTier.mid => 16.0,
      _ => 22.0,
    };
    return base * (0.55 + 0.45 * effectiveStrength);
  }

  bool get shadowsEnabled => _fxOn;
  bool get animationsEnabled => _fxOn;
  bool get glowEnabled => _fxOn;
  bool get pressScaleEnabled => _fxOn;

  /// 玻璃正面不透明度：默认 0.85 → 约 0.60 的暖墨玻璃，既透光又能压住文字底。
  double get glassFaceAlpha =>
      (0.18 + 0.50 * glass.opacity).clamp(0.20, 0.78);

  /// 色散强度 → 淡彩叠加比例（受总强度缩放）
  double get tintStrength => kNoEffectsBuild
      ? 0
      : (glass.dispersion / 0.6).clamp(0.0, 1.6) *
            (0.4 + 0.6 * effectiveStrength);

  /// 弹性强度 → 按压缩放（默认 0.70 对应 0.97，设计稿规定按压缩到 0.97）
  double get pressScale => kNoEffectsBuild
      ? 1
      : 1 - 0.03 * (glass.elasticity / 0.7).clamp(0.0, 1.4);

  /// 镜面高光 / 折射光带 / 色散描边的透明度系数（0–1）
  double get glassHighlight => kNoEffectsBuild
      ? 0
      : (0.35 + 0.65 * effectiveStrength).clamp(0.0, 1.0);
}

/// 画质 / 玻璃参数下发到组件树
class MjPerfScope extends InheritedWidget {
  const MjPerfScope({super.key, required this.flags, required super.child});

  final PerfFlags flags;

  static PerfFlags of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MjPerfScope>()?.flags ??
      PerfFlags.fallback;

  @override
  bool updateShouldNotify(MjPerfScope oldWidget) =>
      oldWidget.flags.tier != flags.tier ||
      oldWidget.flags.detectedTier != flags.detectedTier ||
      oldWidget.flags.isAuto != flags.isAuto ||
      oldWidget.flags.fps != flags.fps ||
      oldWidget.flags.glass.opacity != flags.glass.opacity ||
      oldWidget.flags.glass.dispersion != flags.glass.dispersion ||
      oldWidget.flags.glass.elasticity != flags.glass.elasticity ||
      oldWidget.flags.glass.radius != flags.glass.radius ||
      oldWidget.flags.glass.strength != flags.glass.strength ||
      oldWidget.flags.glass.autoAdapt != flags.glass.autoAdapt;
}
