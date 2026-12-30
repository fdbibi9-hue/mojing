import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mojing_app/data/changelog.dart';
import 'package:mojing_app/data/legal_docs.dart';
import 'package:mojing_app/data/model_tiers.dart';
import 'package:mojing_app/state/remote_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RemoteConfigService.instance.resetForTest();
  });

  group('MjRemoteConfig.parse',
      () {
    test('空对象 / 非对象时完全沿用内置默认值', () {
      for (final raw in [<String, dynamic>{}, null, 'oops', 42, <dynamic>[]]) {
        final c = MjRemoteConfig.parse(raw);
        expect(c.modelTiers, same(kModelTiers));
        expect(c.changelog, same(kChangelog));
        expect(c.announcements, isEmpty);
        expect(c.support.email, kSupportEmail);
        expect(c.support.qq, kSupportQq);
        expect(c.support.qqGroup, kSupportQqGroup);
        expect(c.support.website, kOfficialSite);
        expect(c.musicSearchPoints, 1000);
        expect(c.defaultTrackName, '空山•野马');
        expect(c.feature('musicSearch'), isTrue);
      }
    });

    test('解析服务端下发的档位、日志、公告、联系方式与提示', () {
      final c = MjRemoteConfig.parse({
        'modelTiers': [
          {
            'name': '磐石',
            'seal': '磐',
            'fit': '稳线专备',
            'labels': ['Gemini 4 neon', 'DeepSeek v4.1 1017（备用）'],
          },
          {'name': '', 'labels': ['无效档位会被忽略']},
        ],
        'changelog': [
          {
            'version': '2.5.2',
            'date': '2026-12-27',
            'title': '云端动态配置上线',
            'items': ['第一条', ''],
          },
        ],
        'announcements': [
          {'id': 'n1', 'title': '公告', 'text': '内容', 'placement': 'home'},
          {'title': '音乐', 'text': '音乐页公告', 'placement': 'music'},
          {'title': '关闭', 'text': '不显示', 'enabled': false},
          {'title': '', 'text': ''},
        ],
        'support': {'qqGroup': '123456', 'website': 'example.com'},
        'music': {'searchPoints': 800, 'defaultTrackName': '新曲'},
        'reminders': {
          'music': {'text': '每次搜索消耗 800 积分'},
        },
        'modelIntro': {
          'homeTitle': '新标题',
          'howTo': [
            {'seal': '快', 'title': '建议', 'body': '说明'},
          ],
        },
        'features': {'announcements': true, 'musicSearch': false, 'bad': 'x'},
      });
      expect(c.modelTiers, hasLength(1));
      expect(c.modelTiers.single.labels, contains('DeepSeek v4.1 1017（备用）'));
      expect(c.changelog.single.version, '2.5.2');
      expect(c.changelog.single.items, ['第一条']);
      expect(c.announcements, hasLength(2));
      expect(c.announcementsFor('home').single.id, 'n1');
      expect(c.announcementsFor('music').single.title, '音乐');
      expect(c.announcements[1].id, isNotEmpty);
      expect(c.support.qqGroup, '123456');
      expect(c.support.email, kSupportEmail);
      expect(c.support.websiteUrl, 'https://example.com');
      expect(c.musicSearchPoints, 800);
      expect(c.musicReminderText, '每次搜索消耗 800 积分');
      expect(c.musicReminderTitle, '积分与试听提醒');
      expect(c.defaultTrackName, '新曲');
      expect(c.homeIntroTitle, '新标题');
      expect(c.howTo.single.title, '建议');
      expect(c.feature('musicSearch'), isFalse);
      expect(c.features.containsKey('bad'), isFalse);
    });

    test('字段类型非法或列表为空时逐项回退默认值', () {
      final c = MjRemoteConfig.parse({
        'modelTiers': 'bad',
        'changelog': <dynamic>[],
        'support': {'email': '   ', 'qq': 123},
        'music': {'searchPoints': -5, 'defaultTrackName': 7},
        'announcements': 'bad',
      });
      expect(c.modelTiers, same(kModelTiers));
      expect(c.changelog, same(kChangelog));
      expect(c.support.email, kSupportEmail);
      expect(c.support.qq, '123');
      expect(c.musicSearchPoints, 1000);
      expect(c.defaultTrackName, '空山•野马');
      expect(c.announcements, isEmpty);
    });

    test('公告开关关闭时不返回任何公告', () {
      final c = MjRemoteConfig.parse({
        'announcements': [
          {'title': '公告', 'text': '内容'},
        ],
        'features': {'announcements': false},
      });
      expect(c.announcements, hasLength(1));
      expect(c.announcementsFor('home'), isEmpty);
    });
  });

  group('RemoteConfigService', () {
    test('拉取成功后生效并写入本地缓存，重建后可从缓存恢复', () async {
      final svc = RemoteConfigService.instance;
      svc.fetcherOverride = (_) async => (
            200,
            jsonEncode({
              'support': {'qq': '999'},
              'modelTiers': [
                {'name': '新档', 'labels': ['A']},
              ],
            }),
            '"etag-1"',
          );
      var notified = 0;
      svc.addListener(() => notified++);
      await svc.start();
      expect(svc.config.support.qq, '999');
      expect(svc.config.modelTiers.single.name, '新档');
      expect(notified, greaterThan(0));

      final sp = await SharedPreferences.getInstance();
      expect(sp.getString('mj.remote_config.body'), isNotNull);
      expect(sp.getString('mj.remote_config.etag'), '"etag-1"');

      svc.resetForTest();
      expect(svc.config.support.qq, kSupportQq);
      await svc.loadCache();
      expect(svc.config.support.qq, '999');
    });

    test('离线 / 服务端错误 / 非法 JSON 时保留缓存内容', () async {
      SharedPreferences.setMockInitialValues({
        'mj.remote_config.body': jsonEncode({
          'support': {'qq': '555'},
        }),
      });
      final svc = RemoteConfigService.instance;
      await svc.loadCache();
      expect(svc.config.support.qq, '555');

      svc.fetcherOverride = (_) async => throw Exception('offline');
      await svc.refresh(force: true);
      expect(svc.config.support.qq, '555');

      svc.fetcherOverride = (_) async => (500, '{"support":{"qq":"000"}}', null);
      await svc.refresh(force: true);
      expect(svc.config.support.qq, '555');

      svc.fetcherOverride = (_) async => (200, 'not json', null);
      await svc.refresh(force: true);
      expect(svc.config.support.qq, '555');
    });

    test('304 未修改时沿用缓存，并带上 If-None-Match', () async {
      SharedPreferences.setMockInitialValues({
        'mj.remote_config.body': jsonEncode({
          'support': {'qq': '777'},
        }),
        'mj.remote_config.etag': '"e7"',
      });
      final svc = RemoteConfigService.instance;
      String? seen;
      svc.fetcherOverride = (etag) async {
        seen = etag;
        return (304, '', '"e7"');
      };
      await svc.start();
      expect(seen, '"e7"');
      expect(svc.config.support.qq, '777');
    });

    test('损坏的本地缓存不会导致异常，继续使用默认值', () async {
      SharedPreferences.setMockInitialValues({
        'mj.remote_config.body': '{broken',
      });
      final svc = RemoteConfigService.instance;
      await svc.loadCache();
      expect(svc.config.support.qq, kSupportQq);
    });

    test('条款文本中的联系方式随远程配置替换', () async {
      final svc = RemoteConfigService.instance;
      expect(svc.legalText(kTermsOfService), kTermsOfService);
      svc.fetcherOverride = (_) async => (
            200,
            jsonEncode({
              'support': {'email': 'help@example.com'},
            }),
            null,
          );
      await svc.refresh(force: true);
      final text = svc.legalText('联系：$kSupportEmail');
      expect(text, '联系：help@example.com');
    });
  });
}
