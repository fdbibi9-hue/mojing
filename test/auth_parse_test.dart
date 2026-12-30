/// 认证响应解析：字段是数字还是字符串都得能解析（管理员账号实测 points 是字符串）。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/remote/auth_api.dart';

void main() {
  test('MjUser：points / nickname 为字符串也能解析', () {
    final u = MjUser.tryParse({
      'id': 7,
      'email': 'user@example.com',
      'nickname': 2026,
      'points': '128',
      'balance': '9.6',
      'createdAt': '2026-12-14T10:00:00Z',
    });
    expect(u, isNotNull);
    expect(u!.id, '7');
    expect(u.email, 'user@example.com');
    expect(u.nickname, '2026');
    expect(u.points, 128);
    expect(u.createdAt, isNotNull);
  });

  test('MjUser：数字输入保持原行为', () {
    final u = MjUser.tryParse({'id': '1', 'email': 'a@b.c', 'points': 5});
    expect(u!.points, 5);
    expect(u.nickname, isNull);
  });

  test('MjUser：包在 data / user 里也能剥出来', () {
    expect(MjUser.tryParse({'data': {'id': 1, 'email': 'a@b.c'}}), isNotNull);
    expect(MjUser.tryParse({'user': {'id': 1, 'email': 'a@b.c'}}), isNotNull);
    expect(MjUser.tryParse({'foo': 1}), isNull);
  });

  test('积分流水：金额 / 余额为字符串也能解析', () {
    final tx = MjPointTx.tryParse({'amount': '10', 'balance': '100.5', 'type': 'checkin'});
    expect(tx, isNotNull);
    expect(tx!.amount, 10.0);
    expect(tx.balance, 100.5);
    expect(tx.kind, 'checkin');
  });

  test('取数助手：null / 非法字符串不抛异常', () {
    expect(intOf(null), isNull);
    expect(intOf('abc'), isNull);
    expect(intOf(3.9), 3);
    expect(strOf(null), isNull);
    expect(strOf(12), '12');
  });
}
