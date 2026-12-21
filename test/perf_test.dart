/// 画质档位与液态玻璃参数：与网页端同口径的回归测试。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_flavor.dart';
import 'package:mojing_app/state/perf.dart';

void main() {
  // 32 位无特效版固定关闭液态玻璃与沉浸光感，特效档位用例仅适用于全特效构建。
  if (kNoEffectsBuild) {
    test('画质档位与液态玻璃参数', () {}, skip: '32 位无特效版固定关闭特效');
    return;
  }
  group('画质档位', () {
    test('自动 = 检测档位降三档', () {
      expect(kAutoDowngradeSteps, 3);
      expect(downgradeTier(PerfTier.high), PerfTier.minimal);
      expect(downgradeTier(PerfTier.mid), PerfTier.ultralow);
      expect(downgradeTier(PerfTier.low), PerfTier.ultralow);
      // 已到最低档不再降
      expect(downgradeTier(PerfTier.ultralow), PerfTier.ultralow);
    });

    test('自动帧率默认 60（不随档位降到 30）', () {
      expect(kDefaultFps, 60);
      expect(kFpsOptions.first.$1, -1);
      expect(kFpsOptions.first.$3, '默认 60 帧');
    });

    test('低三档关模糊/阴影/动画/柔光/按压变形', () {
      for (final t in [PerfTier.ultralow, PerfTier.minimal, PerfTier.low]) {
        final f = PerfFlags(tier: t, fps: 30, glass: GlassSettings.defaults);
        expect(f.blurEnabled, isFalse);
        expect(f.shadowsEnabled, isFalse);
        expect(f.animationsEnabled, isFalse);
        expect(f.glowEnabled, isFalse);
        expect(f.pressScaleEnabled, isFalse);
      }
      final mid = PerfFlags(tier: PerfTier.mid, fps: 60, glass: GlassSettings.defaults);
      expect(mid.blurEnabled, isTrue);
      expect(mid.blurSigma, closeTo(13.696, 0.01), reason: 'mid 档模糊降档（基准 16 × 强度 0.856）');
      final high = PerfFlags(tier: PerfTier.high, fps: 60, glass: GlassSettings.defaults);
      expect(high.blurSigma, closeTo(21.010, 0.01), reason: '高档全效果（基准 22 × 强度 0.955）');
    });

    test('七档文案与网页端一致', () {
      expect(PerfTier.values.map((t) => t.label).toList(), [
        '超低画质', '极低画质', '低画质', '中画质', '高画质', '超高画质', '极高画质',
      ]);
    });
  });

  group('液态玻璃', () {
    test('默认值 0.85 / 0.60 / 0.70 / 24px', () {
      const g = GlassSettings.defaults;
      expect(g.opacity, 0.85);
      expect(g.dispersion, 0.60);
      expect(g.elasticity, 0.70);
      expect(g.radius, 24);
    });

    test('取值越界被夹回区间', () {
      final g = const GlassSettings().copyWith(
        opacity: 9,
        dispersion: -1,
        elasticity: 5,
        radius: 100,
      );
      expect(g.opacity, 1);
      expect(g.dispersion, 0);
      expect(g.elasticity, 1);
      expect(g.radius, 36);
    });

    test('默认参数对应的按压缩放是 0.97', () {
      const f = PerfFlags(
        tier: PerfTier.high,
        fps: 60,
        glass: GlassSettings.defaults,
      );
      expect(f.pressScale, closeTo(0.97, 0.0001));
    });

    test('JSON 往返不丢值', () {
      const g = GlassSettings(opacity: 0.7, dispersion: 0.3, elasticity: 0.9, radius: 18);
      final back = GlassSettings.fromJson(g.toJson());
      expect(back.opacity, 0.7);
      expect(back.dispersion, 0.3);
      expect(back.elasticity, 0.9);
      expect(back.radius, 18);
    });
  });

  group('自动降画质必须真正生效', () {
    test('自动特效基准 = 已降档后的 tier 再降一档', () {
      expect(kAutoEffectDowngradeSteps, 1);
      expect(autoEffectTierFor(PerfTier.high), PerfTier.mid);
      expect(autoEffectTierFor(PerfTier.mid), PerfTier.low);
      expect(autoEffectTierFor(PerfTier.low), PerfTier.minimal);
    });

    test('自动模式检测 high / mid / low：降三档后模糊、动画、柔光全部关闭且强度为 0', () {
      for (final detected in [PerfTier.high, PerfTier.mid, PerfTier.low]) {
        final f = PerfFlags(
          tier: downgradeTier(detected),
          fps: 60,
          glass: GlassSettings.defaults,
          detectedTier: detected,
          isAuto: true,
        );
        expect(f.tier.index, lessThanOrEqualTo(PerfTier.low.index),
            reason: '$detected 自动降三档后应落在低三档');
        expect(f.hasAutoEffect, isTrue);
        expect(f.effectTier.index, lessThanOrEqualTo(f.tier.index),
            reason: '特效档位不能高于已降档的画质档位');
        expect(f.blurEnabled, isFalse, reason: '$detected 自动模式不应重新打开模糊');
        expect(f.shadowsEnabled, isFalse);
        expect(f.animationsEnabled, isFalse);
        expect(f.glowEnabled, isFalse);
        expect(f.pressScaleEnabled, isFalse);
        expect(f.glassFxEnabled, isFalse);
        expect(f.effectiveStrength, 0);
      }
    });

    test('检测高档：画质极低（降三档）→ 特效超低关闭，不再回退到中档 68%', () {
      final h = PerfFlags(
        tier: downgradeTier(PerfTier.high),
        fps: 60,
        glass: GlassSettings.defaults,
        detectedTier: PerfTier.high,
        isAuto: true,
      );
      expect(h.tier, PerfTier.minimal);
      expect(h.effectTier, PerfTier.ultralow);
      expect(h.blurEnabled, isFalse);
      expect(h.glassFxEnabled, isFalse);
      expect(h.effectiveStrength, 0);
    });

    test('自动模式关闭自动适配也不能绕过降档关闭特效', () {
      final f = PerfFlags(
        tier: downgradeTier(PerfTier.high),
        fps: 60,
        glass: GlassSettings.defaults.copyWith(autoAdapt: false, strength: 0.8),
        detectedTier: PerfTier.high,
        isAuto: true,
      );
      expect(f.blurEnabled, isFalse);
      expect(f.glassFxEnabled, isFalse);
      expect(f.effectiveStrength, 0);
    });

    test('手动画质不被自动特效接管：中/高档仍保留玻璃效果', () {
      final high = PerfFlags(
        tier: PerfTier.high,
        fps: 60,
        glass: GlassSettings.defaults,
        detectedTier: PerfTier.mid,
        isAuto: false,
      );
      expect(high.hasAutoEffect, isFalse);
      expect(high.effectTier, PerfTier.high);
      expect(high.blurEnabled, isTrue);
      expect(high.effectiveStrength, closeTo(0.90, 0.0001));

      final mid = PerfFlags(
        tier: PerfTier.mid,
        fps: 60,
        glass: GlassSettings.defaults,
        detectedTier: PerfTier.high,
        isAuto: false,
      );
      expect(mid.blurEnabled, isTrue);
      expect(mid.blurSigma, closeTo(13.696, 0.01));
      expect(mid.effectiveStrength, closeTo(0.68, 0.0001));
    });

    test('手动关闭自动适配时用滑杆强度（仅在中/高档生效）', () {
      final f = PerfFlags(
        tier: PerfTier.high,
        fps: 60,
        glass: GlassSettings.defaults.copyWith(autoAdapt: false, strength: 0.4),
        detectedTier: PerfTier.high,
        isAuto: false,
      );
      expect(f.effectiveStrength, 0.4);
      expect(f.blurEnabled, isTrue);

      final low = PerfFlags(
        tier: PerfTier.low,
        fps: 60,
        glass: GlassSettings.defaults.copyWith(autoAdapt: false, strength: 0.4),
        detectedTier: PerfTier.high,
        isAuto: false,
      );
      expect(low.blurEnabled, isFalse);
      expect(low.effectiveStrength, 0);
    });
  });
}
