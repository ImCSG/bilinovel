import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';

/// 发现页顶部的“正对书脊”书架：一本本书竖立在木质搁板上，横向滚动。
/// 点击书脊打开对应书籍详情。
class SpineShelf extends StatelessWidget {
  final List<Novel> books;
  final ValueChanged<Novel> onOpen;

  const SpineShelf({
    super.key,
    required this.books,
    required this.onOpen,
  });

  /// 书脊区域（含搁板与投影）的总高度。
  static const double shelfHeight = 254;
  static const double _plankHeight = 16;
  static const double _plankBottom = 10;
  static const double _booksHeight = shelfHeight - _plankBottom - _plankHeight;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 620),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 16),
            child: child,
          ),
        );
      },
      child: SizedBox(
        height: shelfHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // 背板：底部略深的纸色，让书本有“靠墙”的层次。
            Positioned.fill(
              bottom: _plankBottom,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      kPaper.withOpacity(0),
                      kPaperDeep.withOpacity(0.55),
                    ],
                  ),
                ),
              ),
            ),
            // 书本：横向滚动，每一本竖直站在搁板上。
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: _booksHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                itemCount: books.length,
                separatorBuilder: (_, __) => const SizedBox(width: 9),
                itemBuilder: (context, i) {
                  final novel = books[i];
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: _BookSpine(
                      novel: novel,
                      ordinal: i + 1,
                      onTap: () => onOpen(novel),
                    ),
                  );
                },
              ),
            ),
            // 木质搁板：上亮下暗的渐变 + 底部投影。
            Positioned(
              left: 0,
              right: 0,
              bottom: _plankBottom,
              height: _plankHeight,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(1),
                  ),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFB08A62),
                      Color(0xFF8A6544),
                      Color(0xFF63452E),
                      Color(0xFF48311F),
                    ],
                    stops: [0.0, 0.22, 0.62, 1.0],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.26),
                      blurRadius: 8,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                // 搁板顶面的细亮线，增强木质感。
                child: Column(
                  children: [
                    Container(
                      height: 1,
                      width: double.infinity,
                      color: const Color(0xFFC7A47C),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      height: 1,
                      width: double.infinity,
                      color: Colors.white.withOpacity(0.10),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookSpine extends StatefulWidget {
  final Novel novel;
  final int ordinal;
  final VoidCallback onTap;

  const _BookSpine({
    required this.novel,
    required this.ordinal,
    required this.onTap,
  });

  @override
  State<_BookSpine> createState() => _BookSpineState();
}

class _BookSpineState extends State<_BookSpine> {
  bool _pressed = false;

  static const List<Color> _palette = [
    Color(0xFF32405A), // 藏青
    Color(0xFF7C3B2E), // 砖红
    Color(0xFF3E5545), // 墨绿
    Color(0xFF8B6A35), // 赭黄
    Color(0xFF4C3B5B), // 紫檀
    Color(0xFF2E5559), // 黛青
    Color(0xFF5C4433), // 胡桃
    Color(0xFF3B3A38), // 墨黑
  ];

  static const Color _cream = Color(0xFFF5EDDD);
  static const Color _gold = Color(0xFFE2C48D);

  @override
  Widget build(BuildContext context) {
    final novel = widget.novel;
    final seed = novel.id.abs();
    final paletteIndex = (seed * 7 + novel.title.length) % _palette.length;
    final base = _palette[paletteIndex];
    final width = 55.0 + ((seed * 7) % 5);
    final height = 192.0 + ((seed * 13) % 21);

    final titleRunes = novel.title.replaceAll(RegExp(r'\s+'), '').runes.toList();
    final titleChars = titleRunes.length <= 11
        ? titleRunes
        : [...titleRunes.take(10), '…'.runes.first];
    final authorRunes =
        novel.author.replaceAll(RegExp(r'\s+'), '').runes.toList();
    final authorChars = authorRunes.length <= 5
        ? authorRunes
        : [...authorRunes.take(4), '…'.runes.first];

    final dark = Color.lerp(base, Colors.black, 0.30)!;
    final darker = Color.lerp(base, Colors.black, 0.42)!;
    final light = Color.lerp(base, Colors.white, 0.12)!;

    return Semantics(
      button: true,
      label: '${novel.title}，${novel.author}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(3),
                bottom: Radius.circular(1),
              ),
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [dark, light, base, dark, darker],
                stops: const [0.0, 0.22, 0.48, 0.82, 1.0],
              ),
              border: Border.all(
                color: Colors.black.withOpacity(0.22),
                width: 0.6,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.24),
                  blurRadius: 5,
                  offset: const Offset(2, 3),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                children: [
                  const SizedBox(height: 9),
                  _rule(),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final r in titleChars)
                              Text(
                                String.fromCharCode(r),
                                style: serif(
                                  size: 15.5,
                                  weight: FontWeight.w700,
                                  color: _cream,
                                  height: 1.16,
                                  letterSpacing: 0,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 42,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final r in authorChars)
                              Text(
                                String.fromCharCode(r),
                                style: serif(
                                  size: 9.5,
                                  color: _cream.withOpacity(0.78),
                                  height: 1.18,
                                  letterSpacing: 0,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  _rule(),
                  const SizedBox(height: 5),
                  Text(
                    widget.ordinal.toString().padLeft(2, '0'),
                    style: mono(
                      size: 8,
                      color: _gold.withOpacity(0.78),
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 7),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rule() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 1,
          width: 18,
          color: _gold.withOpacity(0.62),
        ),
        const SizedBox(height: 3),
        Container(
          height: 0.6,
          width: 12,
          color: _gold.withOpacity(0.42),
        ),
      ],
    );
  }
}
