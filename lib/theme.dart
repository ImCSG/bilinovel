import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 极简纸墨风格配色：米白纸底 + 墨色文字 + 单一靛蓝强调。
/// 通过 [AppPalette] 在亮色/暗色之间切换；页面统一引用下面的 k* 取色器，
/// 主题切换时由根组件重建整个界面。
class AppPalette {
  final Color paper;
  final Color paperDeep;
  final Color card;
  final Color ink;
  final Color inkSoft;
  final Color inkFaint;
  final Color line;
  final Color accent;
  final Color accentSoft;
  final Color danger;
  final Color surfaceHigh;

  const AppPalette({
    required this.paper,
    required this.paperDeep,
    required this.card,
    required this.ink,
    required this.inkSoft,
    required this.inkFaint,
    required this.line,
    required this.accent,
    required this.accentSoft,
    required this.danger,
    required this.surfaceHigh,
  });

  static const light = AppPalette(
    paper: Color(0xFFF6F4EF),
    paperDeep: Color(0xFFECE8DF),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF1D1B17),
    inkSoft: Color(0xFF6E685D),
    inkFaint: Color(0xFF9C9588),
    line: Color(0xFFE2DDD2),
    accent: Color(0xFF2B4C7E),
    accentSoft: Color(0xFFE7EDF5),
    danger: Color(0xFFA84A3C),
    surfaceHigh: Color(0xFFEDEAE3),
  );

  static const dark = AppPalette(
    paper: Color(0xFF111110),
    paperDeep: Color(0xFF1A1917),
    card: Color(0xFF1D1C1A),
    ink: Color(0xFFEDEAE2),
    inkSoft: Color(0xFFA9A396),
    inkFaint: Color(0xFF757066),
    line: Color(0xFF302E2A),
    accent: Color(0xFF93B4E6),
    accentSoft: Color(0xFF1E2938),
    danger: Color(0xFFE08375),
    surfaceHigh: Color(0xFF25231F),
  );
}

AppPalette _palette = AppPalette.light;

AppPalette get palette => _palette;
bool get appIsDark => identical(_palette, AppPalette.dark);

/// 切换当前全局调色板（由根组件在亮暗变化时调用）。
void applyPalette(Brightness brightness) {
  _palette = brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
}

Color get kPaper => _palette.paper;
Color get kPaperDeep => _palette.paperDeep;
Color get kCard => _palette.card;
Color get kInk => _palette.ink;
Color get kInkSoft => _palette.inkSoft;
Color get kInkFaint => _palette.inkFaint;
Color get kLine => _palette.line;
Color get kAccent => _palette.accent;
Color get kAccentSoft => _palette.accentSoft;
Color get kDanger => _palette.danger;
Color get kSurfaceHigh => _palette.surfaceHigh;

/// 强调色按钮上的文字/图标颜色。
Color get kOnAccent => appIsDark ? const Color(0xFF0E1622) : Colors.white;

const double kRadius = 14;
const double kRadiusSmall = 10;

/// 极简卡片：纯色表面 + 一像素细边，不带阴影和渐变。
BoxDecoration minimalCard({Color? color, double radius = kRadius}) {
  return BoxDecoration(
    color: color ?? kCard,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: kLine, width: 0.8),
  );
}

const String kSerif = 'serif';
const String kMono = 'monospace';
const String kSans = 'sans-serif';

TextStyle serif({
  double size = 16,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
  String family = kSerif,
}) {
  return TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color ?? kInk,
    height: height,
    letterSpacing: letterSpacing,
  );
}

TextStyle mono({
  double size = 10,
  Color? color,
  FontWeight weight = FontWeight.w500,
  double letterSpacing = 1.6,
}) {
  return TextStyle(
    fontFamily: kMono,
    fontSize: size,
    color: color ?? kInkSoft,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: 1.3,
  );
}

/// 界面正文使用无衬线，标题与阅读正文保留衬线。
TextStyle sans({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontFamily: kSans,
    fontSize: size,
    fontWeight: weight,
    color: color ?? kInk,
    height: height,
    letterSpacing: letterSpacing,
  );
}

ThemeData buildAppTheme(Brightness brightness) {
  applyPalette(brightness);
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: kAccent,
    brightness: brightness,
  ).copyWith(
    primary: kAccent,
    onPrimary: kOnAccent,
    surface: kPaper,
    onSurface: kInk,
    onSurfaceVariant: kInkSoft,
    outline: kLine,
    error: kDanger,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    scaffoldBackgroundColor: kPaper,
    colorScheme: scheme,
    splashFactory: InkRipple.splashFactory,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: kInk,
      displayColor: kInk,
      fontFamily: kSans,
    ),
    iconTheme: IconThemeData(color: kInk),
    appBarTheme: AppBarTheme(
      backgroundColor: kPaper,
      foregroundColor: kInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: kCard,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: kCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: kInk,
      contentTextStyle: sans(size: 13.5, color: kPaper),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? kSurfaceHigh : kCard,
      hintStyle: sans(size: 14.5, color: kInkFaint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: kLine),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: kAccent, width: 1.3),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: kDanger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: kDanger, width: 1.3),
      ),
    ),
    dividerTheme: DividerThemeData(color: kLine, thickness: 0.8, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: kAccent),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: kAccent,
      selectionColor: kAccent.withOpacity(0.24),
      selectionHandleColor: kAccent,
    ),
  );
}

SystemUiOverlayStyle appSystemUiStyle() {
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: appIsDark ? Brightness.light : Brightness.dark,
    statusBarBrightness: appIsDark ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: kPaper,
    systemNavigationBarIconBrightness:
        appIsDark ? Brightness.light : Brightness.dark,
  );
}

/// 纯色纸面底：删除旧版档案网格线，保持极简。
class PaperBackdrop extends StatelessWidget {
  const PaperBackdrop({super.key, required this.child, this.grid = false});

  final Widget child;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: kPaper,
      child: child,
    );
  }
}
