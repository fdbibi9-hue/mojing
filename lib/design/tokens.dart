/// 墨荆设计令牌（单一来源 · v2.5.0 简约东方留白体系）
///
/// 全部色彩、字体层级、同心圆角、间距、边框与动效参数集中收口在此，
/// 任何页面与组件只能引用这里，禁止散落硬编码色值，严格零蓝色。
library;

import '../ui_kit.dart';

// ===========================================================================
// 一、色彩：墨韵暗色（默认） / 宣纸浅色（双主题，严格零蓝色）
// ===========================================================================

/// 整体颜色风格。
enum MjThemeStyle { ink, light }

extension MjThemeStyleX on MjThemeStyle {
  /// 持久化标识
  String get id => this == MjThemeStyle.light ? 'light' : 'ink';

  /// 界面展示名
  String get label => this == MjThemeStyle.light ? '宣纸浅色' : '墨韵暗色';

  /// 副标题
  String get note => this == MjThemeStyle.light
      ? '温润宣纸暖白底、素纸卡片、墨黑主字与暖金墨线'
      : '当前默认：深墨温底、鎏金细线、象牙暖字';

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
/// 所有页面与组件统一引用 `MjColors.xxx`，切换 [MjThemeStyle] 后整套颜色即时变化。
/// 全站严格零蓝色，仅使用墨黑 / 宣纸暖白 / 暖灰 / 鎏金 / 玉翠 / 朱砂等东方雅致色系。
abstract final class MjColors {
  static MjThemeStyle _style = MjThemeStyle.ink;
  static bool _eyeCare = false;

  /// 当前风格
  static MjThemeStyle get style => _style;
  static bool get isLight => _style == MjThemeStyle.light || _eyeCare;
  static bool get isEyeCare => _eyeCare;

  /// 应用主题色板；eyeCare=true 时全站切换到护眼暖纸色板。
  static void apply(MjThemeStyle style, {bool eyeCare = false}) {
    _style = style;
    _eyeCare = eyeCare;
  }

  /// 墨韵暗色（默认）：温润黑曜墨底 + 鎏金发丝线 + 象牙暖白主字。
  static const MjPalette _ink = MjPalette(
    inkDeepest: Color(0xFF0A0705),
    inkBase: Color(0xFF0F0B08),
    inkCard: Color(0xCC18120D),
    inkRaised: Color(0xE6201812),
    goldLine: Color(0xFFC9A96E),
    goldBright: Color(0xFFE5C682),
    textPrimary: Color(0xFFF6EAD0),
    textSecondary: Color(0xFFCBBBA0),
    textMuted: Color(0xFF9E8F76),
    textOnGold: Color(0xFF151009),
    jade: Color(0xFF7CB698),
    amber: Color(0xFFD2A45A),
    error: Color(0xFFC85B4B),
    glassFace: Color(0xB818120D),
    glassHighlight: Color(0x33C9A96E),
    shadowWarm: Color(0x66000000),
    glowGold: Color(0x14C9A96E),
    glowUmber: Color(0x0F8A6838),
    glowInk: Color(0x0D323A2E),
    liquidGold: Color(0xFFE5C682),
    liquidPearl: Color(0xFFF7EEDB),
    liquidCopper: Color(0xFFB36D4C),
    liquidJade: Color(0xFF5D927A),
    liquidRose: Color(0xFFB87B80),
    liquidTint: Color(0xFF18120D),
  );

  /// 宣纸浅色：温润宣纸暖白底 + 素白浮纸卡 + 徽墨主字 + 暖铜金细线 + 朱砂印泥点缀。
  static const MjPalette _light = MjPalette(
    inkDeepest: Color(0xFFEBE4D7),
    inkBase: Color(0xFFF5F1E8),
    inkCard: Color(0xF2FBF9F4),
    inkRaised: Color(0xFFFFFEFC),
    goldLine: Color(0xFFCBBCA4),
    goldBright: Color(0xFF231C15),
    textPrimary: Color(0xFF1A1510),
    textSecondary: Color(0xFF4F463C),
    textMuted: Color(0xFF6B6053),
    textOnGold: Color(0xFFFAF7F1),
    jade: Color(0xFF3A6B58),
    amber: Color(0xFF8E632D),
    error: Color(0xFFA83B2C),
    glassFace: Color(0xE8FBF9F4),
    glassHighlight: Color(0x2E9C8A70),
    shadowWarm: Color(0x1F2A2014),
    glowGold: Color(0x148E6A38),
    glowUmber: Color(0x109E8B70),
    glowInk: Color(0x0C3A3228),
    liquidGold: Color(0xFF2B2219),
    liquidPearl: Color(0xFFFFFFFF),
    liquidCopper: Color(0xFF9C7B58),
    liquidJade: Color(0xFF586E64),
    liquidRose: Color(0xFFB28F88),
    liquidTint: Color(0xFFF8F4EC),
  );

