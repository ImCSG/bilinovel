import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models.dart';
import '../theme.dart';

/// 发现页顶部的“正对书脊”书架：一本本书竖立在细线搁板上，横向自动滚动。
/// 点击书脊先播放开页动画，再打开对应书籍详情。
class SpineShelf extends StatefulWidget {
  final List<Novel> books;
  final ValueChanged<Novel> onOpen;

  const SpineShelf({
    super.key,
    required this.books,
    required this.onOpen,
  });

  /// 书脊区域（含搁板线）的总高度。
  static const double shelfHeight = 242;
  static const double _booksHeight = 220;
  static const double _gap = 10;

  @override
  State<SpineShelf> createState() => _SpineShelfState();
}

class _SpineShelfState extends State<SpineShelf>
    with SingleTickerProviderStateMixin {
  final ScrollController _scroll = ScrollController();
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  bool _paused = false;
  bool _opening = false;
  Timer? _resumeTimer;

  /// 自动滚动速度（像素/秒）。
  static const double _speed = 18;

  double get _singleSetWidth => widget.books.fold<double>(
        0,
        (sum, novel) => sum + _spineWidth(novel) + SpineShelf._gap,
      );

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _resumeTimer?.cancel();
    _ticker.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    if (_paused || !_scroll.hasClients || widget.books.isEmpty) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final max = position.maxScrollExtent;
    final setWidth = _singleSetWidth;
    if (max <= 0 || setWidth <= 0) return;
    var next = _scroll.offset + _speed * dt.clamp(0.0, 0.05);
    if (next >= setWidth) next -= setWidth;
    if (next <= max) _scroll.jumpTo(next);
  }

  void _pauseAuto() {
    _paused = true;
    _resumeTimer?.cancel();
  }

  void _scheduleResume([Duration delay = const Duration(milliseconds: 2400)]) {
    _resumeTimer?.cancel();
    _resumeTimer = Timer(delay, () {
      if (mounted) _paused = false;
    });
  }

  void _openBook(Novel novel) {
    if (_opening) return;
    _opening = true;
    _pauseAuto();
    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _BookOpenOverlay(
        novel: novel,
        onDone: () {
          entry.remove();
          _opening = false;
          if (mounted) {
            _scheduleResume(const Duration(milliseconds: 1600));
            widget.onOpen(novel);
          }
        },
      ),
    );
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 560),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 12),
            child: child,
          ),
        );
      },
      child: SizedBox(
        height: SpineShelf.shelfHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final setWidth = _singleSetWidth;
            final viewport = constraints.maxWidth;
            final reps = setWidth <= 0
                ? 1
                : math.max(2, (viewport / setWidth).ceil() + 1);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // 书本：横向滚动，每一本竖直站在搁板线上。
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: SpineShelf._booksHeight,
                  child: Listener(
                    onPointerDown: (_) => _pauseAuto(),
                    onPointerUp: (_) => _scheduleResume(),
                    onPointerCancel: (_) => _scheduleResume(),
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n is ScrollStartNotification &&
                            n.dragDetails != null) {
                          _pauseAuto();
                        } else if (n is ScrollEndNotification) {
                          _scheduleResume();
                        }
                        return false;
                      },
                      child: ListView.builder(
                        controller: _scroll,
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: widget.books.length * reps,
                        itemBuilder: (context, index) {
                          final novel =
                              widget.books[index % widget.books.length];
                          return SizedBox(
                            width: _spineWidth(novel) + SpineShelf._gap,
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: _BookSpine(
                                novel: novel,
                                onTap: () => _openBook(novel),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
                // 简约搁板：两条墨色细线，不用木纹和投影。
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 17,
                  height: 1,
                  child: ColoredBox(color: kInk.withOpacity(0.78)),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 14,
                  height: 0.7,
                  child: ColoredBox(color: kInk.withOpacity(0.24)),
                ),
                Positioned(
                  left: 20,
                  right: 20,
                  bottom: 9,
                  height: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          kInk.withOpacity(0.06),
                          kInk.withOpacity(0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

const List<Color> _spinePalette = [
  Color(0xFF3E4A5F), // 灰蓝
  Color(0xFF8A4B3C), // 砖红
  Color(0xFF4C6152), // 墨绿
  Color(0xFF9A7A45), // 赭黄
  Color(0xFF5C4C6B), // 紫檀
  Color(0xFF3F6265), // 黛青
  Color(0xFF6B5442), // 胡桃
  Color(0xFF4A4A48), // 墨黑
];

const Color _spineCream = Color(0xFFF7F1E6);

Color _spineColor(Novel novel) {
  final seed = novel.id.abs();
  return _spinePalette[(seed * 7 + novel.title.length) % _spinePalette.length];
}

double _spineWidth(Novel novel) {
  final seed = novel.id.abs();
  return 54.0 + ((seed * 7) % 5);
}

double _spineHeight(Novel novel) {
  final seed = novel.id.abs();
  return 178.0 + ((seed * 13) % 29);
}

List<int> _verticalChars(String text, int max) {
  final runes = text.replaceAll(RegExp(r'\s+'), '').runes.toList();
  if (runes.length <= max) return runes;
  return [...runes.take(max - 1), '…'.runes.first];
}

class _BookSpine extends StatefulWidget {
  final Novel novel;
  final VoidCallback onTap;

  const _BookSpine({
    required this.novel,
    required this.onTap,
  });

  @override
  State<_BookSpine> createState() => _BookSpineState();
}

class _BookSpineState extends State<_BookSpine> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final novel = widget.novel;
    final base = _spineColor(novel);
    final width = _spineWidth(novel);
    final height = _spineHeight(novel);
    final titleChars = _verticalChars(novel.title, 11);
    final authorChars = _verticalChars(novel.author, 5);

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
              color: base,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(2),
                bottom: Radius.circular(1),
              ),
              border: Border.all(
                color: kInk.withOpacity(0.55),
                width: 0.8,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  _hairline(),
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
                                  size: 15,
                                  weight: FontWeight.w600,
                                  color: _spineCream,
                                  height: 1.18,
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
                                  color: _spineCream.withOpacity(0.78),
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
                  _hairline(),
                  const SizedBox(height: 9),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _hairline() {
    return Container(
      height: 0.7,
      width: 20,
      color: _spineCream.withOpacity(0.42),
    );
  }
}

/// 点开一本书时的开页动画：封面沿书脊翻开，露出内页，然后进入详情页。
class _BookOpenOverlay extends StatefulWidget {
  final Novel novel;
  final VoidCallback onDone;

  const _BookOpenOverlay({
    required this.novel,
    required this.onDone,
  });

  @override
  State<_BookOpenOverlay> createState() => _BookOpenOverlayState();
}

class _BookOpenOverlayState extends State<_BookOpenOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const double _bookWidth = 132;
  static const double _bookHeight = 188;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          widget.onDone();
        });
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _seg(double t, double a, double b,
      [Curve curve = Curves.easeOutCubic]) {
    if (t <= a) return 0;
    if (t >= b) return 1;
    return curve.transform((t - a) / (b - a));
  }

  @override
  Widget build(BuildContext context) {
    final novel = widget.novel;
    final coverColor = _spineColor(novel);
    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final appear = _seg(t, 0, 0.18);
            final vanish = _seg(t, 0.86, 1, Curves.easeIn);
            final opacity = appear * (1 - vanish);
            final scale = 0.88 + 0.12 * _seg(t, 0, 0.3);
            final angle =
                math.pi * 0.62 * _seg(t, 0.14, 0.86, Curves.easeInOutCubic);
            final shade = (angle / (math.pi * 0.62)).clamp(0.0, 1.0) * 0.16;
            return Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: scale,
                child: Center(
                  child: Container(
                    width: _bookWidth + 28,
                    height: _bookHeight + 28,
                    color: Colors.transparent,
                    child: Stack(
                      alignment: Alignment.center,
                      clipBehavior: Clip.none,
                      children: [
                        // 内页
                        _buildPage(novel),
                        // 封面：沿左侧书脊翻开
                        Transform(
                          alignment: Alignment.centerLeft,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.0014)
                            ..rotateY(-angle),
                          child: _buildCover(novel, coverColor, shade),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildPage(Novel novel) {
    return Container(
      width: _bookWidth,
      height: _bookHeight,
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kInk.withOpacity(0.62), width: 0.8),
        borderRadius: const BorderRadius.horizontal(
          right: Radius.circular(2),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(13, 14, 13, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'BILINOVEL',
            style: mono(size: 7.5, color: kInkFaint, letterSpacing: 1.6),
          ),
          const SizedBox(height: 10),
          Text(
            novel.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: serif(
              size: 14,
              weight: FontWeight.w600,
              height: 1.3,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            novel.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: serif(size: 10, color: kInkSoft),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _textLine(1.0),
                _textLine(0.82),
                _textLine(0.92),
                _textLine(0.7),
                _textLine(0.88),
                _textLine(0.55),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '01',
              style: mono(size: 7.5, color: kInkFaint, letterSpacing: 1),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textLine(double factor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: FractionallySizedBox(
        widthFactor: factor,
        child: Container(height: 1, color: kLine),
      ),
    );
  }

  Widget _buildCover(Novel novel, Color coverColor, double shade) {
    return Container(
      width: _bookWidth,
      height: _bookHeight,
      decoration: BoxDecoration(
        color: coverColor,
        border: Border.all(color: kInk.withOpacity(0.62), width: 0.8),
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(2),
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 3,
            child: ColoredBox(color: Colors.black.withOpacity(0.16)),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 26,
                    height: 0.8,
                    color: _spineCream.withOpacity(0.6),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    novel.title,
                    maxLines: 3,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: serif(
                      size: 16,
                      weight: FontWeight.w600,
                      color: _spineCream,
                      height: 1.35,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    novel.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serif(
                      size: 10,
                      color: _spineCream.withOpacity(0.78),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: 26,
                    height: 0.8,
                    color: _spineCream.withOpacity(0.6),
                  ),
                ],
              ),
            ),
          ),
          if (shade > 0)
            Positioned.fill(
              child: ColoredBox(color: Colors.black.withOpacity(shade)),
            ),
        ],
      ),
    );
  }
}
