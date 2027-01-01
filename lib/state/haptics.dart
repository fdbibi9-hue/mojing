/// 全局触感反馈开关：所有页面与组件统一经过这里，受「阅读与交互偏好」控制。
library;

import 'package:flutter/services.dart';

abstract final class MjHaptics {
  static bool enabled = true;

  static void selection() {
    if (enabled) HapticFeedback.selectionClick();
  }

  static void light() {
    if (enabled) HapticFeedback.lightImpact();
  }

  static void medium() {
    if (enabled) HapticFeedback.mediumImpact();
  }
}