  /// 护眼暖纸：全站所有界面统一使用暖纸底、墨色正文与柔和暖金。
  static const MjPalette _eyeCarePalette = MjPalette(
    inkDeepest: Color(0xFFE2D2AE),
    inkBase: Color(0xFFF3E7C9),
    inkCard: Color(0xF7F8EFD9),
    inkRaised: Color(0xFFFCF6E7),
    goldLine: Color(0xFFBFA36E),
    goldBright: Color(0xFF6B4A1D),
    textPrimary: Color(0xFF342616),
    textSecondary: Color(0xFF5A4730),
    textMuted: Color(0xFF7D684C),
    textOnGold: Color(0xFFFFF9EC),
    jade: Color(0xFF4F7A63),
    amber: Color(0xFF8F5F23),
    error: Color(0xFFA63C2C),
    glassFace: Color(0xE8F8EFD9),
    glassHighlight: Color(0x2E9C8A70),
    shadowWarm: Color(0x1F2A2014),
    glowGold: Color(0x148E6A38),
    glowUmber: Color(0x109E8B70),
    glowInk: Color(0x0C3A3228),
    liquidGold: Color(0xFF6B4A1D),
    liquidPearl: Color(0xFFFFFDF6),
    liquidCopper: Color(0xFF9C7B58),
    liquidJade: Color(0xFF586E64),
    liquidRose: Color(0xFFB28F88),
    liquidTint: Color(0xFFF8F1DF),
  );

  static MjPalette get _p => _eyeCare
      ? _eyeCarePalette
      : (_style == MjThemeStyle.light ? _light : _ink);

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

  // ── 语义令牌（供全站共享组件统一取值，避免组件内散落硬编码）──

  /// 朱砂印泥强调色（印章、必要提醒角标、重要警示）。
  static Color get cinnabar =>
      isLight ? const Color(0xFFA83B2C) : const Color(0xFFC85B4B);

  /// 1px 常规发丝线边框：哑光暖金细线，透明度约 0.14–0.22，避免刺眼高光。
  static Color get hairline => isLight
      ? const Color(0x2E9C8A70)
      : const Color(0x33C9A96E);

  /// 1px 加强发丝线边框（选中态、输入框、悬浮栏）。
  static Color get hairlineStrong => isLight
      ? const Color(0x4D6E5D46)
      : const Color(0x47C9A96E);

  /// 柔和次级底面（内嵌块、未选胶囊、表格表头）。
  static Color get surfaceSubtle => isLight
      ? const Color(0xB8EFE9DC)
      : const Color(0x8C1E1711);

  /// 悬浮浮层底面（页头胶囊、底栏、底部抽屉）。
  static Color get surfaceFloating => isLight
      ? const Color(0xF5FCF9F4)
      : const Color(0xEB1A140F);

  /// 沉浸光场三段底色（上 / 中 / 下）。
  static Color get backdropTop => _eyeCare
      ? const Color(0xFFF6EBD0)
      : (isLight ? const Color(0xFFF8F5EE) : const Color(0xFF0E0A07));
  static Color get backdropMid => _eyeCare
      ? const Color(0xFFF0E2C2)
      : (isLight ? const Color(0xFFF4EFE4) : const Color(0xFF130E0A));
  static Color get backdropBottom => _eyeCare
      ? const Color(0xFFE8D7B2)
      : (isLight ? const Color(0xFFECE5D8) : const Color(0xFF090604));

  /// 卡片柔和阴影色。
  static Color get cardShadow => isLight
      ? const Color(0x142A2014)
      : const Color(0x4D000000);

