/// 墨荆设计令牌（单一来源）
///
/// 这一层的存在意义：现有网页版由 18 层历史 CSS 叠加而成
/// （v3-edition → v4 → v5-ocean → v6-atelier → v8-moon → v9-inkgold
///   → v10-inkgold-global → v11-inkgold-95 → v12-inkgold-100
///   → v13-color-guard → v13-kline → v14-inkgold-force
///   + liquid-glass-inkgold + legacy-compat + auth-inkgold-fix …），
/// 每次回滚都会把已删除的蓝色、月衡大圆盘重新带回来。
///
/// Flutter 侧不再有"层叠"，全部令牌集中在此文件，
/// 任何页面取色/取值只能引用这里，禁止页面内硬编码色值。
///
/// 依据：《墨荆 APP UI 排版设计全档 2026-12-12》第 1.4 / 1.5 / 1.6 / 1.7 / 3.7 节。
library;

import 'package:flutter/material.dart';

// ===========================================================================
// 一、色彩：两套整体风格（默认墨金深色 / 水墨淡灰）
// ===========================================================================

/// 整体颜色风格。
enum MjThemeStyle { ink, light }

extension MjThemeStyleX on MjThemeStyle {
  /// 持久化标识
  String get id => this == MjThemeStyle.light ? 'light' : 'ink';

  /// 界面展示名
  String get label => this == MjThemeStyle.light ? '水墨' : '墨金深色';

  /// 副标题
  String get note => this == MjThemeStyle.light
      ? '淡灰宣纸底、白纸卡片、墨黑文字与中性墨线'
      : '当前默认：深墨底、暖金线、米金文字';

  static MjThemeStyle fromId(String? raw) =>
      raw == 'light' ? MjThemeStyle.light : MjThemeStyle.ink;
}

/// 一套完整色板（编译期常量）。
class MjPalette {
  const MjPalette({
    required this.inkDeepest,
    required this.inkBase,
    required this.inkCard,
    required this.inkRaised,
    required this.goldLine,
    required this.goldBright,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.textOnGold,
    required this.jade,
    required this.amber,
    required this.error,
    required this.glassFace,
    required this.glassHighlight,
    required this.shadowWarm,
    required this.glowGold,
    required this.glowUmber,
    required this.glowInk,
    required this.liquidGold,
    required this.liquidPearl,
    required this.liquidCopper,
    required this.liquidJade,
    required this.liquidRose,
    required this.liquidTint,
  });

  final Color inkDeepest;
  final Color inkBase;
  final Color inkCard;
  final Color inkRaised;
  final Color goldLine;
  final Color goldBright;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color textOnGold;
  final Color jade;
  final Color amber;
  final Color error;
  final Color glassFace;
  final Color glassHighlight;
  final Color shadowWarm;
  final Color glowGold;
  final Color glowUmber;
  final Color glowInk;
  final Color liquidGold;
  final Color liquidPearl;
  final Color liquidCopper;
  final Color liquidJade;
  final Color liquidRose;
  final Color liquidTint;
}

/// 墨荆动态色板入口。
///
/// 所有页面继续引用 `MjColors.xxx`，切换 [MjThemeStyle] 后整套颜色即时变化。
/// 默认仍为「95% 墨金」：深墨底 + 暖金线 + 米金文字。
abstract final class MjColors {
  static MjThemeStyle _style = MjThemeStyle.ink;

  /// 当前风格
  static MjThemeStyle get style => _style;
  static bool get isLight => _style == MjThemeStyle.light;
  static void apply(MjThemeStyle style) => _style = style;

  static const MjPalette _ink = MjPalette(
    inkDeepest: Color(0xFF0B0704),
    inkBase: Color(0xFF100B07),
    inkCard: Color(0x9917110C),
    inkRaised: Color(0xC41C150E),
    goldLine: Color(0xFFC8A96A),
    goldBright: Color(0xFFE4C47F),
    textPrimary: Color(0xFFF5E7C8),
    textSecondary: Color(0xFFC7B89A),
    textMuted: Color(0xFF9A8B70),
    textOnGold: Color(0xFF14120B),
    jade: Color(0xFF7FB79A),
    amber: Color(0xFFC8A96A),
    error: Color(0xFFC05A4A),
    glassFace: Color(0x8C17110C),
    glassHighlight: Color(0x4DF5E7C8),
    shadowWarm: Color(0x66000000),
    glowGold: Color(0x14C8A96A),
    glowUmber: Color(0x0F8A6A3A),
    glowInk: Color(0x0D2E3A2E),
    liquidGold: Color(0xFFE4C47F),
    liquidPearl: Color(0xFFF7EDD9),
    liquidCopper: Color(0xFFB06A4A),
    liquidJade: Color(0xFF5C927A),
    liquidRose: Color(0xFFB97A88),
    liquidTint: Color(0xFF17110C),
  );

