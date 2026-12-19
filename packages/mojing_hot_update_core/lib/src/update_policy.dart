import 'manifest.dart';
import 'version.dart';

enum UpdateKind { full, patch }

/// What to download and how to apply it. Produced by [UpdatePolicy], consumed by the manager.
class UpdatePlan {
  final Release release;
  final UpdateKind kind;
  final String url;
  final String sha256;
  final int size;

  /// Only for [UpdateKind.patch]: active version the patch applies to.
  final String? fromVersion;

  /// True if this or any skipped intermediate release is marked forceUpdate.
  final bool force;

  UpdatePlan({
    required this.release,
    required this.kind,
    required this.url,
    required this.sha256,
    required this.size,
    this.fromVersion,
    required this.force,
  });

  String get targetVersion => release.resourceVersion;

  /// Rough disk requirement: package + staging copy + current backup headroom.
  int get requiredDiskBytes => size + release.full.unpackedSize * 2 + 8 * 1024 * 1024;

  /// Same plan downgraded to the full package (fallback when a patch fails).
  UpdatePlan asFull() => UpdatePlan(
        release: release,
        kind: UpdateKind.full,
        url: release.full.url,
        sha256: release.full.sha256,
        size: release.full.size,
        force: force,
      );

  Map<String, dynamic> toJson() => {
        'targetVersion': targetVersion,
        'kind': kind.name,
        'url': url,
        'sha256': sha256,
        'size': size,
        'fromVersion': fromVersion,
        'force': force,
      };
}

enum DecisionType {
  /// Nothing newer applies to this device.
  upToDate,

  /// Download & apply [UpdateDecision.plan].
  update,

  /// Active hot resources were withdrawn / are below the floor: roll back.
  rollback,
}

class UpdateDecision {
  final DecisionType type;
  final UpdatePlan? plan;
  final String reason;

  const UpdateDecision._(this.type, this.plan, this.reason);

  factory UpdateDecision.upToDate(String reason) => UpdateDecision._(DecisionType.upToDate, null, reason);
  factory UpdateDecision.update(UpdatePlan plan) => UpdateDecision._(DecisionType.update, plan, 'update');
  factory UpdateDecision.rollback(String reason) => UpdateDecision._(DecisionType.rollback, null, reason);
}

/// Pure, synchronous business rules. No IO, fully unit-testable.
class UpdatePolicy {
  /// Rollout bucket in [0, 100) from the first 8 hex chars (big-endian u32) of
  /// sha256("<salt>:<deviceId>"). The sha256 is computed by Rust (`mj_sha256_text`).
  static int bucketFromSha256(String sha256Hex) =>
      int.parse(sha256Hex.substring(0, 8), radix: 16) % 100;

  static String rolloutKey(String salt, String deviceId) => '$salt:$deviceId';

  static bool inRollout(RolloutInfo r, String deviceId, int bucket) {
    if (r.denyDevices.contains(deviceId)) return false;
    if (r.allowDevices.contains(deviceId)) return true;
    return bucket < r.percent;
  }

  static bool appCompatible(Release r, String appVersion) =>
      versionAtLeast(appVersion, r.minAppVersion) &&
      (r.maxAppVersion == null || versionAtLeast(r.maxAppVersion!, appVersion));

  /// [activeVersion]: version of the hot-update `active` dir, null if none.
  /// [builtInVersion]: version of resources bundled in the APK/IPA.
  /// [bucketOf]: rollout bucket for a release salt (pre-computed by the manager).
  static UpdateDecision decide({
    required Manifest manifest,
    required String appVersion,
    required String? activeVersion,
    required String builtInVersion,
    required String deviceId,
    required int Function(String salt) bucketOf,
    required DateTime now,
  }) {
    // 1. Withdrawn / below-floor active resources must be rolled back first.
    if (activeVersion != null) {
      if (manifest.isWithdrawn(activeVersion)) {
        return UpdateDecision.rollback('active $activeVersion withdrawn');
      }
      final floor = manifest.minResourceVersion;
      if (floor != null && compareVersions(activeVersion, floor) < 0) {
        return UpdateDecision.rollback('active $activeVersion below floor $floor');
      }
      final rel = manifest.find(activeVersion);
      if (rel != null && !appCompatible(rel, appVersion)) {
        return UpdateDecision.rollback('active $activeVersion incompatible with app $appVersion');
      }
    }

    final current = activeVersion ?? builtInVersion;
    final floor = manifest.minResourceVersion;

    bool eligible(Release r) =>
        !r.disabled &&
        !manifest.disabledVersions.contains(r.resourceVersion) &&
        !r.isExpired(now) &&
        appCompatible(r, appVersion) &&
        compareVersions(r.resourceVersion, current) > 0 &&
        (floor == null || compareVersions(r.resourceVersion, floor) >= 0);

    for (final r in manifest.releases) {
      if (!eligible(r)) continue;
      if (!inRollout(r.rollout, deviceId, bucketOf(r.rollout.salt))) continue;

      final force = manifest.releases.any((x) =>
          x.forceUpdate &&
          !x.disabled &&
          appCompatible(x, appVersion) &&
          compareVersions(x.resourceVersion, current) > 0 &&
          compareVersions(x.resourceVersion, r.resourceVersion) <= 0);

      PatchInfo? patch;
      if (activeVersion != null) {
        for (final p in r.patches) {
          if (p.fromVersion == activeVersion) patch = p;
        }
      }
      if (patch != null && patch.size < r.full.size) {
        return UpdateDecision.update(UpdatePlan(
          release: r,
          kind: UpdateKind.patch,
          url: patch.url,
          sha256: patch.sha256,
          size: patch.size,
          fromVersion: patch.fromVersion,
          force: force,
        ));
      }
      return UpdateDecision.update(UpdatePlan(
        release: r,
        kind: UpdateKind.full,
        url: r.full.url,
        sha256: r.full.sha256,
        size: r.full.size,
        force: force,
      ));
    }
    return UpdateDecision.upToDate('no eligible release above $current');
  }
}
