import 'package:mojing_hot_update_core/mojing_hot_update_core.dart';
import 'package:test/test.dart';

void main() {
  group('compareVersions', () {
    test('semantic app versions', () {
      expect(compareVersions('1.7.10', '1.7.9'), greaterThan(0));
      expect(compareVersions('1.7.9', '1.7.10'), lessThan(0));
      expect(compareVersions('1.8', '1.8.0'), 0);
      expect(compareVersions('2.0.0', '1.99.99'), greaterThan(0));
    });

    test('date based resource versions', () {
      expect(compareVersions('2026.12.18.1', '2026.12.17.9'), greaterThan(0));
      expect(compareVersions('2026.12.17.10', '2026.12.17.9'), greaterThan(0));
      expect(compareVersions('2026.12.17.1', '2026.12.17.1'), 0);
    });

    test('pre-release and build metadata', () {
      expect(compareVersions('1.8.0-beta.1', '1.8.0'), lessThan(0));
      expect(compareVersions('1.8.0-beta.2', '1.8.0-beta.1'), greaterThan(0));
      expect(compareVersions('1.8.0+42', '1.8.0'), 0);
    });

    test('validation', () {
      for (final v in ['1', '1.7.10', '2026.12.18.1', '1.8.0-rc.1', '1.0.0+b5']) {
        expect(isValidVersion(v), isTrue, reason: v);
      }
      for (final v in ['', 'v1.2', '1..2', '1.2.', 'abc', '1.2.3.4.5.6.7']) {
        expect(isValidVersion(v), isFalse, reason: v);
      }
    });
  });
}
