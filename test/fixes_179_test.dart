/// v1.7.9 回归：年份输入不反序 / 连续退格、窄屏日期行自适应、认证错误翻译。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mojing_app/remote/api_client.dart';
import 'package:mojing_app/remote/auth_api.dart';
import 'package:mojing_app/widgets/birth_form.dart';

Finder _yearField() => find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == '1990',
    );

Future<void> _pumpForm(WidgetTester tester, {double width = 360}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 800),
            textScaler: const TextScaler.linear(1.3),
          ),
          child: SingleChildScrollView(
            child: BirthForm(onSubmit: (_) {}),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('年份输入 2004 不反序，连续退格后仍是同一个控制器', (tester) async {
    await _pumpForm(tester);
    final before = tester.widget<TextField>(_yearField()).controller!;
    await tester.tap(_yearField());
    await tester.pump();
    await tester.enterText(_yearField(), '2');
    await tester.pump();
    await tester.enterText(_yearField(), '20');
    await tester.pump();
    await tester.enterText(_yearField(), '200');
    await tester.pump();
    await tester.enterText(_yearField(), '2004');
    await tester.pump();

    final after = tester.widget<TextField>(_yearField()).controller!;
    expect(identical(before, after), isTrue,
        reason: '每次 setState 不能重建控制器，否则光标会跳回开头');
    expect(after.text, '2004');
    expect(after.selection.baseOffset, 4);

    // 模拟不重新点击输入框，连续两次退格：2 0 0 4 → 2 0 0 → 2 0
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: '200',
      selection: TextSelection.collapsed(offset: 3),
    ));
    await tester.pump();
    expect(after.text, '200');
    tester.testTextInput.updateEditingValue(const TextEditingValue(
      text: '20',
      selection: TextSelection.collapsed(offset: 2),
    ));
    await tester.pump();
    expect(after.text, '20');
    expect(identical(tester.widget<TextField>(_yearField()).controller, before),
        isTrue);
  });

  testWidgets('窄屏 + 1.3 倍字号：年份独占一行且不溢出', (tester) async {
    await _pumpForm(tester, width: 280);
    expect(tester.takeException(), isNull);
    final year = tester.getSize(_yearField());
    expect(year.width, greaterThan(180),
        reason: '窄屏时年份应独占一行，不能和月/日挤成三格');
  });

  test('认证错误翻译：验证码错误不再误报次数过多', () {
    String err(String body, [int status = 422]) =>
        humanizeAuthError(MjApiException(status, '/x', body));

    expect(
      err(jsonEncode({
        'status': 422,
        'errors': {'code': 'invalidEmailCode'},
      })),
      '验证码不正确，请核对 6 位数字',
    );
    expect(
      err(jsonEncode({
        'status': 422,
        'errors': {'email': 'emailNotExists'},
      })),
      '该邮箱尚未注册，请确认邮箱或先注册',
    );
    expect(
      err(jsonEncode({
        'status': 422,
        'errors': {'code': 'emailCodeTooManyAttempts'},
      })),
      '验证码错误次数过多，请重新获取验证码',
    );
    expect(err('Internal Server Error', 500), '服务器开小差了，请稍后重试');
    expect(humanizeAuthError(Exception('SocketException: closed')),
        '网络不可用，请检查网络后重试');
  });
}