  /// 弹窗 / 底部抽屉遮罩色。
  static Color get modalBarrier => isLight
      ? const Color(0x521A1510)
      : const Color(0xB3000000);

  /// 主胶囊按钮三段渐变（克制哑光暖金 / 宣纸徽墨，避免浮夸高光）。
  static Color get btnPrimaryTop =>
      isLight ? const Color(0xFF2E261C) : const Color(0xE8D4B06A);
  static Color get btnPrimaryMid =>
      isLight ? const Color(0xFF231C15) : const Color(0xE0C9A96E);
  static Color get btnPrimaryBottom =>
      isLight ? const Color(0xFF1A140F) : const Color(0xD8B89558);

  /// 次胶囊按钮底色（轻盈通透）。
  static Color get btnSecondaryFace =>
      isLight ? const Color(0xB8FFFEFC) : const Color(0x731E1711);

  /// 页头悬浮胶囊两段渐变。
  static Color get headerTop =>
      isLight ? const Color(0xF7FFFEFC) : const Color(0xE6201812);
  static Color get headerBottom =>
      isLight ? const Color(0xEFF5EFE3) : const Color(0xD916100B);

  /// K 线 / 趋势涨跌色（玉翠升 / 朱砂降，严格零蓝色）。
  static Color get chartUp =>
      isLight ? const Color(0xFF2F7D5B) : const Color(0xFF5FB08A);
  static Color get chartDown =>
      isLight ? const Color(0xFFB34133) : const Color(0xFFD06050);

  /// 开屏页渐层色（跟随主题）。
  static Color get openingBg =>
      isLight ? const Color(0xFFF6F2E9) : const Color(0xFF0C0805);
  static Color get openingMid =>
      isLight ? const Color(0xFFECE5D6) : const Color(0xFF18110C);
  static Color get openingAccent =>
      isLight ? const Color(0xFF231C15) : const Color(0xFFE5C682);

  /// 护眼暖纸底：阅读长文时铺在解读卡片正文区。
  static Color get eyeCarePaper =>
      isLight ? const Color(0xFFF3E7C9) : const Color(0xFF292014);

  /// 护眼暖纸上的正文墨色。
  static Color get eyeCareInk =>
      isLight ? const Color(0xFF342616) : const Color(0xFFF2E2BC);

  /// 对话框 / 确认框纸面。
  static Color get dialogFace //
      => isLight ? _light.inkRaised : const Color(0xFF1D1610);

  /// 纸面纯白/象牙高光。
  static Color get paperWhite =>
      isLight ? _light.liquidPearl : _ink.liquidPearl;

  /// 主题预览卡：固定展示对应风格，不随当前主题翻转。
  static const Color previewLightTop = Color(0xFFF7F3EA);
  static const Color previewLightBottom = Color(0xFFEAE2D3);
  static const Color previewLightLine = Color(0xFF231C15);
  static const Color previewLightSoft = Color(0xFFA89982);
  static const Color previewLightCard = Color(0xFFFFFEFC);
  static const Color previewInkTop = Color(0xFF1D1610);
  static const Color previewInkBottom = Color(0xFF0A0705);
  static const Color previewInkLine = Color(0xFFE5C682);
  static const Color previewInkSoft = Color(0x99F6EAD0);
  static const Color previewInkCard = Color(0x33FFFFFF);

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
  static const double unit = 8;
  static const double unitHalf = 4;

  static const int phoneCols = 4;
  static const int tabletCols = 8;
  static const int desktopCols = 12;

  static const double phoneGutter = 16;
  static const double tabletGutter = 20;
  static const double desktopGutter = 24;

  static const double contentMax = 1200;

  static const EdgeInsets phonePadding = EdgeInsets.symmetric(
    horizontal: 24,
    vertical: 16,
  );
  static const EdgeInsets desktopPadding = EdgeInsets.symmetric(
    horizontal: 48,
    vertical: 24,
  );

  /// 常用间距阶（全部是 4/8 的倍数）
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

/// 圆角：卡片与按钮**同心**，外圆角 = 内圆角 + 缝宽（24 = 16 + 8）。
abstract final class MjRadius {
  static const double outer = 24;
  static const double inner = 16;
  static const double gap = 8;
  static const double glassMin = 16;
  static const double glassMax = 28;
  static const double pill = 999;
}

// ===========================================================================
// 三、字体：标题衬线 / 正文无衬线 / 数字等宽
// ===========================================================================

abstract final class MjFont {
  static const double body = 15;
  static const double bodyHeight = 1.75;
  static const double caption = 13;
  static const double tiny = 11;
  static const double h = 21;
  static const double h1 = 34;
  static const double display = 55;

