import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/app_version.dart';
import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/remote/api_client.dart';
import 'package:mojing_app/remote/auth_api.dart';

void main() {
  group('人机验证注册错误中文提示', () {
    String msg(String code, [int status = 422]) {
      return humanizeAuthError(
        MjApiException(
          status,
          '/api/auth/v1/auth/email/register',
          jsonEncode({
            'status': status,
            'errors': {'captchaToken': code},
          }),
        ),
      );
    }

    test('captchaInvalid / captchaExpired / captchaRequired 文案准确且含人机验证语义', () {
      expect(msg('captchaInvalid'), contains('人机验证'));
      expect(msg('captchaExpired'), contains('换一题'));
      expect(msg('captchaRequired'), contains('人机验证'));
    });

    test('限流与频率错误提示不暴露英文枚举', () {
      expect(
        msg('captchaRateLimited', 429),
        isNot(contains('captchaRateLimited')),
      );
      expect(msg('registerRateLimited', 429), contains('10 分钟'));
    });

    test('邀请码/用户名/邮箱归属错误映射正确', () {
      expect(msg('usernameAlreadyExists'), contains('用户名'));
      expect(
        humanizeAuthError(
          MjApiException(
            403,
            '/x',
            jsonEncode({
              'errors': {'email': 'emailMismatch'},
            }),
          ),
        ),
        contains('本人的邮箱'),
      );
      expect(msg('invalidInviteCode'), contains('邀请码'));
    });
  });

  group('版本一致性 2.5.0', () {
    test('kAppVersion / kAppBuildNumber 已递增且 changelog 顶部同步', () {
      expect(kAppVersion, '2.7.3');
      expect(kAppBuildNumber, 2000052);
      expect(kChangelog.first.version, kAppVersion);
    });

    test('2.5.0 更新日志不含运维内部词且覆盖核心变更', () {
      final items = kChangelog.firstWhere((e) => e.version == '2.7.2').items.join('\n');
      for (final word in ['运维', '接口', 'nginx', '服务器', '热更', '面板', 'API']) {
        expect(items.contains(word), isFalse, reason: '不应包含内部词: $word');
      }
      expect(items, contains('知识库'));
      expect(items, contains('跨术数'));
      expect(items, contains('清理缓存'));
      expect(items, contains('空山'));
      expect(kChangelog.any((e) => e.version == '2.4.3'), isTrue);
      expect(kChangelog.any((e) => e.version == '2.4.2'), isTrue);
      expect(kChangelog.any((e) => e.version == '2.4.1'), isTrue);
    });
  });
}
