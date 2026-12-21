/// 冒烟测试：真机之外能做的最后一道拦截。
///
/// 单元测试能证明引擎算得对，但证明不了"App 能起来"。
/// 这里用 widget test 跑一遍启动链：
///   开屏渲染 → 更新检查（测试环境必然失败，走兜底）→ 进入主界面 → 切到术数目录。
///
/// 这一层专门捉首帧崩溃、字体缺失、Provider 未挂载这类问题——
/// 它们在编译期查不出来，却会让用户装上就打不开。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mojing_app/main.dart';
import 'package:mojing_app/state/app_state.dart';

void main() {
  testWidgets('启动链：开屏 → 检查更新（兜底）→ 主界面', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final state = AppState();
    await state.bootstrap();

    await tester.pumpWidget(MojingApp(state: state));
    await tester.pump();

    // 开屏标题
    expect(find.text('墨　荆'), findsOneWidget);

    // 跑完整条启动链。测试环境跑在 FakeAsync 区里，更新检查的 HTTP 永远不会
    // 真正完成，要等 8 秒超时兜底放行（3s 动画与检查并行，总时长 max(3s, ≤8s)）。
    // 用循环等待而不是固定帧数：对开屏时长、超时时间的后续调整都鲁棒。
    for (var i = 0;
        i < 40 && find.text('术数').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(seconds: 1));
    }

    // 进入主界面后应看到底部导航的第一个标签
    expect(find.text('术数'), findsWidgets);
    // 等版本号读取的 3 秒兜底计时器结束，避免无特效版快速进入时留下 pending timer。
    await tester.pump(const Duration(seconds: 4));
  });
}