  static const double lineBody = 1.75;
  static const double lineTitle = 1.35;
  static const double lineSection = 1.65;

  static const String sans = 'ZWSansSC';
  static const String serif = 'ZWWenKai';
  static const String mono = 'ZWMono';

  static const List<FontFeature> tabularNums = [FontFeature.tabularFigures()];
}

// ===========================================================================
// 四、动效：克制轻量，GPU 友好（200–280ms）
// ===========================================================================

abstract final class MjMotion {
  static const Duration micro = Duration(milliseconds: 150);
  static const Duration panel = Duration(milliseconds: 240);
  static const Duration page = Duration(milliseconds: 260);
  static const Duration glass = Duration(milliseconds: 360);
  static const Duration maxTransition = Duration(milliseconds: 520);
  static const Duration opening = Duration(milliseconds: 3000);

  static const double pressScale = 0.97;

  /// Apple 官网节奏：快速起步、柔和收尾，无过度回弹
  static const Curve appleEase = Cubic(0.22, 1.0, 0.36, 1.0);

  static const Curve softOut = Curves.easeOutCubic;
  static const Curve softInOut = Curves.easeInOutCubic;
  static const Curve spring = Curves.easeOutBack;
}

// ===========================================================================
// 五、性能与降级
// ===========================================================================

abstract final class MjPerf {
  /// 单页玻璃元素上限
  static const int maxGlassPerPage = 5;

  /// 目标帧率
  static const int targetFps = 60;

