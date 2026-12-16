import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../api.dart';
import 'archive_scroll_simulation.dart';
import 'archive_shelf_geometry.dart';
import 'archive_shelf_loading.dart';
import 'archive_spine_title.dart';
import 'shim.dart';

/// 移植自 Wenku8_Flutter 的地理书架轮播（ArchiveFileCarousel）。
///
/// Scroll position is the single clock for the continuous extraction wave.
class ArchiveFileCarousel extends StatefulWidget {
  const ArchiveFileCarousel({
    super.key,
    required this.books,
    required this.onOpen,
    this.reduceMotion = false,
    this.animateEntrance = false,
    this.repeatFill = true,
    this.showChrome = true,
    this.initialIndex = 0,
  });
  final List<ShelfBook> books;
  final void Function(ShelfBook book, Object heroTag) onOpen;
  final bool reduceMotion;
  final bool animateEntrance;
  final bool repeatFill;

  /// Keeps the physical bank while omitting its browsing labels and actions.
  final bool showChrome;

  /// Applied only when this carousel is first mounted, within the book range.
  final int initialIndex;

  @override
  State<ArchiveFileCarousel> createState() => _ArchiveFileCarouselState();
}

class _ArchiveFileCarouselState extends State<ArchiveFileCarousel>
    with SingleTickerProviderStateMixin {
  ScrollController? _scroll;
  late final _WavePose _pose;
  late final ValueNotifier<int> _active;
  int? _targetIndex;
  int _command = 0;
  bool _reduced = false;
  bool _hapticGesture = false;
  int? _lastDetent;
  Timer? _autoTimer;
  DateTime? _lastInteraction;
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: widget.animateEntrance ? 0 : 1,
  );

  void _finishEntrance() {
    if (!_entrance.isCompleted) _entrance.value = 1;
  }

  @override
  void initState() {
    super.initState();
    final initialIndex = widget.books.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.books.length - 1).toInt();
    _pose = _WavePose(
      widget.books.length,
      initialIndex.toDouble(),
      _entrance,
      repeatFill: widget.repeatFill,
    );
    _entrance.addListener(_pose.inkChanged);
    _active = ValueNotifier(initialIndex);
    _startAutoAdvance();
  }

  /// 自动横向滚动：间隔几秒把书架缓缓推到下一本；用户操作后暂停一会儿。
  void _startAutoAdvance() {
    _autoTimer?.cancel();
    _autoTimer = Timer.periodic(const Duration(milliseconds: 4200), (_) {
      if (!mounted || widget.books.length < 2) return;
      if (!TickerMode.of(context)) return;
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      final last = _lastInteraction;
      if (last != null &&
          DateTime.now().difference(last) < const Duration(seconds: 6)) {
        return;
      }
      if (_scroll?.position.isScrollingNotifier.value == true) return;
      unawaited(_centre((_targetIndex ?? _active.value) + 1));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.reduceMotion ||
        !PerformanceScope.of(context).shelf3d ||
        MediaQuery.of(context).disableAnimations ||
        !TickerMode.of(context)) {
      _finishEntrance();
    } else if (!_entrance.isAnimating && !_entrance.isCompleted) {
      _entrance.forward();
    }
  }

  @override
  void didUpdateWidget(ArchiveFileCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.books.isEmpty) {
      _pose.count = 0;
      _pose.move(0);
      _active.value = 0;
      return;
    }
    final repeatChanged = oldWidget.repeatFill != widget.repeatFill;
    final oldIndex = oldWidget.books.isEmpty
        ? 0
        : _pose.logicalFocus.round() % oldWidget.books.length;
    final oldBook = oldWidget.books.isEmpty ? null : oldWidget.books[oldIndex].id;
    if (widget.books.isEmpty) {
      _pose.move(0);
    } else {
      _pose.repeatFill = widget.repeatFill;
      _pose.count = widget.books.length;
      if (repeatChanged) {
        final nextIndex = widget.books.indexWhere((book) => book.id == oldBook);
        _pose.move(nextIndex < 0 ? 0 : nextIndex.toDouble());
        _command++;
        _targetIndex = null;
        _hapticGesture = false;
        if (_scroll?.hasClients == true) {
          _scroll!.jumpTo(_pose.logicalFocus * _pose.pitch);
        }
      } else {
        _pose.move(_pose.logicalFocus);
      }
    }
    _active.value = _pose.logicalFocus.round();
    if (widget.reduceMotion) _finishEntrance();
  }

  void _scrolled() {
    if (_scroll?.hasClients != true) return;
    _pose.move(_scroll!.offset / _pose.pitch);
    final lane = _pose.logicalFocus.round();
    if (_active.value != lane) {
      _active.value = lane;
    }
    if (!_hapticGesture || widget.books.length < 2) return;
    // 0.4.6's click belonged to the approaching book centre, not to the
    // halfway selection boundary. Detect the crossed centre interval too, so
    // a fast frame cannot skip it. The last centre prevents reversal chatter.
    final previous = _lastDetent ?? lane;
    final focus = _pose.logicalFocus;
    final crossed = focus > previous
        ? (focus + .12).floor()
        : focus < previous
            ? (focus - .12).ceil()
            : previous;
    if (crossed == previous) return;
    // Always consume crossings, even when frequency gating drops a fast tick.
    // Never replay skipped books on release, snapping, or a later idle frame.
    _lastDetent = crossed;
    AppHaptics.play(context, HapticCue.shelfStep);
  }

  void _tap(int index) {
    if ((_pose.focus - index).abs() < .03 &&
        _scroll?.position.isScrollingNotifier.value == false) {
      _open(index);
    } else {
      unawaited(_centre(_pose.logicalLane(index)));
    }
  }

  Future<void> _centre(int index) async {
    if (widget.books.length < 2 || _scroll?.hasClients != true) {
      return;
    }
    if (!widget.repeatFill) {
      index = index.clamp(0, widget.books.length - 1).toInt();
    }
    if ((_scroll!.offset - index * _pose.pitch).abs() < .01) return;
    _finishEntrance();
    final command = ++_command;
    _targetIndex = index;
    if (!_hapticGesture) _lastDetent = _pose.logicalFocus.round();
    _hapticGesture = true;
    final target = index * _pose.pitch;
    if (_reduced) {
      _scroll!.jumpTo(target);
    } else {
      await _scroll!.animateTo(
        target,
        duration: NovelMotion.enter,
        curve: const Cubic(.2, 1.06, .35, 1),
      );
    }
    if (mounted && command == _command) {
      _targetIndex = null;
      _hapticGesture = false;
    }
  }

  void _step(int delta) =>
      unawaited(_centre((_targetIndex ?? _active.value) + delta));

  void _open(int index) {
    if (widget.books.isEmpty) return;
    _lastInteraction = DateTime.now();
    AppHaptics.play(context, HapticCue.action);
    _finishEntrance();
    _command++;
    _targetIndex = null;
    _hapticGesture = false;
    if (_scroll?.hasClients == true) {
      (_scroll!.position as ScrollPositionWithSingleContext).goIdle();
    }
    final book = widget.books[_pose.bookIndex(index)];
    widget.onOpen(book, CoverHeroTag(this, book.id));
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _scroll?.removeListener(_scrolled);
    _scroll?.dispose();
    _entrance.removeListener(_pose.inkChanged);
    _entrance.dispose();
    _pose.dispose();
    _active.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.books.isEmpty) return const SizedBox.shrink();
    _reduced = widget.reduceMotion || MediaQuery.of(context).disableAnimations;
    return LibraryReflowPart(
      id: this,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = math.min(
            constraints.maxWidth,
            ArchiveShelfGeometry.maxViewportWidth,
          );
          final spine = _WavePose.spineFor(width);
          final pitch = _WavePose.pitchFor(width);
          final cover = _WavePose.coverFor(width);
          final height = ArchiveShelfGeometry.bodyHeight(cover);
          _pose.configure(width, pitch);
          _scroll ??= ScrollController(
            initialScrollOffset: _pose.logicalFocus * pitch,
            // This state owns the unbounded lane. Nested discovery PageStorage
            // must not restore vertical feed pixels into the horizontal bank.
            keepScrollOffset: false,
          )..addListener(_scrolled);
          final rowHeight = ArchiveShelfGeometry.rowHeight(cover, height);
          final dark = Theme.of(context).brightness == Brightness.dark;
          final shelf = SizedBox(
            width: width,
            child: Column(
              key: const ValueKey('archive-shelf-arrival'),
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: rowHeight,
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification is ScrollStartNotification &&
                          notification.dragDetails != null) {
                        _lastInteraction = DateTime.now();
                        _finishEntrance();
                        _targetIndex = null;
                        _command++;
                        _hapticGesture = true;
                        _lastDetent = _pose.logicalFocus.round();
                      } else if (notification is ScrollStartNotification &&
                          _targetIndex != null) {
                        _hapticGesture = true;
                      } else if (notification is ScrollEndNotification) {
                        _hapticGesture = false;
                      }
                      return false;
                    },
                    child: Scrollable(
                      key: const ValueKey('archive-file-carousel'),
                      controller: _scroll,
                      axisDirection: AxisDirection.right,
                      physics: widget.books.length == 1
                          ? const NeverScrollableScrollPhysics()
                          : _ArchiveSnapPhysics(pose: _pose),
                      viewportBuilder: (context, offset) => _ShelfRow(
                        offset: offset,
                        pose: _pose,
                        spine: spine,
                        cover: cover,
                        height: height,
                        dark: dark,
                        children: [
                          for (var i = 0; i < _pose.poolCount; i++)
                            _volume(
                              context,
                              widget.books[_pose.bookIndex(i)],
                              i,
                              spine,
                              cover,
                              height,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                // Only labels change at index crossings. Never rebuild the bank for
                // each scroll pixel, and never restart a separate extraction timer.
                if (widget.showChrome)
                  ValueListenableBuilder<int>(
                    valueListenable: _active,
                    builder: (context, index, _) {
                      final book = widget.books[index % widget.books.length];
                      final scale =
                          MediaQuery.textScalerOf(context).scale(17) / 17;
                      return SizedBox(
                        height: 16 + 17 * 1.35 * 2 * scale + 12 * 1.4 * scale,
                        child: LoadingHandoff(
                          animation: _entrance,
                          crossfade: true,
                          start: .2,
                          end: .75,
                          placeholder: const LoadingSkeleton(
                            layout: SkeletonLayout.actions,
                          ),
                          child: JellyTapSurface(
                            key: const ValueKey('archive-shelf-open'),
                            // Opening from the cover, caption, or semantics
                            // uses the same committed-action feedback in _open.
                            haptic: null,
                            onTap: () => _open(_pose.focus.round()),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        AppText(
                                          book.title,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 17,
                                            height: 1.35,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        AppText(
                                          '${book.author} · ${book.isComplete ? '已完结' : '连载中'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            height: 1.4,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const ArchiveIcon(
                                    CupertinoIcons.arrow_up_right,
                                    size: 20,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                if (widget.showChrome)
                  ValueListenableBuilder<int>(
                    valueListenable: _active,
                    builder: (context, index, _) => Row(
                      children: [
                        const Spacer(),
                        if (widget.books.length > 1) ...[
                          ArchiveIconButton(
                            tooltip: '上一份档案',
                            haptic: null,
                            onPressed: widget.repeatFill || index > 0
                                ? () => _step(-1)
                                : null,
                            icon: const ArchiveIcon(
                              CupertinoIcons.chevron_left,
                              size: 13,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          Semantics(
                            label:
                                '第 ${index % widget.books.length + 1} 本，共 ${widget.books.length} 本${widget.repeatFill ? '，循环浏览' : ''}',
                            child: ArchiveCode(
                              '${(index % widget.books.length + 1).toString().padLeft(2, '0')} / ${widget.books.length.toString().padLeft(2, '0')}',
                            ),
                          ),
                          ArchiveIconButton(
                            tooltip: '下一份档案',
                            haptic: null,
                            onPressed:
                                widget.repeatFill || index < widget.books.length - 1
                                    ? () => _step(1)
                                    : null,
                            icon: const ArchiveIcon(
                              CupertinoIcons.chevron_right,
                              size: 13,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: shelf,
            ),
          );
        },
      ),
    );
  }

  Widget _volume(
    BuildContext context,
    ShelfBook book,
    int index,
    double spine,
    double cover,
    double height,
  ) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final number = _pose.bookIndex(index) + 1;
    void tap() => _tap(index);
    Widget ink(Widget child, {bool spine = false}) => ArchiveShelfInk(
          animation: _entrance,
          start: _pose.inkStart(index),
          end: _pose.inkStart(index) + .35,
          base: spine
              ? (dark ? ArchiveDesign.darkRaised : const Color(0xFFF2F0E9))
              : dark
                  ? ArchiveDesign.darkSurface
                  : ArchiveDesign.milk,
          ink: Theme.of(context).colorScheme.onSurface,
          spine: spine,
          child: child,
        );
    return _BookVolume(
      key: ValueKey('archive-slot-$index'),
      pose: _pose,
      index: index,
      spine: spine,
      cover: cover,
      height: height,
      dark: dark,
      label: book.title,
      direction: Directionality.of(context),
      onTap: tap,
      children: [
        ExcludeSemantics(
          child: RepaintBoundary(
            child: ink(
              ContentPanel(
                key: ValueKey('archive-spine-$index'),
                haptic: null,
                radius: 0,
                padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 9),
                // Solid physical faces occlude other files; milk comes from shading,
                // not alpha that lets readable rear text bleed through the surface.
                backgroundColor: dark
                    ? ArchiveDesign.darkRaised
                    : const Color(0xFFF2F0E9),
                onTap: tap,
                child: MediaQuery.withNoTextScaling(
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ArchiveCode(number.toString().padLeft(2, '0')),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Center(child: ArchiveSpineTitle(book.title)),
                      ),
                      const SizedBox(height: 6),
                      ArchiveIcon(
                        CupertinoIcons.circle,
                        size: 6,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              spine: true,
            ),
          ),
        ),
        ExcludeSemantics(
          child: RepaintBoundary(
            child: ink(
              ContentPanel(
                key: ValueKey('archive-cover-$index'),
                haptic: null,
                radius: 0,
                padding: const EdgeInsets.fromLTRB(10, 9, 10, 8),
                backgroundColor:
                    dark ? ArchiveDesign.darkSurface : ArchiveDesign.milk,
                onTap: tap,
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ArchiveCode(
                            'NO.${number.toString().padLeft(3, '0')}',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Expanded(
                      child: _LazyArchiveCover(
                        book: book,
                        pose: _pose,
                        index: index,
                        width: cover - 20,
                        height: (cover - 20) * 166 / 118,
                        // Only the focused copy participates in Hero. Its stable
                        // identity survives pool wrapping and viewport resizing.
                        heroTag: CoverHeroTag(this, book.id),
                        reduced: _reduced,
                      ),
                    ),
                    if (widget.showChrome) ...[
                      const SizedBox(height: 4),
                      ArchiveCode(ArchiveDesign.fileCode(book.id)),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Keep only the crest and its two neighbours mounted as actual image widgets.
class _LazyArchiveCover extends StatefulWidget {
  const _LazyArchiveCover({
    required this.book,
    required this.pose,
    required this.index,
    required this.width,
    required this.height,
    required this.heroTag,
    required this.reduced,
  });
  final ShelfBook book;
  final _WavePose pose;
  final int index;
  final double width, height;
  final Object heroTag;
  final bool reduced;
  @override
  State<_LazyArchiveCover> createState() => _LazyArchiveCoverState();
}

class _LazyArchiveCoverState extends State<_LazyArchiveCover> {
  bool get _near => (widget.pose.focus.round() - widget.index).abs() <= 1;
  bool get _warm => (widget.pose.focus.round() - widget.index).abs() <= 2;
  bool get _focused => widget.pose.focus.round() == widget.index;
  late bool _lastNear, _lastFocused, _lastWarm;
  Object? _warming;

  @override
  void initState() {
    super.initState();
    _lastNear = _near;
    _lastFocused = _focused;
    _lastWarm = _warm;
    widget.pose.addListener(_changed);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _prewarm();
  }

  void _prewarm() {
    final url = widget.book.coverUrl;
    if (!_warm || url == null || !TickerMode.of(context)) {
      return;
    }
    final key = (widget.book.id, url, widget.width.round());
    if (_warming == key) return;
    _warming = key;
    unawaited(() async {
      try {
        final ratio = MediaQuery.of(context).devicePixelRatio;
        final width =
            (widget.width * ratio).ceil().clamp(1, 1536).toInt();
        await precacheImage(
          ResizeImage.resizeIfNeeded(
            width,
            null,
            NetworkImage(url, headers: BilinovelApi.imageHeaders),
          ),
          context,
          onError: (error, stack) {},
        );
      } catch (_) {
        // Visible covers retain their normal error/retry path.
      }
    }());
  }

  @override
  void didUpdateWidget(_LazyArchiveCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pose != widget.pose) {
      oldWidget.pose.removeListener(_changed);
      widget.pose.addListener(_changed);
    }
    _lastNear = _near;
    _lastFocused = _focused;
    _lastWarm = _warm;
    _prewarm();
  }

  void _changed() {
    if (_warm != _lastWarm) {
      _lastWarm = _warm;
      if (_warm) {
        _prewarm();
      } else {
        _warming = null;
      }
    }
    if (_near == _lastNear && _focused == _lastFocused) return;
    setState(() {
      _lastNear = _near;
      _lastFocused = _focused;
    });
  }

  @override
  void dispose() {
    widget.pose.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !_near
      ? const SizedBox.expand()
      : Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: widget.reduced ||
                    MediaQuery.of(context).disableAnimations,
              ),
              child: TickerMode(
                enabled: _near,
                // Keep the face mounted as focus crosses a detent.
                child: NovelCover(
                  widget.book,
                  width: widget.width,
                  height: widget.height,
                  heroTag: widget.heroTag,
                  fadeIn: true,
                ),
              ),
            ),
          ),
        );
}

class _ArchiveSnapPhysics extends ScrollPhysics {
  const _ArchiveSnapPhysics({
    required this.pose,
    super.parent = const ClampingScrollPhysics(),
  });
  final _WavePose pose;
  @override
  _ArchiveSnapPhysics applyTo(ScrollPhysics? ancestor) =>
      _ArchiveSnapPhysics(pose: pose, parent: buildParent(ancestor));
  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // Preserve fractional focus during layout instead of jumping a frame later.
    if (!oldPosition.hasViewportDimension ||
        oldPosition.viewportDimension <= 0) {
      return newPosition.pixels
          .clamp(newPosition.minScrollExtent, newPosition.maxScrollExtent)
          .toDouble();
    }
    // Infinite extents keep extentBefore/After unchanged, so the framework's
    // last metrics can hold old pixels. Use live pixels with the old pitch.
    final focus =
        newPosition.pixels / _WavePose.pitchFor(oldPosition.viewportDimension);
    if (!isScrolling &&
        oldPosition.viewportDimension != newPosition.viewportDimension) {
      pose.holdLayoutFocus = true;
    }
    return (focus * _WavePose.pitchFor(newPosition.viewportDimension))
        .clamp(
          newPosition.minScrollExtent,
          newPosition.maxScrollExtent,
        )
        .toDouble();
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (pose.holdLayoutFocus && velocity == 0) {
      pose.holdLayoutFocus = false;
      return null;
    }
    pose.holdLayoutFocus = false;
    if (position.outOfRange) {
      return super.createBallisticSimulation(position, velocity);
    }
    final pitch = _WavePose.pitchFor(position.viewportDimension);
    final simulation = ArchiveScrollSimulation(
      position: position.pixels,
      velocity: velocity,
      pitch: pitch,
      minimumVelocity: minFlingVelocity,
      tolerance: toleranceFor(position),
    );
    if ((simulation.target - position.pixels).abs() < .01 && velocity == 0) {
      return null;
    }
    return simulation;
  }
}

class _WavePose extends ChangeNotifier {
  _WavePose(
    this._count,
    this.logicalFocus,
    this.entrance, {
    required bool repeatFill,
  }) : _repeatFill = repeatFill;
  final Animation<double> entrance;
  int _count;
  bool _repeatFill;
  bool get repeatFill => _repeatFill;
  set repeatFill(bool value) {
    if (_repeatFill == value) return;
    _repeatFill = value;
    revision++;
  }

  int revision = 0;
  int get count => _count;
  set count(int value) {
    if (_count == value) return;
    _count = value;
    revision++;
  }

  double logicalFocus;
  double viewport = 340, pitch = pitchFor(340);
  bool _configured = false;
  int edgeSlots = 15;
  bool holdLayoutFocus = false;
  void inkChanged() {
    revision++;
    notifyListeners();
  }

  double inkStart(int index) =>
      ((index - focus + 8) / 24).clamp(0.0, .65).toDouble();
  double inkProgress(int index) => Interval(
        inkStart(index),
        inkStart(index) + .35,
        curve: Curves.easeOutCubic,
      ).transform(entrance.value.clamp(0.0, 1.0).toDouble());
  double loadingLift(int index) => entrance.value >= 1
      ? 0
      : archiveLoadingLift(
          index - focus,
          SchedulerBinding.instance.currentSystemFrameTimeStamp,
          1 - inkProgress(index),
        );
  double get focus => count < 2
      ? 0
      : repeatFill
          ? edgeSlots + logicalFocus % count
          : logicalFocus;
  int get poolCount => count < 2 || !repeatFill ? count : count + edgeSlots * 2;
  int bookIndex(int slot) => count < 2
      ? 0
      : repeatFill
          ? (slot - edgeSlots) % count
          : slot.clamp(0, count - 1).toInt();
  int logicalLane(int slot) => count < 2
      ? 0
      : repeatFill
          ? (logicalFocus / count).floor() * count + slot - edgeSlots
          : slot.clamp(0, count - 1).toInt();
  static const depthX = ArchiveShelfGeometry.depthX;
  static const depthY = ArchiveShelfGeometry.depthY;
  static const radius = 1.48;
  static double spineFor(double width) => ArchiveShelfGeometry.spineFor(width);
  static double pitchFor(double width) => ArchiveShelfGeometry.pitchFor(width);
  static double coverFor(double width) => ArchiveShelfGeometry.coverFor(width);
  static double footprint(double spine, double cover) =>
      ArchiveShelfGeometry.footprint(spine, cover);
  static double pullDistance(double cover) =>
      ArchiveShelfGeometry.pullDistance(cover);
  static double baseY(double cover, double height) =>
      ArchiveShelfGeometry.baseY(cover, height);
  void configure(double width, double nextPitch) {
    if (_configured && viewport == width && pitch == nextPitch) return;
    _configured = true;
    viewport = width;
    pitch = nextPitch;
    final cover = coverFor(width);
    edgeSlots =
        ((width / 2 +
                    footprint(spineFor(width), cover) +
                    pullDistance(cover) * depthX) /
                pitch)
            .ceil() +
        2;
    revision++;
  }

  void move(double next, {bool notify = true}) {
    if (count < 2) next = 0;
    if (!repeatFill && count > 1) next = next.clamp(0, count - 1).toDouble();

    if ((logicalFocus - next).abs() < .000001) return;
    logicalFocus = next;
    revision++;
    if (notify) notifyListeners();
  }

  double railY(int slot) {
    return ArchiveShelfGeometry.railY(slot - focus);
  }

  double weight(int index) {
    final distance = (index - focus).abs();
    if (distance >= radius) return 0;
    final value = math.cos(distance / radius * math.pi / 2);
    // The loading skeleton already shows this crest. Keep its pose throughout
    // the ink handoff instead of dropping the selected book then lifting it.
    return value * value;
  }
}

class _ShelfRow extends MultiChildRenderObjectWidget {
  const _ShelfRow({
    required this.offset,
    required this.pose,
    required this.spine,
    required this.cover,
    required this.height,
    required this.dark,
    required super.children,
  });
  final ViewportOffset offset;
  final _WavePose pose;
  final double spine, cover, height;
  final bool dark;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      ArchiveShelfSceneRender._(offset, pose, spine, cover, height, dark);
  @override
  void updateRenderObject(
    BuildContext context,
    ArchiveShelfSceneRender renderObject,
  ) =>
      renderObject._update(offset, pose, spine, cover, height, dark);
}

class _ShelfParentData extends ContainerBoxParentData<RenderBox> {}

/// Parallel x-separated solids have a fixed occlusion order. Sorting by lift or
/// selected index causes impossible intersections and mid-scroll order pops.
class ArchiveShelfSceneRender extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ShelfParentData> {
  ArchiveShelfSceneRender._(
    this._scrollOffset,
    this._pose,
    this._spine,
    this._cover,
    this._height,
    this._dark,
  );
  ViewportOffset _scrollOffset;
  _WavePose _pose;
  double _spine, _cover, _height;
  bool _dark;
  final _boxes = <RenderBox>[];
  final _x = <double>[];
  final _clipLayer = LayerHandle<ClipRectLayer>();
  int debugLayoutCount = 0;

  /// Static shadow ink is shared by every translated volume in this scene.
  Path? _floorPath;
  Paint? _floorPaint;

  int _visibleRevision = -1;
  List<int> _visibleSlots = const [];
  double get debugFocus => _pose.logicalFocus;
  int get debugCentreSlot => _pose.focus.round();
  int get debugPoolCount => _pose.poolCount;
  double get debugPitch => _pose.pitch;
  List<int> get debugPaintOrder => _visible;

  Rect get _viewport => Offset.zero & size;
  Offset _offset(int i) =>
      Offset(_x[i] - _pose.focus * _pose.pitch, _pose.railY(i));
  List<int> get _visible {
    if (_visibleRevision == _pose.revision) return _visibleSlots;
    _visibleRevision = _pose.revision;
    return _visibleSlots = [
      for (var i = 0; i < _boxes.length; i++)
        if (_viewport.overlaps(_boxes[i].paintBounds.shift(_offset(i)))) i,
    ];
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ShelfParentData) {
      child.parentData = _ShelfParentData();
    }
  }

  void _update(
    ViewportOffset offset,
    _WavePose pose,
    double spine,
    double cover,
    double height,
    bool dark,
  ) {
    final geometryChanged = _scrollOffset != offset ||
        _pose != pose ||
        _spine != spine ||
        _cover != cover ||
        _height != height;
    final inkChanged = _dark != dark;
    final surfaceChanged = _spine != spine || _cover != cover || inkChanged;
    _scrollOffset = offset;
    if (_pose != pose) {
      if (attached) _pose.removeListener(_changed);
      _pose = pose;
      if (attached) _pose.addListener(_changed);
    }
    _spine = spine;
    _cover = cover;
    _height = height;
    _dark = dark;
    if (surfaceChanged) {
      _floorPath = null;
      _floorPaint = null;
    }
    if (geometryChanged) {
      _visibleRevision = -1;
      markNeedsLayout();
    } else if (inkChanged) {
      markNeedsPaint();
    }
  }

  void _changed() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pose.addListener(_changed);
  }

  @override
  void detach() {
    _pose.removeListener(_changed);
    super.detach();
  }

  @override
  void performLayout() {
    _visibleRevision = -1;
    size = constraints.biggest;
    _scrollOffset.applyViewportDimension(size.width);
    // A resized viewport may correct its pixels on the first attempt. Accept
    // the new dimensions before deriving the pool's fractional lane.
    for (var attempt = 0; attempt < 3; attempt++) {
      if (_scrollOffset.applyContentDimensions(
        _pose.count < 2 || !_pose.repeatFill ? 0 : double.negativeInfinity,
        _pose.count < 2
            ? 0
            : _pose.repeatFill
                ? double.infinity
                : (_pose.count - 1) * _pose.pitch,
      )) {
        break;
      }
    }
    _pose.move(_scrollOffset.pixels / _pose.pitch, notify: false);
    _boxes.clear();
    _x.clear();
    final start = _pose.viewport / 2 -
        _WavePose.footprint(_spine, _cover) / 2 +
        _WavePose.pullDistance(_cover) * _WavePose.depthX;
    var child = firstChild;
    while (child != null) {
      child.layout(BoxConstraints.tight(Size(_spine + _cover, size.height)));
      _x.add(start + _boxes.length * _pose.pitch);
      _boxes.add(child);
      child = childAfter(child);
    }
  }

  void _floor(Canvas canvas, Offset offset, List<int> visible) {
    if (_floorPath == null) {
      final depth = Offset(
        _cover * _WavePose.depthX,
        _cover * _WavePose.depthY,
      );
      const tail = Offset(-10, 10);
      final front = Offset(_spine, 1.4);
      _floorPath = Path()
        ..addPolygon([
          Offset.zero,
          front,
          front + depth,
          depth,
          depth + tail,
          tail,
        ], true);
      final ink = _dark ? ArchiveDesign.milk : const Color(0xFF8A806B);
      _floorPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [ink.withOpacity(.10), ink.withOpacity(0)],
        ).createShader(_floorPath!.getBounds());
    }
    for (final i in visible) {
      final origin = offset +
          _offset(i) +
          Offset(0, _WavePose.baseY(_cover, _height) + _height);
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.drawPath(_floorPath!, _floorPaint!);
      canvas.restore();
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final visible = _visible;
    _clipLayer.layer = context.pushClipRect(
      needsCompositing,
      offset,
      _viewport,
      (context, offset) {
        _floor(context.canvas, offset, visible);
        for (final i in visible) {
          context.paintChild(_boxes[i], offset + _offset(i));
        }
      },
      oldLayer: _clipLayer.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final i in _visible.reversed) {
      if (result.addWithPaintOffset(
        offset: _offset(i),
        position: position,
        hitTest: (result, position) =>
            _boxes[i].hitTest(result, position: position),
      )) {
        return true;
      }
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final offset = _offset(_boxes.indexOf(child));
    transform.translate(offset.dx, offset.dy);
  }

  @override
  Rect describeApproximatePaintClip(RenderObject child) => _viewport;

  @override
  void dispose() {
    _clipLayer.layer = null;
    super.dispose();
  }
}

class _BookVolume extends MultiChildRenderObjectWidget {
  const _BookVolume({
    super.key,
    required this.pose,
    required this.index,
    required this.spine,
    required this.cover,
    required this.height,
    required this.dark,
    required this.label,
    required this.direction,
    required this.onTap,
    required super.children,
  });
  final _WavePose pose;
  final int index;
  final double spine, cover, height;
  final bool dark;
  final String label;
  final TextDirection direction;
  final VoidCallback onTap;
  @override
  RenderObject createRenderObject(BuildContext context) => ArchiveBoxDepthRender._(
        pose,
        index,
        spine,
        cover,
        height,
        dark,
        label,
        direction,
        onTap,
      );
  @override
  void updateRenderObject(
    BuildContext context,
    ArchiveBoxDepthRender renderObject,
  ) =>
      renderObject._update(
        pose,
        index,
        spine,
        cover,
        height,
        dark,
        label,
        direction,
        onTap,
      );
}

class _ArchiveCapHitEntry extends BoxHitTestEntry {
  _ArchiveCapHitEntry(super.target, super.localPosition);
}

/// The top, front and projected side share exactly the same physical vertices.
class ArchiveBoxDepthRender extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _ShelfParentData> {
  ArchiveBoxDepthRender._(
    this._pose,
    this._index,
    this._spine,
    this._cover,
    this._height,
    this._dark,
    this._label,
    this._direction,
    this._onTap,
  ) {
    _capTap = TapGestureRecognizer(debugOwner: this)
      ..onTap = () {
        _onTap();
      };
  }
  _WavePose _pose;
  int _index;
  double _spine, _cover, _height;
  bool _dark;
  String _label;
  TextDirection _direction;
  VoidCallback _onTap;
  late final TapGestureRecognizer _capTap;
  final _spineLayer = LayerHandle<TransformLayer>();
  final _coverLayer = LayerHandle<TransformLayer>();
  int debugLayoutCount = 0;

  /// Translation does not change a book's cap geometry or gradient.
  Path? _capPath;
  Paint? _capFill, _capStroke;

  /// Culling, paint and accessibility reuse one exact pose per wave revision.
  int _geometryRevision = -1;
  Offset _resolvedOrigin = Offset.zero;
  Matrix4? _resolvedBase, _resolvedCover;
  Path? _resolvedTop;
  double get debugOpenFraction => _pose.weight(_index);
  bool get debugSelected => _pose.focus.round() == _index;
  Matrix4 get debugTransform => _coverTransform.clone();
  Matrix4 get debugSpineTransform => _base.clone();
  double get debugFootprint => _WavePose.footprint(_spine, _cover);
  Offset get _origin {
    if (_geometryRevision != _pose.revision) {
      _geometryRevision = _pose.revision;
      _resolvedBase = null;
      _resolvedCover = null;
      _resolvedTop = null;
      _resolvedOrigin =
          ArchiveShelfGeometry.origin(_cover, _height, debugOpenFraction) +
              Offset(0, _pose.loadingLift(_index));
    }
    return _resolvedOrigin;
  }

  Matrix4 get _base {
    final origin = _origin;
    return _resolvedBase ??= Matrix4.identity()
      ..setEntry(0, 2, _WavePose.depthX)
      ..setEntry(1, 2, _WavePose.depthY)
      ..setEntry(1, 0, .10)
      ..setEntry(0, 3, origin.dx)
      ..setEntry(1, 3, origin.dy);
  }

  Matrix4 get _coverTransform {
    final origin = _origin;
    return _resolvedCover ??= Matrix4.identity()
      ..setEntry(0, 0, _WavePose.depthX)
      ..setEntry(1, 0, _WavePose.depthY)
      ..setEntry(0, 3, origin.dx + _spine)
      ..setEntry(1, 3, origin.dy + _spine * .10);
  }

  Path get _topPath {
    final origin = _origin;
    final front = Offset(_spine, _spine * .10);
    final depth = Offset(_cover * _WavePose.depthX, _cover * _WavePose.depthY);
    return _resolvedTop ??= Path()
      ..addPolygon([
        origin,
        origin + front,
        origin + front + depth,
        origin + depth,
      ], true);
  }

  List<Offset> _face(Matrix4 matrix, double width) => [
        for (final point in [
          Offset.zero,
          Offset(width, 0),
          Offset(width, _height),
          Offset(0, _height),
        ])
          MatrixUtils.transformPoint(matrix, point),
      ];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ShelfParentData) {
      child.parentData = _ShelfParentData();
    }
  }

  void _update(
    _WavePose pose,
    int index,
    double spine,
    double cover,
    double height,
    bool dark,
    String label,
    TextDirection direction,
    VoidCallback onTap,
  ) {
    _geometryRevision = -1;
    if (_spine != spine || _cover != cover || _dark != dark) {
      _capPath = null;
      _capFill = null;
      _capStroke = null;
    }
    if (_pose != pose) {
      if (attached) _pose.removeListener(_changed);
      _pose = pose;
      if (attached) _pose.addListener(_changed);
    }
    if (_spine != spine || _cover != cover || _height != height) {
      _spine = spine;
      _cover = cover;
      _height = height;
      markNeedsLayout();
    }
    _index = index;
    _dark = dark;
    _label = label;
    _direction = direction;
    _onTap = onTap;
    _changed();
  }

  void _changed() {
    markNeedsPaint();
    markNeedsSemanticsUpdate();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _pose.addListener(_changed);
  }

  @override
  void detach() {
    _pose.removeListener(_changed);
    _spineLayer.layer = null;
    _coverLayer.layer = null;
    super.detach();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    firstChild!.layout(BoxConstraints.tight(Size(_spine, _height)));
    lastChild!.layout(BoxConstraints.tight(Size(_cover, _height)));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    _coverLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      _coverTransform,
      (context, offset) => context.paintChild(lastChild!, offset),
      oldLayer: _coverLayer.layer,
    );
    if (_capPath == null) {
      final front = Offset(_spine, _spine * .10);
      final depth = Offset(
        _cover * _WavePose.depthX,
        _cover * _WavePose.depthY,
      );
      _capPath = Path()
        ..addPolygon([Offset.zero, front, front + depth, depth], true);
      _capFill = Paint()
        ..shader = LinearGradient(
          colors: _dark
              ? [ArchiveDesign.darkRaisedHigh, ArchiveDesign.darkRaised]
              : [const Color(0xFFE3DFD3), ArchiveDesign.milk],
        ).createShader(_capPath!.getBounds());
      _capStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .4
        ..color = (_dark ? ArchiveDesign.darkMilk : const Color(0xFF9A927F))
            .withOpacity(.24);
    }
    final canvas = context.canvas;
    final origin = offset + _origin;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.drawPath(_capPath!, _capFill!);
    canvas.drawPath(_capPath!, _capStroke!);
    canvas.restore();
    _spineLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      _base,
      (context, offset) => context.paintChild(firstChild!, offset),
      oldLayer: _spineLayer.layer,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _base,
        position: position,
        hitTest: (result, position) =>
            firstChild!.hitTest(result, position: position),
      ) ||
      result.addWithPaintTransform(
        transform: _coverTransform,
        position: position,
        hitTest: (result, position) =>
            lastChild!.hitTest(result, position: position),
      );

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!paintBounds.contains(position)) return false;
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    if (_topPath.contains(position)) {
      result.add(_ArchiveCapHitEntry(this, position));
      return true;
    }
    return false;
  }

  @override
  void handleEvent(PointerEvent event, covariant BoxHitTestEntry entry) {
    if (entry is _ArchiveCapHitEntry && event is PointerDownEvent) {
      _capTap.addPointer(event);
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(child == firstChild ? _base : _coverTransform);

  @override
  Rect get paintBounds => semanticBounds.inflate(.5);

  @override
  Rect get semanticBounds {
    // Exact projected solid bounds without allocating matrices/paths for every
    // offscreen volume during each culling pass.
    final origin = _origin;
    return Rect.fromLTRB(
      origin.dx,
      origin.dy + _cover * _WavePose.depthY,
      origin.dx + debugFootprint,
      origin.dy + _height + _spine * .10,
    );
  }

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config.isSemanticBoundary = true;
    config.isButton = true;
    config.isSelected = debugSelected;
    config.label = _label;
    config.textDirection = _direction;
    config.onTap = _onTap;
    config.hint = debugSelected ? '中心档案，点按打开书籍' : '点按滚动到中心';
  }

  @override
  void dispose() {
    _capTap.dispose();
    _spineLayer.layer = null;
    _coverLayer.layer = null;
    super.dispose();
  }
}
