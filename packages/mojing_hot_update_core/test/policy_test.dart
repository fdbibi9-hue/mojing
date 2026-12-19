import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:test/test.dart';

final _sha = 'a' * 64;

Map<String, dynamic> release(
  String v, {
  String minApp = '1.7.10',
  String? maxApp,
  int percent = 100,
  bool disabled = false,
  bool force = false,
  String? expiresAt,
  List<String> patchesFrom = const [],
  List<String> allow = const [],
  List<String> deny = const [],
}) =>
    {
      'resourceVersion': v,
      'minAppVersion': minApp,
      if (maxApp != null) 'maxAppVersion': maxApp,
      'publishedAt': '2026-12-18T00:00:00Z',
      if (expiresAt != null) 'expiresAt': expiresAt,
      'disabled': disabled,
      'forceUpdate': force,
      'rollout': {'percent': percent, 'salt': v, 'allowDevices': allow, 'denyDevices': deny},
      'notes': {'zh-CN': '更新 $v', 'en': 'Update $v'},
      'full': {'url': 'https://cdn.example.com/res/packages/mojing-res-$v.zip', 'size': 10000, 'sha256': _sha, 'fileCount': 3, 'unpackedSize': 30000},
      'patches': [
        for (final f in patchesFrom)
          {'fromVersion': f, 'url': 'https://cdn.example.com/res/packages/$f-to-$v.patch.zip', 'size': 500, 'sha256': _sha}
      ],
    };

Manifest manifest(List<Map<String, dynamic>> releases, {String? minRes, List<String> disabled = const []}) =>
    Manifest.fromJson({
      'schemaVersion': 1,
      'app': 'mojing',
      'channel': 'prod',
      'updatedAt': '2026-12-18T00:00:00Z',
      if (minRes != null) 'minResourceVersion': minRes,
      'disabledVersions': disabled,
      'releases': releases,
    });

UpdateDecision decide(Manifest m,
        {String app = '1.7.10', String? active, String builtIn = '2026.12.17.1', int bucket = 5, DateTime? now}) =>
    UpdatePolicy.decide(
      manifest: m,
      appVersion: app,
      activeVersion: active,
      builtInVersion: builtIn,
      deviceId: 'dev-1',
      bucketOf: (_) => bucket,
      now: now ?? DateTime.utc(2026, 12, 18, 12),
    );

void main() {
  group('Manifest parsing', () {
    test('sorts newest first and parses fields', () {
      final m = manifest([release('2026.12.18.1'), release('2026.12.19.1')]);
      expect(m.releases.first.resourceVersion, '2026.12.19.1');
      expect(m.releases.first.notesFor('en-US'), 'Update 2026.12.19.1');
      expect(m.releases.first.notesFor('fr'), '更新 2026.12.19.1');
    });

    test('rejects bad input', () {
      expect(() => Manifest.parse('not json'), throwsA(isA<ManifestException>()));
      expect(() => Manifest.parse('{"schemaVersion":2,"app":"mojing","releases":[]}'),
          throwsA(isA<ManifestException>()));
      final http = release('2026.12.18.1');
      (http['full'] as Map<String, dynamic>)['url'] = 'http://insecure/x.zip';
      expect(() => manifest([http]), throwsA(isA<ManifestException>()));
      final badSha = release('2026.12.18.1');
      (badSha['full'] as Map<String, dynamic>)['sha256'] = 'xyz';
      expect(() => manifest([badSha]), throwsA(isA<ManifestException>()));
      expect(() => manifest([release('2026.12.18.1', patchesFrom: ['2026.12.19.1'])]),
          throwsA(isA<ManifestException>()));
      expect(() => manifest([release('2026.12.18.1'), release('2026.12.18.1')]),
          throwsA(isA<ManifestException>()));
      expect(() => Manifest.parse('{"schemaVersion":1,"app":"other","releases":[]}', expectApp: 'mojing'),
          throwsA(isA<ManifestException>()));
    });
  });

  group('UpdatePolicy', () {
    test('picks newest eligible release, full when no active hot dir', () {
      final d = decide(manifest([release('2026.12.18.1'), release('2026.12.19.1', patchesFrom: ['2026.12.18.1'])]));
      expect(d.type, DecisionType.update);
      expect(d.plan!.targetVersion, '2026.12.19.1');
      expect(d.plan!.kind, UpdateKind.full);
    });

    test('uses patch matching the active version', () {
      final d = decide(manifest([release('2026.12.19.1', patchesFrom: ['2026.12.18.1'])]), active: '2026.12.18.1');
      expect(d.plan!.kind, UpdateKind.patch);
      expect(d.plan!.fromVersion, '2026.12.18.1');
      expect(d.plan!.asFull().kind, UpdateKind.full);
    });

    test('never downgrades', () {
      final d = decide(manifest([release('2026.12.17.1')]), builtIn: '2026.12.17.1');
      expect(d.type, DecisionType.upToDate);
      final d2 = decide(manifest([release('2026.12.18.1')]), active: '2026.12.19.1');
      expect(d2.type, DecisionType.upToDate);
    });

    test('app compatibility window', () {
      expect(decide(manifest([release('2026.12.18.1', minApp: '1.8.0')])).type, DecisionType.upToDate);
      expect(decide(manifest([release('2026.12.18.1', maxApp: '1.7.9')])).type, DecisionType.upToDate);
      expect(decide(manifest([release('2026.12.18.1', maxApp: '1.7.10')])).type, DecisionType.update);
    });

    test('rollout percent, allow and deny lists', () {
      final m = manifest([release('2026.12.18.1', percent: 10)]);
      expect(decide(m, bucket: 9).type, DecisionType.update);
      expect(decide(m, bucket: 10).type, DecisionType.upToDate);
      expect(decide(manifest([release('2026.12.18.1', percent: 0, allow: ['dev-1'])])).type, DecisionType.update);
      expect(decide(manifest([release('2026.12.18.1', percent: 100, deny: ['dev-1'])])).type, DecisionType.upToDate);
      expect(UpdatePolicy.bucketFromSha256('00000064${'0' * 56}'), 0);
      expect(UpdatePolicy.bucketFromSha256('00000065${'0' * 56}'), 1);
    });

    test('disabled, withdrawn, expired and floor', () {
      expect(decide(manifest([release('2026.12.18.1', disabled: true)])).type, DecisionType.upToDate);
      expect(decide(manifest([release('2026.12.18.1')], disabled: ['2026.12.18.1'])).type, DecisionType.upToDate);
      expect(decide(manifest([release('2026.12.18.1', expiresAt: '2026-12-18T00:00:00Z')])).type,
          DecisionType.upToDate);
      expect(decide(manifest([release('2026.12.18.1')], minRes: '2026.12.19.1')).type, DecisionType.upToDate);
    });

    test('active withdrawn or below floor => rollback', () {
      final m = manifest([release('2026.12.18.1', disabled: true)]);
      expect(decide(m, active: '2026.12.18.1').type, DecisionType.rollback);
      final m2 = manifest([release('2026.12.19.1')], minRes: '2026.12.19.1');
      expect(decide(m2, active: '2026.12.18.1').type, DecisionType.rollback);
    });

    test('force flag propagates from skipped intermediate release', () {
      final m = manifest([release('2026.12.18.1', force: true), release('2026.12.19.1')]);
      expect(decide(m).plan!.force, isTrue);
      expect(decide(manifest([release('2026.12.19.1')])).plan!.force, isFalse);
    });
  });
}