  /// 水墨：淡灰宣纸底 + 墨黑主字，白纸卡片浮在淡灰底上，中性墨线分隔，
  /// 强调色用墨黑（金位）而非彩色，仅保留一点朱砂红作印泥点缀。
  static const MjPalette _light = MjPalette(
    inkDeepest: Color(0xFFE2E6E7),
    inkBase: Color(0xFFEEF0F0),
    inkCard: Color(0xE6FAFBFB),
    inkRaised: Color(0xFAFFFFFF),
    goldLine: Color(0xFFC6CBCF),
    goldBright: Color(0xFF1B1F24),
    textPrimary: Color(0xFF111316),
    textSecondary: Color(0xFF3D4349),
    textMuted: Color(0xFF7B8289),
    textOnGold: Color(0xFFF5F6F6),
    jade: Color(0xFF3F6B5C),
    amber: Color(0xFF7A5B34),
    error: Color(0xFF9C3B2C),
    glassFace: Color(0xDBFAFBFB),
    glassHighlight: Color(0xB3FFFFFF),
    shadowWarm: Color(0x26000000),
    glowGold: Color(0x142B3138),
    glowUmber: Color(0x0F7B8289),
    glowInk: Color(0x0D2B3138),
    liquidGold: Color(0xFF23282E),
    liquidPearl: Color(0xFFFFFFFF),
    liquidCopper: Color(0xFF8B9196),
    liquidJade: Color(0xFF5F6F69),
    liquidRose: Color(0xFFB3948F),
    liquidTint: Color(0xFFF3F5F5),
  );

  static MjPalette get _p => _style == MjThemeStyle.light ? _light : _ink;

  static Color get inkDeepest => _p.inkDeepest;
  static Color get inkBase => _p.inkBase;
  static Color get inkCard => _p.inkCard;
  static Color get inkRaised => _p.inkRaised;
  static Color get goldLine => _p.goldLine;
  static Color get goldBright => _p.goldBright;
  static Color get textPrimary => _p.textPrimary;
  static Color get textSecondary => _p.textSecondary;
  static Color get textMuted => _p.textMuted;
  static Color get textOnGold => _p.textOnGold;
  static Color get jade => _p.jade;
  static Color get amber => _p.amber;
  static Color get error => _p.error;
  static Color get glassFace => _p.glassFace;
  static Color get glassHighlight => _p.glassHighlight;
  static Color get shadowWarm => _p.shadowWarm;
  static Color get glowGold => _p.glowGold;
  static Color get glowUmber => _p.glowUmber;
  static Color get glowInk => _p.glowInk;
  static Color get liquidGold => _p.liquidGold;
  static Color get liquidPearl => _p.liquidPearl;
  static Color get liquidCopper => _p.liquidCopper;
  static Color get liquidJade => _p.liquidJade;
  static Color get liquidRose => _p.liquidRose;
  static Color get liquidTint => _p.liquidTint;

  /// 禁止色：任何蓝色残留。保留常量只为在评审时能检索到"不该出现"。
  /// 生产代码**不得**引用此值。
  @Deprecated('蓝色已全面废弃，保留仅用于合规检查')
  static const Color forbiddenBlue = Color(0xFF0042AC);
}

// ===========================================================================
// 二、版式：朱丝栏栅格
// ===========================================================================

/// 栅格与间距。
///
/// 桌面 12 栏 / 平板 8 栏 / 手机 4 栏；栅距 24/20/16；基准 8px，小组件可用 4px。
abstract final class MjGrid {
  /// 基准单位
  static const double unit = 8;

  /// 小组件最小间距（4px）
  static const double unitHalf = 4;

  /// 手机 4 栏
  static const int phoneCols = 4;

  /// 平板 8 栏
  static const int tabletCols = 8;

  /// 桌面 12 栏
  static const int desktopCols = 12;

  /// 手机栅距
  static const double phoneGutter = 16;

  /// 平板栅距
  static const double tabletGutter = 20;

  /// 桌面栅距
  static const double desktopGutter = 24;

  /// 内容最大宽度
  static const double contentMax = 1200;

  // 四边留白 天头:地脚:左右 = 1:1:2:2
  static const EdgeInsets phonePadding = EdgeInsets.symmetric(
    horizontal: 32,
    vertical: 16,
  );
  static const EdgeInsets desktopPadding = EdgeInsets.symmetric(
    horizontal: 48,
    vertical: 24,
  );

  /// 常用间距阶（全部是 8 的倍数，禁止出现 13、17 这类非整数倍）
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;
  static const double s10 = 40;
  static const double s12 = 48;
  static const double s16 = 64;

