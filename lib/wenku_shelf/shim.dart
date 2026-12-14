import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';

/// 自包含的 Wenku8 书架兼容层：只提供 archive_wave.dart 需要的少量符号，
/// 视觉/字体尽量沿用 bilinovel 的纸面主题（theme.dart）。

/// 书架轮播使用的小说视图模型（由 Novel 转换而来）。
class ShelfBook {
  final int id;
  final String title;
  final String author;
  final String? coverUrl;
  final String summary;
  final List<String> tags;
  final bool isComplete;

  const ShelfBook({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.summary,
    required this.tags,
    required this.isComplete,
  });

  factory ShelfBook.fromNovel(Novel novel) {
    final cover = novel.cover.trim();
    return ShelfBook(
      id: novel.id,
      title: novel.title,
      author: novel.author,
      coverUrl: cover.isEmpty ? null : cover,
      summary: novel.intro.trim(),
      tags: novel.tags,
      isComplete: novel.finished,
    );
  }
}

/// 基础文本组件（兼容参考项目 AppText 的常用参数）。
class AppText extends StatelessWidget {
  const AppText(
    this.data, {
    super.key,
    this.style,
    this.textAlign,
    this.textDirection,
    this.softWrap,
    this.overflow,
    this.textScaler,
    this.maxLines,
    this.semanticsLabel,
  });

  final String data;
  final TextStyle? style;
  final TextAlign? textAlign;
  final TextDirection? textDirection;
  final bool? softWrap;
  final TextOverflow? overflow;
  final TextScaler? textScaler;
  final int? maxLines;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Text(
      data,
      style: style,
      textAlign: textAlign,
      textDirection: textDirection,
      softWrap: softWrap,
      overflow: overflow,
      textScaler: textScaler,
      maxLines: maxLines,
      semanticsLabel: semanticsLabel,
    );
  }
}

/// 矢量图标在参考项目里做了形变，这里退化为标准 Icon，保持布局与语义一致。
class ArchiveIcon extends StatelessWidget {
  const ArchiveIcon(
    this.icon, {
    super.key,
    this.size,
    this.color,
    this.semanticLabel,
  });

  final IconData icon;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return Icon(
      icon,
      size: size ?? theme.size ?? 24,
      color: color ?? theme.color,
      semanticLabel: semanticLabel,
    );
  }
}

enum HapticCue {
  selection,
  shelfStep,
  detent,
  pageTurn,
  action,
  longPress,
  boundary,
  success,
  warning,
  error,
}

/// 触感反馈：沿用系统预设，节流避免快速翻页时连续震动。
abstract final class AppHaptics {
  static Duration? _last;

  static void play(BuildContext context, HapticCue? cue) {
    if (cue == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (_last != null && now - _last!.inMilliseconds < 65) return;
    _last = Duration(milliseconds: now);
    try {
      switch (cue) {
        case HapticCue.shelfStep:
        case HapticCue.detent:
        case HapticCue.selection:
        case HapticCue.action:
          HapticFeedback.selectionClick();
          break;
        case HapticCue.longPress:
        case HapticCue.success:
        case HapticCue.warning:
        case HapticCue.error:
          HapticFeedback.mediumImpact();
          break;
        case HapticCue.boundary:
        case HapticCue.pageTurn:
          HapticFeedback.lightImpact();
          break;
      }
    } catch (_) {
      // 触感是可选反馈，失败不影响动作。
    }
  }
}

abstract final class NovelMotion {
  static const contact = Duration(milliseconds: 120);
  static const enter = Duration(milliseconds: 420);
  static const exit = Duration(milliseconds: 320);
  static const coverFlight = Duration(milliseconds: 1000);
  static const coverReturn = Duration(milliseconds: 840);
  static const reveal = enter;
  static const ease = Curves.easeOutCubic;
  static const retract = Curves.easeInCubic;
  static const settle = Cubic(.2, 1.08, .34, 1);
}

/// 参考项目的档案设计 Token。
abstract final class ArchiveDesign {
  static const background = Color(0xFFF4F3EF);
  static const surface = Color(0xFFFDFCFA);
  static const milk = Color(0xFFFEFDF8);
  static const darkBackground = Color(0xFF191919);
  static const darkSurface = Color(0xFF242424);
  static const darkRaised = Color(0xFF2D2D2D);
  static const darkRaisedHigh = Color(0xFF3A3A3A);
  static const darkOutline = Color(0xFF3C3C3C);
  static const darkInk = Color(0xFFF2F2F2);
  static const darkMuted = Color(0xFFB7B7B7);
  static const darkMilk = Color(0xFFF6F6F6);
  static const panelRadius = 4.0;
  static const coverRadius = 3.0;

  static TextStyle codeStyle(BuildContext context, {Color? color}) => TextStyle(
        fontFamily: 'monospace',
        fontSize: 9,
        height: 1.35,
        letterSpacing: 1.05,
        fontWeight: FontWeight.w500,
        color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
      );