  /// 低端机降级阈值（可用内存 MB）
  static const int lowEndMemoryMb = 2048;
}

// ===========================================================================
// 六、ThemeData 组装（全组件统一令牌，杜绝任何 Material 默认蓝色）
// ===========================================================================

abstract final class MjTheme {
  static ThemeData build([MjThemeStyle style = MjThemeStyle.ink, bool eyeCare = false]) {
    MjColors.apply(style, eyeCare: eyeCare);
    final light = eyeCare || style == MjThemeStyle.light;
    final scheme = ColorScheme(
      brightness: light ? Brightness.light : Brightness.dark,
      primary: MjColors.goldBright,
      onPrimary: MjColors.textOnGold,
      secondary: MjColors.goldLine,
      onSecondary: MjColors.textOnGold,
      surface: MjColors.inkBase,
      onSurface: MjColors.textPrimary,
      surfaceContainerHighest: MjColors.inkRaised,
      outline: MjColors.hairline,
      outlineVariant: MjColors.hairline,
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
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: _MjFadeUpPageTransitionsBuilder(),
          TargetPlatform.iOS: _MjFadeUpPageTransitionsBuilder(),
          TargetPlatform.windows: _MjFadeUpPageTransitionsBuilder(),
          TargetPlatform.macOS: _MjFadeUpPageTransitionsBuilder(),
          TargetPlatform.linux: _MjFadeUpPageTransitionsBuilder(),
          TargetPlatform.fuchsia: _MjFadeUpPageTransitionsBuilder(),
        },
      ),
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
              letterSpacing: 0.6,
              fontWeight: FontWeight.w500,
            ),
            headlineLarge: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: MjFont.h1,
              height: MjFont.lineTitle,
              color: MjColors.textPrimary,
              letterSpacing: 0.4,
              fontWeight: FontWeight.w500,
            ),
            headlineMedium: TextStyle(
              fontFamily: MjFont.serif,
              fontSize: MjFont.h,
              height: MjFont.lineTitle,
              color: MjColors.textPrimary,
              letterSpacing: 0.3,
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
        color: MjColors.hairline,
        thickness: 1,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: MjColors.goldBright,
          foregroundColor: MjColors.textOnGold,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: MjGrid.s6),
          shape: const StadiumBorder(),
          elevation: 0,
          textStyle: const TextStyle(
            fontFamily: MjFont.sans,
            fontSize: MjFont.body,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: MjColors.goldBright,
          backgroundColor: MjColors.btnSecondaryFace,
          side: BorderSide(color: MjColors.hairlineStrong, width: 1),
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
        backgroundColor: MjColors.dialogFace,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MjRadius.outer),
          side: BorderSide(color: MjColors.hairline, width: 1),
        ),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: MjColors.dialogFace,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MjRadius.outer),
          side: BorderSide(color: MjColors.hairline, width: 1),
        ),
        headerBackgroundColor: MjColors.surfaceSubtle,
        headerForegroundColor: MjColors.textPrimary,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: light ? const Color(0xF5231C15) : const Color(0xF5221A13),
        contentTextStyle: TextStyle(
          fontFamily: MjFont.sans,
          fontSize: MjFont.caption,
          color: light ? const Color(0xFFFAF7F1) : MjColors.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MjRadius.pill),
          side: BorderSide(color: MjColors.hairline, width: 0.8),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: light ? MjColors.inkRaised : MjColors.surfaceSubtle,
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
          borderSide: BorderSide(color: MjColors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          borderSide: BorderSide(color: MjColors.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MjRadius.inner),
          borderSide: BorderSide(color: MjColors.goldBright, width: 1.4),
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MjRadius.outer),
          ),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: MjColors.goldBright,
        linearTrackColor: MjColors.goldLine.withValues(alpha: 0.2),
        circularTrackColor: MjColors.goldLine.withValues(alpha: 0.2),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: BorderSide(color: MjColors.hairlineStrong),
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? MjColors.goldBright
              : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(MjColors.textOnGold),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? MjColors.textOnGold
              : MjColors.textMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? MjColors.goldBright
              : MjColors.surfaceSubtle,
        ),
        trackOutlineColor: WidgetStatePropertyAll(MjColors.hairline),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? MjColors.goldBright
              : MjColors.textMuted,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: MjColors.goldBright,
        inactiveTrackColor: MjColors.goldLine.withValues(alpha: 0.22),
        thumbColor: MjColors.goldBright,
        overlayColor: MjColors.goldBright.withValues(alpha: 0.14),
        trackHeight: 3,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: MjColors.goldBright,
        selectionColor: MjColors.goldBright.withValues(alpha: 0.24),
        selectionHandleColor: MjColors.goldBright,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(MjColors.goldLine.withValues(alpha: 0.28)),
        radius: const Radius.circular(MjRadius.pill),
        thickness: const WidgetStatePropertyAll(3),
      ),
      splashColor: MjColors.goldBright.withValues(alpha: 0.08),
      highlightColor: MjColors.goldBright.withValues(alpha: 0.04),
      hoverColor: MjColors.goldBright.withValues(alpha: 0.06),
    );
  }
}

/// 轻量页面转场：短距上移 + 淡入，避免重型合成层掉帧。
class _MjFadeUpPageTransitionsBuilder extends PageTransitionsBuilder {
  const _MjFadeUpPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: MjMotion.softOut,
      reverseCurve: MjMotion.softInOut,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.016),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}


// ===========================================================================
// 八、顶部悬浮导航 · 液态玻璃 7 档特效令牌（ink / light 双主题独立配置，严格零蓝色）
// ===========================================================================

/// 固定 7 档特效强度：0% / 20% / 35% / 50% / 65% / 80% / 100%
const List<int> kGlassFxLevels = [0, 20, 35, 50, 65, 80, 100];

/// 单一档位的液态玻璃与光感参数。
class MjGlassFxLevelParams {
  const MjGlassFxLevelParams({
    required this.bgOpacity,
    required this.blurSigma,
    required this.highlight,
    required this.innerShadow,
    required this.floatShadow,
    required this.ambient,
    required this.scrollRange,
  });

  /// 背景不透明度（0.0 ~ 1.0）
  final double bgOpacity;

  /// 背景模糊半径 sigma（受 maxBlurSigma 上限约束）
  final double blurSigma;

  /// 边缘高光强度（0.0 ~ 1.0）
  final double highlight;

  /// 内阴影 / 折射强度（0.0 ~ 1.0）
  final double innerShadow;

  /// 悬浮阴影强度（0.0 ~ 1.0）
  final double floatShadow;

  /// 顶部环境光强度（0.0 ~ 1.0）
  final double ambient;