  /// 断点
  static const double breakpointTablet = 720;
  static const double breakpointDesktop = 1024;
}

/// 圆角：卡片与按钮**同心**，外圆角 = 内圆角 + 缝宽。
abstract final class MjRadius {
  /// 常用外圆角
  static const double outer = 24;

  /// 内圆角 = 外 24 − 缝 8
  static const double inner = 16;

  /// 缝宽
  static const double gap = 8;

  /// 液态玻璃外圆角区间 16–28
  static const double glassMin = 16;
  static const double glassMax = 28;

  /// 胶囊（胶囊按钮、标签）
  static const double pill = 999;
}

// ===========================================================================
// 三、字体：标题衬线 / 正文无衬线
// ===========================================================================

/// 字号阶（与网页版 28px 基线一致）。
abstract final class MjFont {
  /// 正文 15 / 行高 1.7–1.9
  static const double body = 15;
  static const double bodyHeight = 1.75;

  /// 辅助 13
  static const double caption = 13;

  /// 小字 11（仅用于极弱信息）
  static const double tiny = 11;

  /// H 21
  static const double h = 21;

  /// H1 34
  static const double h1 = 34;

  /// display 55
  static const double display = 55;

  /// 正文行高倍数
  static const double lineBody = 1.75;

  /// 标题行高倍数（标题更紧）
  static const double lineTitle = 1.25;

  // 字体族：全部为 GitHub 开源字体子集，随包分发，离线可用。
  //   ZWSansSC ← Noto Sans SC（思源黑体）
  //   ZWWenKai ← LXGW WenKai（霞鹜文楷）
  //   ZWMono   ← JetBrains Mono
  // 生成与改名（OFL 保留名条款）见 tools/make_fonts.py。

  /// 正文无衬线（ZWSansSC / 思源黑体）
  static const String sans = 'ZWSansSC';

  /// 标题衬线（ZWWenKai / 霞鹜文楷）
  static const String serif = 'ZWWenKai';

  /// 等宽（ZWMono / JetBrains Mono）——数字、代码、盘面度数用
  static const String mono = 'ZWMono';

  /// 数字统一等宽，避免跳动时左右晃
  static const List<FontFeature> tabularNums = [FontFeature.tabularFigures()];
}

// ===========================================================================
// 四、动效：只允许四种形变
// ===========================================================================

/// 时长与曲线。
///
/// 只允许：透明度、轻微缩放、路径形态、局部填充。
/// 禁止粒子、3D 翻转、拉伸扭曲。
abstract final class MjMotion {
  /// 微交互 100–200ms
  static const Duration micro = Duration(milliseconds: 160);

  /// 弹窗/抽屉 200–300ms
  static const Duration panel = Duration(milliseconds: 260);

  /// 页面转场 200–300ms
  static const Duration page = Duration(milliseconds: 280);

  /// 液态玻璃融合/形变 300–500ms
  static const Duration glass = Duration(milliseconds: 420);

  /// 大面积转场上限
  static const Duration maxTransition = Duration(milliseconds: 600);

  /// 开屏：约 3 秒（文档要求"慢一点"）
  static const Duration opening = Duration(milliseconds: 3000);

  /// 按压缩放比例 0.97
  static const double pressScale = 0.97;

  /// 水滴回弹 2 次轻微
  static const Curve softOut = Curves.easeOutCubic;
  static const Curve softInOut = Curves.easeInOutCubic;
  static const Curve spring = Curves.easeOutBack;
}

// ===========================================================================
// 五、性能与降级
// ===========================================================================

/// 性能红线。
abstract final class MjPerf {
  /// 单页玻璃元素上限
  static const int maxGlassPerPage = 5;

  /// 目标帧率
  static const int targetFps = 60;

  /// 低端机降级阈值（可用内存 MB）
  static const int lowEndMemoryMb = 2048;
}

// ===========================================================================
// 六、ThemeData 组装
// ===========================================================================