  static String fileCode(int id) => 'WK-${id.toString().padLeft(5, '0')}';
}

class ArchiveCode extends StatelessWidget {
  const ArchiveCode(this.text, {super.key, this.inverse = false, this.color});
  final String text;
  final bool inverse;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = ExcludeSemantics(
      child: AppText(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: ArchiveDesign.codeStyle(
          context,
          color: color ?? (inverse ? scheme.surface : null),
        ),
      ),
    );
    if (!inverse) return label;
    return ColoredBox(
      color: scheme.onSurface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: label,
      ),
    );
  }
}

class ArchiveIconButton extends StatelessWidget {
  const ArchiveIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.iconSize,
    this.visualDensity,
    this.haptic = HapticCue.action,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double? iconSize;
  final VisualDensity? visualDensity;
  final HapticCue? haptic;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: icon,
      iconSize: iconSize,
      visualDensity: visualDensity,
      tooltip: tooltip,
      onPressed: onPressed == null
          ? null
          : () {
              AppHaptics.play(context, haptic);
              onPressed!();
            },
    );
  }
}

/// 轻量版性能偏好：bilinovel 固定使用完整 3D 书架。
@immutable
class PerformancePreferences {
  const PerformancePreferences();
  bool get glass => true;
  bool get blur => true;
  bool get edgeBlur => true;
  bool get motion => true;
  bool get animatedIcons => true;
  bool get shelf3d => true;
}

class PerformanceScope extends InheritedWidget {
  const PerformanceScope({
    super.key,
    this.preferences = const PerformancePreferences(),
    required super.child,
  });
  final PerformancePreferences preferences;

  static PerformancePreferences of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PerformanceScope>()
          ?.preferences ??
      const PerformancePreferences();

  static bool reduceMotionOf(BuildContext context) =>
      MediaQuery.of(context).disableAnimations;

  @override
  bool updateShouldNotify(PerformanceScope oldWidget) => false;
}

/// 参考项目在窗口尺寸变化时用它搬移元素，这里保持透明包装。
class LibraryReflowPart extends StatelessWidget {
  const LibraryReflowPart({
    super.key,
    this.id,
    this.relocate = true,
    this.order = 0,
    required this.child,
  });
  final Object? id;
  final bool relocate;
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

class CoverHeroTag {
  const CoverHeroTag(this.source, this.bookId);
  final Object source;
  final int bookId;

  @override
  bool operator ==(Object other) =>
      other is CoverHeroTag &&
      identical(source, other.source) &&
      bookId == other.bookId;

  @override
  int get hashCode => Object.hash(identityHashCode(source), bookId);
}

class _ArchiveIconContact extends InheritedWidget {
  const _ArchiveIconContact({
    required this.pressed,
    this.activation = 0,
    required super.child,
  });
  final bool pressed;
  final int activation;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_ArchiveIconContact>()
          ?.pressed ??
      false;

  @override
  bool updateShouldNotify(_ArchiveIconContact oldWidget) =>
      pressed != oldWidget.pressed || activation != oldWidget.activation;
}

/// 参考项目 ContentPanel 的轻量实现：纸面材质 + 按压微缩放。
class ContentPanel extends StatefulWidget {
  const ContentPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = ArchiveDesign.panelRadius,
    this.backgroundColor,
    this.onTap,
    this.haptic = HapticCue.action,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final HapticCue? haptic;

