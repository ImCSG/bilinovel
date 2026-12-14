import 'package:flutter/material.dart';

/// 配色取自 Wenku8_Flutter 的纸面阅读风格：米白纸底 + 墨色文字 + 靛蓝强调。
const Color kPaper = Color(0xFFF4F1E8);
const Color kPaperDeep = Color(0xFFECE7D9);
const Color kCard = Color(0xFFFAF8F2);
const Color kInk = Color(0xFF1F1D18);
const Color kInkSoft = Color(0xFF6F6A5E);
const Color kInkFaint = Color(0xFF9A9486);
const Color kLine = Color(0xFFDCD6C6);
const Color kAccent = Color(0xFF2B4C7E);
const Color kAccentSoft = Color(0xFFE4EAF3);
const Color kDanger = Color(0xFFA84A3C);

const String kSerif = 'serif';
const String kMono = 'monospace';
const String kSans = 'sans-serif';

TextStyle serif({
  double size = 16,
  FontWeight weight = FontWeight.w400,
  Color color = kInk,
  double? height,
  double? letterSpacing,
  String family = kSerif,
}) {
  return TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

TextStyle mono({
  double size = 10,
  Color color = kInkSoft,
  FontWeight weight = FontWeight.w500,
  double letterSpacing = 1.6,
}) {
  return TextStyle(
    fontFamily: kMono,
    fontSize: size,
    color: color,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: 1.3,
  );
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: kPaper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kAccent,
      brightness: Brightness.light,
      surface: kPaper,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: kInk,
      displayColor: kInk,
      fontFamily: kSerif,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: kPaper,
      foregroundColor: kInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: kCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: kInk,
      contentTextStyle: serif(size: 14, color: kPaper),
      behavior: SnackBarBehavior.floating,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kCard,
      hintStyle: serif(size: 15, color: kInkFaint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kLine),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: kAccent, width: 1.4),
      ),
    ),
  );
}

/// 纸面底纹：淡淡的斜向网格线，模拟档案纸。
class PaperBackdrop extends StatelessWidget {
  const PaperBackdrop({super.key, required this.child, this.grid = true});

  final Widget child;
  final bool grid;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: const BoxDecoration(color: kPaper),
          ),
        ),
        if (grid)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _PaperGridPainter()),
            ),
          ),
        child,
      ],
    );
  }
}

class _PaperGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = kLine.withOpacity(0.38)
      ..strokeWidth = 0.8;
    const step = 34.0;
    for (double x = -size.height; x < size.width; x += step * 2) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height * 0.55, 0),
        paint,
      );
    }
    for (double x = 0; x < size.width + size.height; x += step * 2) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x - size.height * 0.55, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
