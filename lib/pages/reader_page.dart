import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

class ReaderPage extends StatefulWidget {
  final Novel novel;
  final BookCatalog catalog;
  final int initialIndex;

  const ReaderPage({
    super.key,
    required this.novel,
    required this.catalog,
    required this.initialIndex,
  });

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

class _ReaderPageState extends State<ReaderPage> {
  late final ScrollController _scroll;
  final GlobalKey _listKey = GlobalKey();
  final Map<int, GlobalKey> _sectionKeys = {};
  final Map<int, ChapterContent> _contents = {};
  final List<int> _order = [];

  AppState? _state;
  late int _index;
  bool _loading = true;
  bool _authRequired = false;
  String? _error;
  bool _loadingNext = false;
  bool _loadNextScheduled = false;
  bool _nextAuth = false;
  String? _nextError;
  bool _restoring = false;
  int _generation = 0;
  double _fraction = 0;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  PageController? _pageController;
  Object? _layoutKey;
  List<_ReaderPage> _pages = const [];
  bool _chromeVisible = true;
  bool _isOnPlaceholder = false;
  ReaderMode? _lastMode;

  Chapter get _chapter => widget.catalog.flat[_index];

  ReaderMode get _mode => _state?.readerMode ?? ReaderMode.scroll;

  int get _total => widget.catalog.flat.length;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, _total - 1).toInt();
    _scroll = ScrollController();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null) {
      _state = AppScope.of(context, listen: false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadInitial(_index, restore: true);
      });
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _saveProgressNow();
    _scroll.dispose();
    _pageController?.dispose();
    _pageController = null;
    super.dispose();
  }

  GlobalKey _keyFor(int chapterIndex) =>
      _sectionKeys.putIfAbsent(chapterIndex, () => GlobalKey());

  void _onScroll() {
    if (_mode != ReaderMode.scroll) return;
    if (!_scroll.hasClients) return;
    _updateCurrentChapter();
    if (_restoring) return;
    final now = DateTime.now();
    if (now.difference(_lastSave).inMilliseconds > 1200) {
      _saveProgressNow();
    }
    if (_scroll.position.maxScrollExtent - _scroll.position.pixels < 900) {
      _scheduleLoadNext();
    }
  }

  /// 滚动回调可能发生在 layout 阶段，延迟到帧结束后再加载下一章。
  void _scheduleLoadNext() {
    if (_loadNextScheduled || _loadingNext || _loading) return;
    _loadNextScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadNextScheduled = false;
      if (mounted) _loadNext();
    });
  }

  /// 根据当前视口位置计算正在阅读的章节与章节内进度。
  void _updateCurrentChapter() {
    if (_order.isEmpty) return;
    final listContext = _listKey.currentContext;
    final listBox = listContext?.findRenderObject() as RenderBox?;
    if (listBox == null || !listBox.attached) return;
    final viewportTop = listBox.localToGlobal(Offset.zero).dy;
    final threshold = viewportTop + listBox.size.height * 0.28;
    int current = _order.first;
    double fraction = 0;
    for (final i in _order) {
      final ctx = _sectionKeys[i]?.currentContext;
      final box = ctx?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || box.size.height <= 0) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= threshold) {
        current = i;
        final raw = (threshold - top) / box.size.height;
        fraction = raw.clamp(0.0, 1.0).toDouble();
      }
    }
    _fraction = fraction;
    if (_index != current && mounted) {
      setState(() => _index = current);
    }
  }

  void _saveProgressNow() {
    final state = _state;
    if (state == null) return;
    if (_total == 0 || !_contents.containsKey(_index)) return;
    _lastSave = DateTime.now();
    state.saveProgress(
      widget.novel.id,
      ReadingProgress(
        chapterId: _chapter.id,
        chapterTitle: _chapter.title,
        chapterIndex: _index,
        fraction: _fraction,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Future<void> _loadInitial(int target, {required bool restore}) async {
    final state = _state!;
    final gen = ++_generation;
    final chapter = widget.catalog.flat[target];
    final progress = state.getProgress(widget.novel.id);
    final double desiredFraction =
        restore && progress?.chapterId == chapter.id
            ? progress!.fraction.clamp(0.0, 1.0).toDouble()
            : 0.0;
    _restoring = true;
    _fraction = desiredFraction;
    setState(() {
      _index = target;
      _loading = true;
      _error = null;
      _authRequired = false;
      _loadingNext = false;
      _nextAuth = false;
      _nextError = null;
      _isOnPlaceholder = false;
      _contents.clear();
      _order
        ..clear()
        ..add(target);
      _sectionKeys.clear();
    });

    ChapterContent? content = ChapterCache.get(widget.novel.id, chapter.id);
    if (content == null) {
      try {
        content = await state.api.getChapterText(widget.novel.id, chapter.id);
        ChapterCache.put(widget.novel.id, chapter.id, content);
      } on ApiException catch (e) {
        if (!mounted || gen != _generation) return;
        _restoring = false;
        setState(() {
          _authRequired = e.isAuthError;
          _error = e.message;
          _loading = false;
        });
        return;
      } catch (_) {
        if (!mounted || gen != _generation) return;
        _restoring = false;
        setState(() {
          _error = '章节加载失败，请稍后重试';
          _loading = false;
        });
        return;
      }
    }
    if (!mounted || gen != _generation) return;
    setState(() {
      _contents[target] = content!;
      _loading = false;
    });
    _applyRestore(target, desiredFraction);
  }

  void _applyRestore(int chapterIndex, double fraction) {
    if (_mode != ReaderMode.scroll) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _restoring = false;
        _saveProgressNow();
        if (_order.isNotEmpty && _order.last < _total - 1) {
          _scheduleLoadNext();
        }
      });
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _sectionKeys[chapterIndex]?.currentContext;
      final box = ctx?.findRenderObject() as RenderBox?;
      if (_scroll.hasClients && box != null && box.attached) {
        final listBox =
            _listKey.currentContext?.findRenderObject() as RenderBox?;
        final base = _scroll.offset +
            (listBox != null && listBox.attached
                ? box.localToGlobal(Offset.zero, ancestor: listBox).dy
                : 0.0);
        final max = _scroll.position.maxScrollExtent;
        final target =
            (base + box.size.height * fraction).clamp(0.0, max).toDouble();
        _scroll.jumpTo(target);
      }
      _restoring = false;
      _saveProgressNow();
      _maybeAutoFill();
    });
  }

  /// 当前章节内容不足以撑满屏幕时，自动连续加载下一章。
  void _maybeAutoFill() {
    if (_mode != ReaderMode.scroll) return;
    if (!mounted || _loading || _loadingNext) return;
    if (_order.isEmpty || _order.last >= _total - 1) return;
    if (_order.length >= 4) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (_scroll.position.maxScrollExtent - _scroll.position.pixels < 600) {
        _scheduleLoadNext();
      }
    });
  }

  Future<void> _loadNext() async {
    if (_loading || _loadingNext || _order.isEmpty) return;
    final last = _order.last;
    if (last >= _total - 1) return;
    final target = last + 1;
    if (_contents.containsKey(target)) return;
    final state = _state!;
    final gen = _generation;
    final chapter = widget.catalog.flat[target];
    setState(() {
      _loadingNext = true;
      _nextError = null;
      _nextAuth = false;
    });

    ChapterContent? content = ChapterCache.get(widget.novel.id, chapter.id);
    if (content == null) {
      try {
        content = await state.api.getChapterText(widget.novel.id, chapter.id);
        ChapterCache.put(widget.novel.id, chapter.id, content);
      } on ApiException catch (e) {
        if (!mounted || gen != _generation) return;
        setState(() {
          _loadingNext = false;
          _nextAuth = e.isAuthError;
          _nextError = e.message;
        });
        return;
      } catch (_) {
        if (!mounted || gen != _generation) return;
        setState(() {
          _loadingNext = false;
          _nextError = '下一章加载失败，请稍后重试';
        });
        return;
      }
    }
    if (!mounted || gen != _generation) return;
    if (_order.isEmpty || _order.last != target - 1) return;
    setState(() {
      _contents[target] = content!;
      _order.add(target);
      _loadingNext = false;
      _nextError = null;
      if (_mode != ReaderMode.scroll && _isOnPlaceholder) {
        _index = target;
        _fraction = 0;
        _isOnPlaceholder = false;
      }
    });
    _maybeAutoFill();
  }

  Future<void> _goChapter(int delta) => _goToChapter(_index + delta);

  Future<void> _goToChapter(int target) async {
    if (_loading) return;
    if (target < 0 || target >= _total) return;
    _saveProgressNow();
    final paging = _mode != ReaderMode.scroll;
    if (_contents.containsKey(target)) {
      if (paging) {
        _jumpToPagedChapter(target);
      } else {
        _scrollToChapter(target);
      }
      return;
    }
    if (target == _order.last + 1 && _contents.isNotEmpty) {
      await _loadNext();
      if (mounted && _contents.containsKey(target)) {
        if (paging) {
          _jumpToPagedChapter(target);
        } else {
          _scrollToChapter(target);
        }
      }
      return;
    }
    await _loadInitial(target, restore: false);
  }

  void _jumpToPagedChapter(int target) {
    setState(() {
      _index = target;
      _fraction = 0;
      _isOnPlaceholder = false;
      _chromeVisible = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = _pageController;
      if (controller == null || !controller.hasClients) return;
      final pos = _pages.indexWhere(
        (p) => !p.placeholder && p.chapterIndex == target && p.pageInChapter == 0,
      );
      if (pos >= 0 && pos < _pages.length) {
        controller.jumpToPage(pos);
      }
    });
  }

  void _scrollToChapter(int target) {
    setState(() => _index = target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _sectionKeys[target]?.currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _loginAndReload() async {
    final ok = await openLoginPage(context);
    if (ok) await _loadInitial(_index, restore: false);
  }

  Future<void> _loginAndLoadNext() async {
    final ok = await openLoginPage(context);
    if (ok) {
      setState(() {
        _nextError = null;
        _nextAuth = false;
      });
      await _loadNext();
    }
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => const _ReaderSettingsSheet(),
    );
  }

  void _showCatalog() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final state = AppScope.of(sheetContext);
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          expand: false,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: kLine,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                    child: Row(
                      children: [
                        Text(
                          '目录',
                          style: serif(
                            size: 18,
                            weight: FontWeight.w600,
                            color: kInk,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '共 $_total 章',
                          style: sans(size: 12, color: kInkFaint),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: () => Navigator.of(sheetContext).pop(),
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: kInkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: kLine),
                  Expanded(
                    child: ListView.builder(
                      controller: scrollController,
                      itemCount: _total,
                      itemBuilder: (context, i) {
                        final chapter = widget.catalog.flat[i];
                        final active = i == _index;
                        return InkWell(
                          onTap: () {
                            Navigator.of(sheetContext).pop();
                            _goToChapter(i);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? kAccentSoft
                                  : Colors.transparent,
                              border: Border(
                                bottom: BorderSide(
                                  color: kLine.withOpacity(0.6),
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 30,
                                  child: Text(
                                    (i + 1).toString().padLeft(2, '0'),
                                    style: sans(
                                      size: 11.5,
                                      color: active ? kAccent : kInkFaint,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    chapter.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: serif(
                                      size: 14,
                                      color: active ? kAccent : kInk,
                                      weight: active
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      family: state.useSans ? kSans : kSerif,
                                    ),
                                  ),
                                ),
                                if (active)
                                  Text(
                                    '当前',
                                    style: sans(
                                      size: 11.5,
                                      color: kAccent,
                                      weight: FontWeight.w500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // 应用处于暗色模式时，阅读器同步使用夜间配色并立即跟随切换。
    final theme = appIsDark ? ReaderTheme.night : state.readerTheme;
    final bg = Color(theme.bg);
    final fg = Color(theme.fg);
    final fgSoft = Color(theme.fgSoft);
    final brightness = state.brightness;
    final mode = state.readerMode;
    if (_lastMode != null && _lastMode != mode) {
      if (mode == ReaderMode.scroll && _contents.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _applyRestore(_index, _fraction);
        });
      }
    }
    _lastMode = mode;

    final body = Stack(
      children: [
        SafeArea(
          child: Column(
            children: [
              if (_chromeVisible) ...[
                // 顶部栏（跟随全局主题）
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  color: kPaper,
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: kInk,
                          size: 20,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.novel.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: serif(
                                size: 13,
                                color: kInk,
                                weight: FontWeight.w600,
                                family: state.useSans ? kSans : kSerif,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _chapter.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: sans(size: 10.5, color: kInkFaint),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: _showCatalog,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          child: Text(
                            '目录',
                            style: sans(
                              size: 13,
                              weight: FontWeight.w500,
                              color: kInk,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _showSettings,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                          child: Text(
                            'AA',
                            style: sans(
                              size: 14,
                              weight: FontWeight.w600,
                              color: kInk,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: kLine),
              ],
              Expanded(
                child: ColoredBox(
                  color: bg,
                  child: _buildContent(state, fg, fgSoft),
                ),
              ),
              if (_chromeVisible) ...[
                Container(height: 1, color: kLine),
                // 底部章节切换（跟随全局主题）
                Container(
                  height: 48,
                  color: kPaper,
                  child: Row(
                    children: [
                      Expanded(
                        child: _NavButton(
                          label: '‹ 上一章',
                          enabled: _index > 0,
                          color: kInk,
                          onTap: () => _goChapter(-1),
                        ),
                      ),
                      Text(
                        '${(_index + 1).toString().padLeft(2, '0')} / '
                        '${_total.toString().padLeft(2, '0')}',
                        style: sans(
                          size: 11.5,
                          color: kInkFaint,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Expanded(
                        child: _NavButton(
                          label: '下一章 ›',
                          enabled: _index < _total - 1,
                          color: kInk,
                          alignRight: true,
                          onTap: () => _goChapter(1),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (brightness < 0.999)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                color: Colors.black.withOpacity(
                  ((1 - brightness) * 0.85).clamp(0.0, 0.7).toDouble(),
                ),
              ),
            ),
          ),
      ],
    );

    return Scaffold(backgroundColor: bg, body: body);
  }

  Widget _buildContent(AppState state, Color fg, Color fgSoft) {
    if (_loading && _contents.isEmpty) {
      return Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 1.8, color: fgSoft),
        ),
      );
    }
    if (_error != null && _contents.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _authRequired ? Icons.lock_outline : Icons.cloud_off_outlined,
                size: 28,
                color: fgSoft,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: sans(size: 13.5, color: fgSoft, height: 1.6),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _authRequired
                    ? _loginAndReload
                    : () => _loadInitial(_index, restore: false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: fgSoft.withOpacity(0.5)),
                  shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  _authRequired ? '登录后继续阅读' : '重试',
                  style: sans(size: 13, weight: FontWeight.w500, color: fg),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (state.readerMode != ReaderMode.scroll) {
      return _buildPagedContent(state, fg, fgSoft);
    }
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => setState(() => _chromeVisible = !_chromeVisible),
      child: ListView(
        key: _listKey,
        controller: _scroll,
        padding: const EdgeInsets.only(top: 22, bottom: 40),
        children: [
          for (final i in _order)
            KeyedSubtree(
              key: _keyFor(i),
              child: _buildChapterSection(state, i, fg, fgSoft),
            ),
          _buildFooter(state, fg, fgSoft),
        ],
      ),
    );
  }

  Widget _buildPagedContent(AppState state, Color fg, Color fgSoft) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _ensurePages(state, fg, fgSoft, size, Directionality.of(context));
        final controller = _pageController;
        if (controller == null || _pages.isEmpty) {
          return const SizedBox.shrink();
        }
        final horizontal = state.readerMode == ReaderMode.horizontal;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (details) => _handleReaderTap(
            details.localPosition,
            size,
            state.readerMode,
            state.tapToTurn,
          ),
          child: PageView.builder(
            key: ValueKey(_layoutKey),
            controller: controller,
            scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
            itemCount: _pages.length,
            onPageChanged: _onPagedChanged,
            itemBuilder: (context, i) =>
                _buildPageWidget(state, fg, fgSoft, _pages[i]),
          ),
        );
      },
    );
  }

  void _handleReaderTap(
    Offset pos,
    Size size,
    ReaderMode mode,
    bool tapToTurn,
  ) {
    if (!tapToTurn) {
      setState(() => _chromeVisible = !_chromeVisible);
      return;
    }
    if (mode == ReaderMode.horizontal) {
      if (pos.dx < size.width * 0.28) {
        _turnPage(-1);
      } else if (pos.dx > size.width * 0.72) {
        _turnPage(1);
      } else {
        setState(() => _chromeVisible = !_chromeVisible);
      }
      return;
    }
    if (pos.dy < size.height * 0.25) {
      _turnPage(-1);
    } else if (pos.dy > size.height * 0.75) {
      _turnPage(1);
    } else {
      setState(() => _chromeVisible = !_chromeVisible);
    }
  }

  void _turnPage(int delta) {
    final controller = _pageController;
    if (controller == null || !controller.hasClients) return;
    final current = controller.page?.round() ?? 0;
    final target = current + delta;
    if (target < 0 || target >= _pages.length) return;
    controller.animateToPage(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _onPagedChanged(int flatIndex) {
    if (flatIndex < 0 || flatIndex >= _pages.length) return;
    final page = _pages[flatIndex];
    if (page.placeholder) {
      _isOnPlaceholder = true;
      if (!_loadingNext &&
          !_loading &&
          _order.isNotEmpty &&
          _order.last < _total - 1) {
        _scheduleLoadNext();
      }
      return;
    }
    _isOnPlaceholder = false;
    if (_index != page.chapterIndex ||
        (_fraction - page.fraction).abs() > 0.0005) {
      setState(() {
        _index = page.chapterIndex;
        _fraction = page.fraction;
      });
      final now = DateTime.now();
      if (now.difference(_lastSave).inMilliseconds > 1200) {
        _saveProgressNow();
      }
      if (page.pageInChapter >= page.chapterPageCount - 1 &&
          page.chapterIndex == _order.last &&
          _order.last < _total - 1) {
        _scheduleLoadNext();
      }
    }
  }

  void _ensurePages(
    AppState state,
    Color fg,
    Color fgSoft,
    Size size,
    TextDirection dir,
  ) {
    final key = Object.hash(
      state.readerMode.index,
      appIsDark ? ReaderTheme.night.index : state.readerTheme.index,
      state.useSans,
      state.fontScale,
      state.lineHeight,
      _chromeVisible,
      _order.join(','),
      _order.map((i) => _contents[i]?.hashCode ?? 0).join(','),
      size.width.round(),
      size.height.round(),
    );
    if (key == _layoutKey && _pages.isNotEmpty && _pageController != null) {
      return;
    }
    final pages = _paginate(state, fg, fgSoft, size, dir);
    int target = 0;
    if (pages.isNotEmpty) {
      final chapterFirst = pages.indexWhere(
        (p) => !p.placeholder && p.chapterIndex == _index,
      );
      if (chapterFirst >= 0) {
        final count = pages[chapterFirst].chapterPageCount;
        final within = (_fraction * count).floor().clamp(0, count - 1).toInt();
        target = (chapterFirst + within).clamp(0, pages.length - 1).toInt();
      } else if (_isOnPlaceholder) {
        target = pages.length - 1;
      }
    }
    final old = _pageController;
    _pageController = PageController(initialPage: target);
    _layoutKey = key;
    _pages = pages;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          old.dispose();
        } catch (_) {}
      });
    }
  }

  List<_ReaderPage> _paginate(
    AppState state,
    Color fg,
    Color fgSoft,
    Size size,
    TextDirection dir,
  ) {
    final width = (size.width - 44).clamp(120.0, 2000.0).toDouble();
    final contentHeight = (size.height - 58).clamp(120.0, 4000.0).toDouble();
    final bodySize = 16.5 * state.fontScale;
    final bodyStyle = serif(
      size: bodySize,
      color: fg,
      height: state.lineHeight,
      family: state.useSans ? kSans : kSerif,
    );
    final labelStyle = sans(size: 10.5, color: fgSoft, letterSpacing: 0.5);
    final titleStyle = serif(
      size: 21,
      weight: FontWeight.w600,
      color: fg,
      height: 1.42,
      letterSpacing: 0.4,
      family: state.useSans ? kSans : kSerif,
    );
    final endStyle = sans(size: 11, color: fgSoft, letterSpacing: 1);
    final gap = (12 * state.fontScale).clamp(8.0, 20.0).toDouble();
    final pages = <_ReaderPage>[];
    for (final chapterIndex in _order) {
      final content = _contents[chapterIndex];
      if (content == null) continue;
      final chapterTitle = content.chapterName.isNotEmpty
          ? content.chapterName
          : widget.catalog.flat[chapterIndex].title;
      final drafts = <_PageDraft>[];
      var current = <_PagedLine>[];
      var used = 0.0;
      void flush() {
        if (current.isNotEmpty) {
          drafts.add(_PageDraft(lines: current));
          current = <_PagedLine>[];
          used = 0;
        }
      }

      void addLine(_PagedLine line) {
        final h = line.height + line.gapAfter;
        if (current.isNotEmpty && used + line.height > contentHeight + 0.5) {
          flush();
        }
        current.add(line);
        used += h;
      }

      void addImage(String url) {
        flush();
        drafts.add(_PageDraft(imageUrl: url));
      }

      addLine(
        _PagedLine(
          text: '第 ${chapterIndex + 1} 章',
          style: labelStyle,
          height: 15,
          gapAfter: 8,
        ),
      );
      final titleLines = _splitTextLines(chapterTitle, titleStyle, width, dir);
      for (var i = 0; i < titleLines.length; i++) {
        addLine(
          _PagedLine(
            text: titleLines[i].text,
            style: titleStyle,
            height: titleLines[i].height,
            gapAfter: i == titleLines.length - 1 ? 16 : 0,
          ),
        );
      }
      for (final block in content.blocks) {
        if (block.isImage) {
          addImage(resolveImageUrl(block.image!));
          continue;
        }
        final text = block.text ?? '';
        if (text.trim().isEmpty) continue;
        final lines = _splitTextLines(text, bodyStyle, width, dir);
        for (var i = 0; i < lines.length; i++) {
          addLine(
            _PagedLine(
              text: lines[i].text,
              style: bodyStyle,
              height: lines[i].height,
              gapAfter: i == lines.length - 1 ? gap : 0,
            ),
          );
        }
      }
      if (content.blocks.isNotEmpty) {
        addLine(
          _PagedLine(
            text: content.blocks.every((b) => b.isImage)
                ? '— 插画 —'
                : '— 本章完 —',
            style: endStyle,
            height: 24,
            gapAfter: 0,
            center: true,
          ),
        );
      }
      flush();
      if (drafts.isEmpty) drafts.add(_PageDraft(lines: const []));
      for (var i = 0; i < drafts.length; i++) {
        pages.add(
          _ReaderPage(
            chapterIndex: chapterIndex,
            pageInChapter: i,
            chapterPageCount: drafts.length,
            lines: drafts[i].lines,
            imageUrl: drafts[i].imageUrl,
          ),
        );
      }
    }
    pages.add(_ReaderPage.placeholder());
    return pages;
  }

  List<_MeasuredLine> _splitTextLines(
    String text,
    TextStyle style,
    double maxWidth,
    TextDirection dir,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: dir,
      maxLines: null,
    )..layout(maxWidth: maxWidth);
    final metrics = painter.computeLineMetrics();
    final out = <_MeasuredLine>[];
    for (var i = 0; i < metrics.length; i++) {
      final m = metrics[i];
      final pos = painter.getPositionForOffset(
        Offset(maxWidth * 0.5, m.baseline - m.height * 0.5),
      );
      final boundary = painter.getLineBoundary(pos);
      final start = boundary.start.clamp(0, text.length).toInt();
      final end = boundary.end.clamp(0, text.length).toInt();
      out.add(_MeasuredLine(text.substring(start, end), m.height));
    }
    painter.dispose();
    if (out.isEmpty) {
      out.add(
        _MeasuredLine(
          text,
          (style.fontSize ?? 16) * (style.height ?? 1.4),
        ),
      );
    }
    return out;
  }

  Widget _buildPageWidget(
    AppState state,
    Color fg,
    Color fgSoft,
    _ReaderPage page,
  ) {
    if (page.placeholder) return _buildPlaceholder(state, fg, fgSoft);
    final chapter = widget.catalog.flat[page.chapterIndex];
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: page.imageUrl != null
                ? _buildPageImage(page.imageUrl!, fgSoft)
                : SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children:
                          page.lines.map(_buildPagedLine).toList(growable: false),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  chapter.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sans(size: 10.5, color: fgSoft),
                ),
              ),
              Text(
                '${page.pageInChapter + 1} / ${page.chapterPageCount}',
                style: sans(size: 10.5, color: fgSoft, letterSpacing: 0.5),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPagedLine(_PagedLine line) {
    return Padding(
      padding: EdgeInsets.only(bottom: line.gapAfter),
      child: SizedBox(
        height: line.height,
        width: double.infinity,
        child: Align(
          alignment: line.center ? Alignment.center : Alignment.centerLeft,
          child: Text(
            line.text,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: line.style,
          ),
        ),
      ),
    );
  }

  Widget _buildPageImage(String url, Color fgSoft) {
    return Center(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Image.network(
          url,
          headers: BilinovelApi.imageHeaders,
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: fgSoft,
                ),
              ),
            );
          },
          errorBuilder: (context, error, stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, color: fgSoft, size: 22),
                const SizedBox(height: 6),
                Text('图片加载失败', style: sans(size: 11.5, color: fgSoft)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder(AppState state, Color fg, Color fgSoft) {
    if (_order.isEmpty || _order.last >= _total - 1) {
      return Center(
        child: Text(
          '— 全书完 —',
          style: sans(size: 12, color: fgSoft, letterSpacing: 1.2),
        ),
      );
    }
    if (_loadingNext) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 15,
              height: 15,
              child: CircularProgressIndicator(strokeWidth: 1.6, color: fgSoft),
            ),
            const SizedBox(width: 10),
            Text('正在加载下一章…', style: sans(size: 12, color: fgSoft)),
          ],
        ),
      );
    }
    if (_nextError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _nextError!,
                textAlign: TextAlign.center,
                style: sans(size: 12.5, color: fgSoft, height: 1.5),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _nextAuth
                    ? _loginAndLoadNext
                    : () {
                        setState(() {
                          _nextError = null;
                          _nextAuth = false;
                        });
                        _loadNext();
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: fgSoft.withOpacity(0.5)),
                  shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 9,
                  ),
                ),
                child: Text(
                  _nextAuth ? '登录后继续阅读' : '重试加载下一章',
                  style: sans(size: 12.5, weight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: Text(
        state.readerMode == ReaderMode.horizontal
            ? '继续左滑加载下一章'
            : '继续上滑加载下一章',
        style: sans(size: 12, color: fgSoft),
      ),
    );
  }

  Widget _buildChapterSection(
    AppState state,
    int chapterIndex,
    Color fg,
    Color fgSoft,
  ) {
    final content = _contents[chapterIndex];
    if (content == null) return const SizedBox.shrink();
    final chapter = widget.catalog.flat[chapterIndex];
    final paragraphs = content.blocks.where((b) => !b.isImage).toList();
    final bodyStyle = serif(
      size: 16.5 * state.fontScale,
      color: fg,
      height: state.lineHeight,
      family: state.useSans ? kSans : kSerif,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '第 ${chapterIndex + 1} 章',
                style: sans(size: 11, color: fgSoft, letterSpacing: 0.5),
              ),
              const Spacer(),
              Text(
                content.wordCount > 0 ? '${content.wordCount} 字' : '',
                style: sans(size: 11, color: fgSoft),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content.chapterName.isNotEmpty ? content.chapterName : chapter.title,
            style: serif(
              size: 23,
              weight: FontWeight.w600,
              color: fg,
              height: 1.45,
              letterSpacing: 0.5,
              family: state.useSans ? kSans : kSerif,
            ),
          ),
          const SizedBox(height: 22),
          ...content.blocks.map((block) {
            if (block.isImage) {
              return _ReaderImage(
                url: resolveImageUrl(block.image!),
                soft: fgSoft,
              );
            }
            return Padding(
              padding: EdgeInsets.only(
                bottom: (12 * state.fontScale).clamp(8, 20).toDouble(),
              ),
              child: Text(block.text ?? '', style: bodyStyle),
            );
          }),
          const SizedBox(height: 12),
          Center(
            child: Text(
              paragraphs.isEmpty && content.blocks.isNotEmpty ? '— 插画 —' : '— 本章完 —',
              style: sans(size: 11.5, color: fgSoft, letterSpacing: 1.2),
            ),
          ),
          const SizedBox(height: 26),
          Divider(height: 1, color: fg.withOpacity(0.10)),
          const SizedBox(height: 22),
        ],
      ),
    );
  }

  Widget _buildFooter(AppState state, Color fg, Color fgSoft) {
    final atEnd = _order.isNotEmpty && _order.last >= _total - 1;
    if (_order.isEmpty) return const SizedBox.shrink();
    if (_loadingNext) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 22),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 1.6, color: fgSoft),
              ),
              const SizedBox(width: 10),
              Text(
                '正在加载下一章…',
                style: sans(size: 12, color: fgSoft),
              ),
            ],
          ),
        ),
      );
    }
    if (_nextError != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(22, 8, 22, 20),
        child: Column(
          children: [
            Text(
              _nextError!,
              textAlign: TextAlign.center,
              style: sans(size: 12.5, color: fgSoft, height: 1.5),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _nextAuth
                  ? _loginAndLoadNext
                  : () {
                      setState(() {
                        _nextError = null;
                        _nextAuth = false;
                      });
                      _loadNext();
                    },
              style: OutlinedButton.styleFrom(
                foregroundColor: fg,
                side: BorderSide(color: fgSoft.withOpacity(0.5)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 9,
                ),
              ),
              child: Text(
                _nextAuth ? '登录后继续阅读' : '重试加载下一章',
                style: sans(size: 12.5, weight: FontWeight.w500),
              ),
            ),
          ],
        ),
      );
    }
    if (atEnd) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            '— 全书完 —',
            style: sans(size: 12, color: fgSoft, letterSpacing: 1.2),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          '继续下滑加载下一章',
          style: sans(size: 12, color: fgSoft.withOpacity(0.8)),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  final String label;
  final bool enabled;
  final Color color;
  final VoidCallback onTap;
  final bool alignRight;

  const _NavButton({
    required this.label,
    required this.enabled,
    required this.color,
    required this.onTap,
    this.alignRight = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Container(
        alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Text(
          label,
          style: sans(
            size: 13,
            color: enabled ? color : color.withOpacity(0.28),
            weight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _ReaderImage extends StatelessWidget {
  final String url;
  final Color soft;

  const _ReaderImage({required this.url, required this.soft});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Image.network(
          url,
          headers: BilinovelApi.imageHeaders,
          fit: BoxFit.fitWidth,
          width: double.infinity,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Container(
              height: 180,
              color: soft.withOpacity(0.10),
              alignment: Alignment.center,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: soft,
                  value: progress.expectedTotalBytes != null
                      ? progress.cumulativeBytesLoaded /
                          progress.expectedTotalBytes!
                      : null,
                ),
              ),
            );
          },
          errorBuilder: (context, error, stack) => Container(
            height: 120,
            alignment: Alignment.center,
            color: soft.withOpacity(0.10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, color: soft, size: 22),
                const SizedBox(height: 6),
                Text(
                  '图片加载失败',
                  style: sans(size: 12, color: soft),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReaderSettingsSheet extends StatelessWidget {
  const _ReaderSettingsSheet();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = appIsDark ? ReaderTheme.night : state.readerTheme;
    return Container(
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: kLine,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Text(
                  '阅读设置',
                  style: serif(size: 18, weight: FontWeight.w600),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, size: 20, color: kInkSoft),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '阅读模式',
              style: sans(
                size: 12,
                color: kInkFaint,
                weight: FontWeight.w500,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: ReaderMode.values.map((m) {
                final active = m == state.readerMode;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: m == ReaderMode.vertical ? 0 : 8,
                    ),
                    child: _ToggleButton(
                      label: m.label,
                      active: active,
                      onTap: () => state.setReaderMode(m),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 8),
            Text(
              state.readerMode == ReaderMode.scroll
                  ? '连续滚动阅读，点击正文可隐藏/显示菜单'
                  : state.tapToTurn
                      ? state.readerMode == ReaderMode.horizontal
                          ? '左右滑动翻页；点屏幕左右两侧翻页，点中间隐藏/显示菜单'
                          : '上下滑动翻页；点屏幕上下两侧翻页，点中间隐藏/显示菜单'
                      : '点击翻页已关闭；左右/上下滑动仍可翻页，点击屏幕显示/隐藏菜单',
              style: sans(size: 11.5, color: kInkFaint, height: 1.5),
            ),
            if (state.readerMode != ReaderMode.scroll) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                decoration: minimalCard(color: kPaper, radius: kRadiusSmall),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '点击翻页',
                            style: sans(size: 13.5, color: kInk),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '关闭后点按屏幕只会显示或隐藏菜单',
                            style: sans(size: 11, color: kInkFaint),
                          ),
                        ],
                      ),
                    ),
                    Transform.scale(
                      scale: 0.86,
                      child: Switch(
                        value: state.tapToTurn,
                        onChanged: (v) => state.setTapToTurn(v),
                        activeColor: kOnAccent,
                        activeTrackColor: kAccent,
                        inactiveThumbColor: kInkSoft,
                        inactiveTrackColor: kLine,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            _SettingRow(
              label: '字号',
              value: '${(state.fontScale * 100).round()}%',
              onMinus: () => state.setFontScale(state.fontScale - 0.06),
              onPlus: () => state.setFontScale(state.fontScale + 0.06),
            ),
            const SizedBox(height: 14),
            _SettingRow(
              label: '行距',
              value: state.lineHeight.toStringAsFixed(2),
              onMinus: () => state.setLineHeight(state.lineHeight - 0.1),
              onPlus: () => state.setLineHeight(state.lineHeight + 0.1),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('亮度', style: sans(size: 13.5, color: kInk)),
                const SizedBox(width: 8),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 2,
                      activeTrackColor: kAccent,
                      inactiveTrackColor: kLine,
                      thumbColor: kAccent,
                      overlayColor: kAccent.withOpacity(0.08),
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                    ),
                    child: Slider(
                      value: state.brightness.clamp(0.3, 1.0).toDouble(),
                      min: 0.3,
                      max: 1.0,
                      divisions: 14,
                      onChanged: (v) => state.setBrightness(v),
                    ),
                  ),
                ),
                SizedBox(
                  width: 42,
                  child: Text(
                    '${(state.brightness * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: sans(size: 12, color: kInkSoft),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '背景',
              style: sans(
                size: 12,
                color: kInkFaint,
                weight: FontWeight.w500,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: ReaderTheme.values.map((t) {
                final active = t == theme;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => state.setReaderTheme(t),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: t == ReaderTheme.values.last ? 0 : 8,
                      ),
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: Color(t.bg),
                          border: Border.all(
                            color: active ? kAccent : kLine,
                            width: active ? 1.6 : 1,
                          ),
                          borderRadius: BorderRadius.circular(kRadiusSmall),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Aa',
                              style: serif(
                                size: 14,
                                weight: FontWeight.w600,
                                color: Color(t.fg),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t.label,
                              style: sans(
                                size: 10.5,
                                color: Color(t.fgSoft),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            if (appIsDark) ...[
              const SizedBox(height: 8),
              Text(
                '深色模式下阅读背景自动使用夜间配色；切回浅色模式后恢复手动选择。',
                style: sans(size: 11, color: kInkFaint, height: 1.5),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _ToggleButton(
                    label: '衬线体',
                    active: !state.useSans,
                    onTap: () => state.setUseSans(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ToggleButton(
                    label: '无衬线体',
                    active: state.useSans,
                    onTap: () => state.setUseSans(true),
                  ),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  const _SettingRow({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(label, style: sans(size: 13.5, color: kInk)),
        const Spacer(),
        _RoundButton(icon: Icons.remove, onTap: onMinus),
        SizedBox(
          width: 76,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: sans(size: 12.5, color: kInkSoft),
          ),
        ),
        _RoundButton(icon: Icons.add, onTap: onPlus),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _RoundButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: kLine),
          color: kPaper,
        ),
        child: Icon(icon, size: 16, color: kInk),
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ToggleButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? kAccent : kCard,
          border: Border.all(color: active ? kAccent : kLine),
          borderRadius: BorderRadius.circular(kRadiusSmall),
        ),
        child: Text(
          label,
          style: sans(
            size: 13,
            weight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? kOnAccent : kInkSoft,
          ),
        ),
      ),
    );
  }
}

class _PagedLine {
  final String text;
  final TextStyle style;
  final double height;
  final double gapAfter;
  final bool center;

  const _PagedLine({
    required this.text,
    required this.style,
    required this.height,
    this.gapAfter = 0,
    this.center = false,
  });
}

class _MeasuredLine {
  final String text;
  final double height;

  const _MeasuredLine(this.text, this.height);
}

class _PageDraft {
  final List<_PagedLine> lines;
  final String? imageUrl;

  _PageDraft({this.lines = const [], this.imageUrl});
}

class _ReaderPage {
  final int chapterIndex;
  final int pageInChapter;
  final int chapterPageCount;
  final List<_PagedLine> lines;
  final String? imageUrl;
  final bool placeholder;

  const _ReaderPage({
    this.chapterIndex = -1,
    this.pageInChapter = 0,
    this.chapterPageCount = 1,
    this.lines = const [],
    this.imageUrl,
    this.placeholder = false,
  });

  const _ReaderPage.placeholder()
      : chapterIndex = -1,
        pageInChapter = 0,
        chapterPageCount = 1,
        lines = const [],
        imageUrl = null,
        placeholder = true;

  double get fraction =>
      chapterPageCount <= 1 ? 0 : pageInChapter / chapterPageCount;
}