  @override
  State<ContentPanel> createState() => _ContentPanelState();
}

class _ContentPanelState extends State<ContentPanel> {
  bool _pressed = false;
  int _activation = 0;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return AnimatedScale(
      scale: _pressed && !reduce ? .985 : 1,
      duration: reduce
          ? Duration.zero
          : _pressed
              ? NovelMotion.contact
              : NovelMotion.enter,
      curve: NovelMotion.settle,
      child: Material(
        color: widget.backgroundColor ?? Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(widget.radius),
          side: BorderSide(color: Theme.of(context).dividerColor, width: .7),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          enableFeedback: false,
          onTap: widget.onTap == null
              ? null
              : () {
                  AppHaptics.play(context, widget.haptic);
                  setState(() => _activation++);
                  widget.onTap!();
                },
          onHighlightChanged: widget.onTap == null
              ? null
              : (pressed) => setState(() => _pressed = pressed),
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          child: _ArchiveIconContact(
            pressed: _pressed,
            activation: _activation,
            child: Padding(padding: widget.padding, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class JellyTapSurface extends StatefulWidget {
  const JellyTapSurface({
    super.key,
    this.tapKey,
    required this.child,
    required this.onTap,
    this.haptic = HapticCue.action,
  });
  final Widget child;
  final Key? tapKey;
  final VoidCallback? onTap;
  final HapticCue? haptic;

  @override
  State<JellyTapSurface> createState() => _JellyTapSurfaceState();
}

class _JellyTapSurfaceState extends State<JellyTapSurface> {
  bool _pressed = false;
  bool _cancelledPress = false;
  int _activation = 0;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return AnimatedScale(
      scale: _pressed && !reduce ? .985 : 1,
      duration: reduce || _cancelledPress
          ? Duration.zero
          : _pressed
              ? NovelMotion.contact
              : NovelMotion.enter,
      curve: NovelMotion.settle,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: widget.tapKey,
          enableFeedback: false,
          splashFactory: NoSplash.splashFactory,
          highlightColor: Colors.transparent,
          onTapCancel: widget.onTap == null
              ? null
              : () => setState(() => _cancelledPress = true),
          onHighlightChanged: widget.onTap == null
              ? null
              : (pressed) => setState(() {
                    _pressed = pressed;
                    if (pressed) _cancelledPress = false;
                  }),
          onTap: widget.onTap == null
              ? null
              : () {
                  AppHaptics.play(context, widget.haptic);
                  setState(() => _activation++);
                  widget.onTap!();
                },
          child: _ArchiveIconContact(
            pressed: _pressed,
            activation: _activation,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

enum SkeletonLayout { actions, cover, button }

/// 静态骨架占位，无 shimmer / 循环动画。
class LoadingSkeleton extends StatelessWidget {
  const LoadingSkeleton({
    super.key,
    required this.layout,
    this.topInset = 0,
    this.label = '正在加载',
  });
  final SkeletonLayout layout;
  final double topInset;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      label: label,
      liveRegion: true,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: ClipRect(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _ShimSkeletonPainter(
                  layout: layout,
                  top: topInset,
                  color: ink.withOpacity(.06),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShimSkeletonPainter extends CustomPainter {
  const _ShimSkeletonPainter({
    required this.layout,
    required this.top,
    required this.color,
  });
  final SkeletonLayout layout;
  final double top;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    void block(double x, double y, double w, double h) {
      if (w <= 0 || h <= 0) return;
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(2)),
        fill,
      );
    }

    switch (layout) {
      case SkeletonLayout.cover:
        block(10, top + 10, size.width - 20, size.height - 20);
        break;
      case SkeletonLayout.button:
        block(0, size.height * .35, size.width * .6, size.height * .3);
        break;
      case SkeletonLayout.actions:
        block(0, top + 10, size.width * .72, 16);
        block(0, top + 34, size.width * .46, 12);
        break;
    }
  }

  @override
  bool shouldRepaint(_ShimSkeletonPainter oldDelegate) =>
      oldDelegate.layout != layout ||
      oldDelegate.top != top ||
      oldDelegate.color != color;
}

/// 参考项目的 LoadingHandoff 轻量版：骨架与新内容交叉淡入。
class LoadingHandoff extends StatelessWidget {
  const LoadingHandoff({
    super.key,
    required this.animation,
    required this.placeholder,
    required this.child,
    this.start = 0,
    this.end = 1,
    this.crossfade = false,
  });
  final Animation<double> animation;
  final Widget placeholder;
  final Widget child;
  final double start;
  final double end;
  final bool crossfade;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final opacity = animation.drive(
      CurveTween(
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      ),
    );
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = opacity.value;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            if (t < 1)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: crossfade ? 1 - t : 1,
                      child: RepaintBoundary(child: placeholder),
                    ),
                  ),
                ),
              ),
            Opacity(opacity: crossfade ? t : 1, child: child),
          ],
        );
      },
    );
  }
}

/// 参考项目里支持 Hero 飞行的封面；bilinovel 没有封面飞行，这里保留
/// 网络图加载（带图床 UA）、骨架占位、失败回退，尺寸/圆角与原版一致。
class NovelCover extends StatelessWidget {
  const NovelCover(
    this.novel, {
    super.key,
    this.width = 120,
    this.height = 164,
    this.heroTag,
    this.fadeIn = false,
  });
  final ShelfBook novel;
  final double width;
  final double height;
  final Object? heroTag;
  final bool fadeIn;

  @override
  Widget build(BuildContext context) {
    final url = novel.coverUrl;
    Widget fallback() => Container(
          width: width,
          height: height,
          color: kPaperDeep,
          alignment: Alignment.center,
          padding: EdgeInsets.all(width * .12),
          child: Text(
            novel.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: serif(
              size: width * .16,
              weight: FontWeight.w600,
              color: kInkSoft,
              height: 1.25,
            ),
          ),
        );
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: const LoadingSkeleton(
        layout: SkeletonLayout.cover,
        label: '正在载入封面',
      ),
    );
    Widget face;
    if (url == null) {
      face = fallback();
    } else {
      face = Image.network(
        url,
        key: ValueKey(('book-cover', novel.id, url)),
        width: width,
        height: height,
        fit: BoxFit.cover,
        headers: BilinovelApi.imageHeaders,
        gaplessPlayback: true,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return SizedBox(width: width, height: height, child: placeholder);
        },
        errorBuilder: (context, error, stack) => fallback(),
      );
    }
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: kPaperDeep,
        borderRadius: BorderRadius.circular(ArchiveDesign.coverRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: face,
    );
  }
}
