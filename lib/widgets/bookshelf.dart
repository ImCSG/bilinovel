import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'common.dart';

/// 仿参考 UI 的 3D 书架转盘：中间一本大封面，两侧是倾斜的书脊，可左右滑动切换。
class BookshelfCarousel extends StatefulWidget {
  final List<Novel> books;
  final ValueChanged<Novel> onTap;
  final double height;

  const BookshelfCarousel({
    super.key,
    required this.books,
    required this.onTap,
    this.height = 330,
  });

  @override
  State<BookshelfCarousel> createState() => _BookshelfCarouselState();
}

class _BookshelfCarouselState extends State<BookshelfCarousel> {
  static const _spinePalette = [
    [Color(0xFF2E4057), Color(0xFF4A6079)],
    [Color(0xFF5B4636), Color(0xFF7C6250)],
    [Color(0xFF3F5A4A), Color(0xFF5D7F6A)],
    [Color(0xFF6B3A3A), Color(0xFF8C5454)],
    [Color(0xFF4A4460), Color(0xFF6C6487)],
    [Color(0xFF3A5559), Color(0xFF57797E)],
  ];

  int _index = 0;
  double _dragDx = 0;

  @override
  void didUpdateWidget(covariant BookshelfCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.books.isEmpty) {
      _index = 0;
    } else if (_index >= widget.books.length) {
      _index = 0;
    }
  }

  void _go(int delta) {
    if (widget.books.length < 2) return;
    setState(() {
      _index = (_index + delta) % widget.books.length;
      if (_index < 0) _index += widget.books.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final books = widget.books;
    if (books.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text('书架上还没有书', style: serif(size: 13, color: kInkFaint)),
        ),
      );
    }
    final current = books[_index];
    final prev = books[(_index - 1 + books.length) % books.length];
    final next = books[(_index + 1) % books.length];
    final hasSides = books.length > 1;

    return SizedBox(
      height: widget.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _dragDx = 0,
        onHorizontalDragUpdate: (d) => _dragDx += d.delta.dx,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (_dragDx < -24 || v < -180) {
            _go(1);
          } else if (_dragDx > 24 || v > 180) {
            _go(-1);
          }
          _dragDx = 0;
        },
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // 底部投影
            Positioned(
              bottom: 58,
              child: Container(
                width: 240,
                height: 18,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: [
                    BoxShadow(
                      color: kInk.withOpacity(0.16),
                      blurRadius: 22,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
            if (hasSides)
              Positioned(
                left: 12,
                child: _SpineBook(
                  key: ValueKey('l-${prev.id}'),
                  novel: prev,
                  colors: _spinePalette[(_index - 1 + books.length) % _spinePalette.length],
                  angle: 0.32,
                  dir: -1,
                  onTap: () => widget.onTap(prev),
                ),
              ),
            if (hasSides)
              Positioned(
                right: 12,
                child: _SpineBook(
                  key: ValueKey('r-${next.id}'),
                  novel: next,
                  colors: _spinePalette[(_index + 1) % _spinePalette.length],
                  angle: -0.32,
                  dir: 1,
                  onTap: () => widget.onTap(next),
                ),
              ),
            // 中央封面
            GestureDetector(
              onTap: () => widget.onTap(current),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: _CenterBook(
                  key: ValueKey('c-${current.id}'),
                  novel: current,
                ),
              ),
            ),
            // 底部编号与翻页
            Positioned(
              bottom: 10,
              left: 24,
              right: 24,
              child: Row(
                children: [
                  Text(
                    'NO.${(_index + 1).toString().padLeft(3, '0')}',
                    style: mono(size: 10, color: kInkFaint, letterSpacing: 1.8),
                  ),
                  const Spacer(),
                  if (hasSides) ...[
                    _ArrowButton(
                      icon: Icons.chevron_left,
                      onTap: () => _go(-1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(_index + 1).toString().padLeft(2, '0')} / '
                      '${books.length.toString().padLeft(2, '0')}',
                      style: mono(size: 10, color: kInkSoft, letterSpacing: 1.4),
                    ),
                    const SizedBox(width: 8),
                    _ArrowButton(
                      icon: Icons.chevron_right,
                      onTap: () => _go(1),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenterBook extends StatelessWidget {
  final Novel novel;

  const _CenterBook({super.key, required this.novel});

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(0.06)
      ..rotateY(-0.12);
    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: kCard,
              boxShadow: [
                BoxShadow(
                  color: kInk.withOpacity(0.22),
                  blurRadius: 18,
                  offset: const Offset(6, 10),
                ),
                BoxShadow(
                  color: kInk.withOpacity(0.10),
                  blurRadius: 4,
                  offset: const Offset(1, 2),
                ),
              ],
            ),
            child: BookCover(
              url: novel.cover,
              title: novel.title,
              width: 132,
              height: 186,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 190,
            child: Text(
              novel.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: serif(size: 15, weight: FontWeight.w600, letterSpacing: 0.5),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${novel.author}${novel.statusText.isNotEmpty ? ' · ${novel.statusText}' : ''}',
            style: serif(size: 11, color: kInkFaint),
          ),
        ],
      ),
    );
  }
}

class _SpineBook extends StatelessWidget {
  final Novel novel;
  final List<Color> colors;
  final double angle;
  final int dir;
  final VoidCallback onTap;

  const _SpineBook({
    super.key,
    required this.novel,
    required this.colors,
    required this.angle,
    required this.dir,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0014)
      ..rotateY(angle)
      ..rotateZ(dir * 0.05);
    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 142,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: colors,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: kInk.withOpacity(0.18),
                    blurRadius: 10,
                    offset: const Offset(2, 6),
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Column(
                children: [
                  Container(width: 16, height: 2, color: Colors.white38),
                  const SizedBox(height: 8),
                  Expanded(
                    child: RotatedBox(
                      quarterTurns: 1,
                      child: Center(
                        child: Text(
                          novel.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: serif(
                            size: 11,
                            weight: FontWeight.w500,
                            color: Colors.white.withOpacity(0.9),
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(width: 16, height: 2, color: Colors.white38),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: 70,
              child: Text(
                novel.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: serif(size: 10.5, color: kInkSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _ArrowButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: kLine),
          color: kCard.withOpacity(0.6),
        ),
        child: Icon(icon, size: 16, color: kInkSoft),
      ),
    );
  }
}

/// 首页轮播卡片所需的简单数学工具（保留给旧版布局使用）。
double shelfAngleFor(int offset) => offset * math.pi / 10;