/// 由当前令牌生成全局主题；默认墨金深色，可切换水墨淡灰。
abstract final class MjTheme {
  static ThemeData build([MjThemeStyle style = MjThemeStyle.ink]) {
    MjColors.apply(style);
    final light = style == MjThemeStyle.light;
    final scheme = ColorScheme(
      brightness: light ? Brightness.light : Brightness.dark,
      primary: MjColors.goldBright,
      onPrimary: MjColors.textOnGold,
      secondary: MjColors.goldLine,
      onSecondary: MjColors.textOnGold,
      surface: MjColors.inkBase,
      onSurface: MjColors.textPrimary,
      error: MjColors.error,
      onError: light ? const Color(0xFFFFFFFF) : MjColors.textPrimary,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: light ? Brightness.light : Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: MjColors.inkBase,
      canvasColor: MjColors.inkBase,
      splashFactory: InkRipple.splashFactory,
      fontFamily: MjFont.sans,
    );

    return base.copyWith(
      textTheme: base.textTheme
          .apply(
            bodyColor: MjColors.textPrimary,
            displayColor: MjColors.textPrimary,
            fontFamily: MjFont.sans,
          )
          .copyWith(
            displayLarge: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: MjFont.display,
              height: MjFont.lineTitle,
              color: MjColors.textPrimary,
              letterSpacing: 0.5,
              fontWeight: FontWeight.w500,
            ),
            headlineLarge: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: MjFont.h1,
              height: MjFont.lineTitle,
              color: MjColors.textPrimary,
              fontWeight: FontWeight.w500,
            ),
            headlineMedium: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: MjFont.h,
              height: MjFont.lineTitle,
              color: MjColors.textPrimary,
              fontWeight: FontWeight.w500,
            ),
            bodyLarge: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.body,
              height: MjFont.lineBody,
              color: MjColors.textPrimary,
              fontFeatures: MjFont.tabularNums,
            ),
            bodyMedium: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.body,
              height: MjFont.lineBody,
              color: MjColors.textSecondary,
            ),
            bodySmall: TextStyle(
              fontFamily: MjFont.sans,
              fontSize: MjFont.caption,
              height: MjFont.lineBody,
              color: MjColors.textMuted,
            ),
          ),
      dividerTheme: DividerThemeData(
        color: light ? const Color(0x2E1B1F24) : const Color(0x33C8A96A),
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: light ? const Color(0xFF1B1F24) : const Color(0xE6E4C47F),
          foregroundColor: light ? const Color(0xFFFFFFFF) : MjColors.textOnGold,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: MjGrid.s6),
          shape: const StadiumBorder(),
          elevation: 0,
          textStyle: const TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.body,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MjColors.goldBright,
          backgroundColor: light ? const Color(0xF2FFFFFF) : const Color(0x3317110C),
          side: BorderSide(
            color: light ? const Color(0x471B1F24) : const Color(0x4DF5E7C8),
            width: 1,
          ),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: MjGrid.s6),
          shape: const StadiumBorder(),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: MjColors.goldBright,
          minimumSize: const Size(0, 44),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: light ? const Color(0xFAFAFBFB) : const Color(0xDC1B140E),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedSuperellipseBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: light ? const Color(0xFAFAFAFA) : const Color(0xE81B140E),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedSuperellipseBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
        ),
        headerBackgroundColor: light ? const Color(0x141B1F24) : const Color(0x33C8A96A),
        headerForegroundColor: MjColors.textPrimary,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: light ? const Color(0xF21B1F24) : const Color(0xEB1D160F),
        contentTextStyle: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.caption,
          color: light ? const Color(0xFFFFFFFF) : MjColors.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: const StadiumBorder(),
      ),
      // 表单：纸感浅底 + 细灰边 + 深灰聚焦
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: light ? const Color(0xF2FFFFFF) : const Color(0x5C120D09),
        hintStyle: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.caption,
          color: MjColors.textMuted,
        ),
        labelStyle: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.caption,
          color: MjColors.textSecondary,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: MjGrid.s4,
          vertical: MjGrid.s3 + 2,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          borderSide: BorderSide(
            color: light ? const Color(0x471B1F24) : const Color(0x33FFF1D9),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          borderSide: BorderSide(
            color: light ? const Color(0x2E1B1F24) : const Color(0x2EFFF1D9),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          borderSide: BorderSide(color: MjColors.goldBright, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          borderSide: BorderSide(color: MjColors.error, width: 1.2),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        modalBackgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: MjColors.goldBright,
        linearTrackColor: light ? MjColors.goldLine.withValues(alpha: 0.22) : const Color(0x22C8A96A),
        circularTrackColor: light ? MjColors.goldLine.withValues(alpha: 0.22) : const Color(0x22C8A96A),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(
          color: light
              ? MjColors.goldLine.withValues(alpha: 0.55)
              : const Color(0x66C8A96A),
        ),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? MjColors.goldBright
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(
          light ? const Color(0xFFFFFFFF) : MjColors.textOnGold,
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(MjColors.goldLine.withValues(alpha: 0.25)),
        radius: const Radius.circular(999),
        thickness: const WidgetStatePropertyAll(3),
      ),
      splashColor: MjColors.goldBright.withValues(alpha: 0.08),
      highlightColor: MjColors.goldBright.withValues(alpha: 0.04),
      hoverColor: MjColors.goldBright.withValues(alpha: 0.06),
    );
  }
}