  /// 滚动三态过渡幅度（0.0 ~ 1.0）
  final double scrollRange;

  MjGlassFxLevelParams clamped({double maxBlurSigma = 24.0}) =>
      MjGlassFxLevelParams(
        bgOpacity: bgOpacity.clamp(0.0, 1.0),
        blurSigma: blurSigma.clamp(0.0, maxBlurSigma),
        highlight: highlight.clamp(0.0, 1.0),
        innerShadow: innerShadow.clamp(0.0, 1.0),
        floatShadow: floatShadow.clamp(0.0, 1.0),
        ambient: ambient.clamp(0.0, 1.0),
        scrollRange: scrollRange.clamp(0.0, 1.0),
      );

  static MjGlassFxLevelParams lerp(
    MjGlassFxLevelParams a,
    MjGlassFxLevelParams b,
    double t,
  ) {
    final k = t.clamp(0.0, 1.0);
    double mix(double x, double y) => x + (y - x) * k;
    return MjGlassFxLevelParams(
      bgOpacity: mix(a.bgOpacity, b.bgOpacity),
      blurSigma: mix(a.blurSigma, b.blurSigma),
      highlight: mix(a.highlight, b.highlight),
      innerShadow: mix(a.innerShadow, b.innerShadow),
      floatShadow: mix(a.floatShadow, b.floatShadow),
      ambient: mix(a.ambient, b.ambient),
      scrollRange: mix(a.scrollRange, b.scrollRange),
    );
  }

  Map<String, dynamic> toJson() => {
        'bgOpacity': bgOpacity,
        'blurSigma': blurSigma,
        'highlight': highlight,
        'innerShadow': innerShadow,
        'floatShadow': floatShadow,
        'ambient': ambient,
        'scrollRange': scrollRange,
      };
}

/// 双主题独立的液态玻璃色彩（严格零蓝色，不共用同一套色值）。
class MjGlassFxThemeColors {
  const MjGlassFxThemeColors({
    required this.surfaceBase,
    required this.edgeHighlight,
    required this.brandShimmer,
    required this.innerRefract,
    required this.divider,
    required this.shadow,
    required this.ambientGlow,
    required this.scrimBase,
  });

  final Color surfaceBase;
  final Color edgeHighlight;
  final Color brandShimmer;
  final Color innerRefract;
  final Color divider;
  final Color shadow;
  final Color ambientGlow;
  final Color scrimBase;

  /// 墨韵暗色：深灰黑温润底 + 中性微冷白与鎏金微光 + 柔和暖黑影（零蓝色）
  static const MjGlassFxThemeColors ink = MjGlassFxThemeColors(
    surfaceBase: Color(0xFF17120E),
    edgeHighlight: Color(0xFFF5F1EA),
    brandShimmer: Color(0xFFC9A96E),
    innerRefract: Color(0xFFEAD9BA),
    divider: Color(0xFFD8C7A8),
    shadow: Color(0xFF050403),
    ambientGlow: Color(0xFFEFE3CC),
    scrimBase: Color(0xFF0F0B08),
  );

  /// 宣纸浅色：宣纸暖白低透明叠层 + 柔和白高光 + 浅暖灰影（零蓝色）
  static const MjGlassFxThemeColors light = MjGlassFxThemeColors(
    surfaceBase: Color(0xFFFAF6EE),
    edgeHighlight: Color(0xFFFFFFFF),
    brandShimmer: Color(0xFF9B7432),
    innerRefract: Color(0xFFFFFDF8),
    divider: Color(0xFF3A3228),
    shadow: Color(0xFF282119),
    ambientGlow: Color(0xFFFFFCF4),
    scrimBase: Color(0xFFF4EFE4),
  );

  static MjGlassFxThemeColors of(MjThemeStyle style) =>
      style == MjThemeStyle.light ? light : ink;
}

/// 7 档液态玻璃特效本地默认值（墨韵暗色与宣纸浅色分别配置）。
abstract final class MjGlassFxDefaults {
  static const int defaultLevel = 65;
  static const double maxBlurSigma = 24.0;

