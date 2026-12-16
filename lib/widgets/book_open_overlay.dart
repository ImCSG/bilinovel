import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';

/// 点开一本书时的开页动画：用书本身的封面沿书脊翻开，露出内页，
/// 动画结束后移除遮罩并进入书籍详情。
void showBookOpenOverlay(
  BuildContext context, {
  required Novel novel,
  required VoidCallback onDone,
}) {
  final overlay = Overlay.of(context, rootOverlay: true);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _BookOpenOverlay(
      novel: novel,
      onDone: () {
        entry.remove();
        onDone();
      },
    ),
  );
  overlay.insert(entry);
}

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
  static const Color _fallbackInk = Color(0xFF1D1B17);
  static const Color _fallbackInkSoft = Color(0xFF6E685D);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 640),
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
    final cover = novel.cover;
    final hasCover = cover.isNotEmpty;
    return Material(
      color: Colors.transparent,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final appear = _seg(t, 0, 0.17);
          final vanish = _seg(t, 0.86, 1, Curves.easeIn);
          final opacity = (appear * (1 - vanish)).clamp(0.0, 1.0);
          final scale = 0.88 + 0.12 * _seg(t, 0, 0.28);
          final angle =
              math.pi * 0.61 * _seg(t, 0.15, 0.83, Curves.easeInOutCubic);
          final shade = (angle / (math.pi * 0.61)).clamp(0.0, 1.0) * 0.18;
          // 翻过 90° 后看到封面的背面：固定为白色纸背，不跟随暗色主题。
          final showingBack = angle > math.pi / 2;
          return Stack(
            children: [
              // 纸色薄幕，突出中间翻开的书。
              Positioned.fill(
                child: ColoredBox(
                  color: kPaper.withOpacity(0.55 * opacity),
                ),
              ),
              Center(
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: SizedBox(
                      width: _bookWidth,
                      height: _bookHeight,
                      child: Stack(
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
                            child: showingBack
                                ? _buildBackCover()
                                : _buildCover(
                                    novel,
                                    hasCover,
                                    shade,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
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
      child: Column(
        children: [
          Expanded(
            child: Image.network(
              novel.cover,
              headers: BilinovelApi.imageHeaders,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => _buildCoverFallback(novel),
              loadingBuilder: (context, child, event) =>
                  event == null ? child : _buildCoverFallback(novel),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        novel.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: serif(
                          size: 12.5,
                          weight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        novel.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: serif(size: 9.5, color: kInkSoft),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '01',
                  style: mono(size: 7.5, color: kInkFaint, letterSpacing: 0.8),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCover(Novel novel, bool hasCover, double shade) {
    return Container(
      width: _bookWidth,
      height: _bookHeight,
      decoration: BoxDecoration(
        color: const Color(0xFFF2F0E9),
        border: Border.all(color: kInk.withOpacity(0.62), width: 0.8),
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(2),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCover)
            Image.network(
              novel.cover,
              headers: BilinovelApi.imageHeaders,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => _buildCoverFallback(novel),
              loadingBuilder: (context, child, event) =>
                  event == null ? child : _buildCoverFallback(novel),
            )
          else
            _buildCoverFallback(novel),
          // 书脊侧的轻微内阴影，让封面有装订厚度。
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Colors.black.withOpacity(0.28),
                    Colors.black.withOpacity(0.0),
                  ],
                ),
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

  /// 封面翻开后的白色背面：镜像回正，书脊侧有极淡的折痕阴影。
  Widget _buildBackCover() {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.rotationY(math.pi),
      child: Container(
        width: _bookWidth,
        height: _bookHeight,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFF1D1B17).withOpacity(0.35), width: 0.8),
          borderRadius: const BorderRadius.horizontal(
            left: Radius.circular(2),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Colors.black.withOpacity(0.10),
                Colors.black.withOpacity(0.0),
              ],
              stops: const [0.0, 0.10],
            ),
          ),
        ),
      ),
    );
  }

  /// 封面加载中或失败时的纸色占位：保持极简排版，不露出空白。
  Widget _buildCoverFallback(Novel novel) {
    return Container(
      color: const Color(0xFFF2F0E9),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'NO.${novel.id.toString().padLeft(3, '0')}',
            style: mono(size: 7.5, color: _fallbackInkSoft, letterSpacing: 1),
          ),
          const SizedBox(height: 10),
          Text(
            novel.title,
            maxLines: 3,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: serif(
              size: 15,
              weight: FontWeight.w600,
              height: 1.3,
              letterSpacing: 0.5,
              color: _fallbackInk,
            ),
          ),
          const SizedBox(height: 6),
          Container(width: 24, height: 0.7, color: _fallbackInkSoft.withOpacity(0.45)),
          const SizedBox(height: 6),
          Text(
            novel.author,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: serif(size: 9.5, color: _fallbackInkSoft),
          ),
        ],
      ),
    );
  }
}