  static const Map<int, MjGlassFxLevelParams> inkParams = {
    0: MjGlassFxLevelParams(
      bgOpacity: 0.92,
      blurSigma: 0,
      highlight: 0,
      innerShadow: 0,
      floatShadow: 0,
      ambient: 0,
      scrollRange: 0.10,
    ),
    20: MjGlassFxLevelParams(
      bgOpacity: 0.84,
      blurSigma: 6,
      highlight: 0.12,
      innerShadow: 0.10,
      floatShadow: 0.12,
      ambient: 0.08,
      scrollRange: 0.25,
    ),
    35: MjGlassFxLevelParams(
      bgOpacity: 0.78,
      blurSigma: 10,
      highlight: 0.20,
      innerShadow: 0.16,
      floatShadow: 0.18,
      ambient: 0.14,
      scrollRange: 0.40,
    ),
    50: MjGlassFxLevelParams(
      bgOpacity: 0.70,
      blurSigma: 14,
      highlight: 0.28,
      innerShadow: 0.23,
      floatShadow: 0.26,
      ambient: 0.20,
      scrollRange: 0.52,
    ),
    65: MjGlassFxLevelParams(
      bgOpacity: 0.62,
      blurSigma: 18,
      highlight: 0.35,
      innerShadow: 0.30,
      floatShadow: 0.35,
      ambient: 0.25,
      scrollRange: 0.65,
    ),
    80: MjGlassFxLevelParams(
      bgOpacity: 0.54,
      blurSigma: 21,
      highlight: 0.45,
      innerShadow: 0.38,
      floatShadow: 0.44,
      ambient: 0.32,
      scrollRange: 0.82,
    ),
    100: MjGlassFxLevelParams(
      bgOpacity: 0.46,
      blurSigma: 24,
      highlight: 0.58,
      innerShadow: 0.48,
      floatShadow: 0.54,
      ambient: 0.40,
      scrollRange: 1.00,
    ),
  };

  static const Map<int, MjGlassFxLevelParams> lightParams = {
    0: MjGlassFxLevelParams(
      bgOpacity: 0.96,
      blurSigma: 0,
      highlight: 0,
      innerShadow: 0,
      floatShadow: 0,
      ambient: 0,
      scrollRange: 0.10,
    ),
    20: MjGlassFxLevelParams(
      bgOpacity: 0.88,
      blurSigma: 6,
      highlight: 0.16,
      innerShadow: 0.08,
      floatShadow: 0.08,
      ambient: 0.10,
      scrollRange: 0.25,
    ),
    35: MjGlassFxLevelParams(
      bgOpacity: 0.82,
      blurSigma: 10,
      highlight: 0.26,
      innerShadow: 0.14,
      floatShadow: 0.13,
      ambient: 0.16,
      scrollRange: 0.40,
    ),
    50: MjGlassFxLevelParams(
      bgOpacity: 0.76,
      blurSigma: 14,
      highlight: 0.35,
      innerShadow: 0.20,
      floatShadow: 0.19,
      ambient: 0.23,
      scrollRange: 0.52,
    ),
    65: MjGlassFxLevelParams(
      bgOpacity: 0.70,
      blurSigma: 18,
      highlight: 0.45,
      innerShadow: 0.25,
      floatShadow: 0.25,
      ambient: 0.30,
      scrollRange: 0.65,
    ),
    80: MjGlassFxLevelParams(
      bgOpacity: 0.62,
      blurSigma: 21,
      highlight: 0.56,
      innerShadow: 0.32,
      floatShadow: 0.33,
      ambient: 0.38,
      scrollRange: 0.82,
    ),
    100: MjGlassFxLevelParams(
      bgOpacity: 0.54,
      blurSigma: 24,
      highlight: 0.68,
      innerShadow: 0.40,
      floatShadow: 0.42,
      ambient: 0.46,
      scrollRange: 1.00,
    ),
  };

  /// 档位中文描述（用于“我的 → 外观/特效”界面）。
  static String levelHint(int level) => switch (level) {
        0 => '关闭玻璃与光感，纯静态最省电',
        20 => '极简轻感，适合低端设备或省电',
        35 => '轻度通透，兼顾低功耗',
        50 => '均衡通透，轻盈流畅',
        65 => '日常默认，质感与性能平衡',
        80 => '进阶液态玻璃，层次更鲜明',
        100 => '完整液态玻璃与沉浸光感',
        _ => '均衡通透',
      };
}
