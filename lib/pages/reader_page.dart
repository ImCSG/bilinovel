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

  Chapter get _chapter => widget.catalog.flat[_index];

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
    super.dispose();
  }

  GlobalKey _keyFor(int chapterIndex) =>
      _sectionKeys.putIfAbsent(chapterIndex, () => GlobalKey());

  void _onScroll() {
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
    });
    _maybeAutoFill();
  }

  Future<void> _goChapter(int delta) async {
    if (_loading) return;
    final target = _index + delta;
    if (target < 0 || target >= _total) return;
    _saveProgressNow();
    if (_contents.containsKey(target)) {
      _scrollToChapter(target);
      return;
    }
    if (target == _order.last + 1 && _contents.isNotEmpty) {
      await _loadNext();
      if (mounted && _contents.containsKey(target)) {
        _scrollToChapter(target);
      }
      return;
    }
    await _loadInitial(target, restore: false);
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = state.readerTheme;
    final bg = Color(theme.bg);
    final fg = Color(theme.fg);
    final fgSoft = Color(theme.fgSoft);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            // 顶部栏
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.arrow_back, color: fg, size: 20),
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
                            size: 12.5,
                            color: fg,
                            weight: FontWeight.w500,
                            family: state.useSans ? kSans : kSerif,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'READ / BV-${widget.novel.id.toString().padLeft(6, '0')}',
                          style: mono(
                            size: 8.5,
                            color: fgSoft,
                            letterSpacing: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _showSettings,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Text(
                        'AA',
                        style: serif(
                          size: 15,
                          weight: FontWeight.w600,
                          color: fg,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: fg.withOpacity(0.10)),
            Expanded(child: _buildContent(state, fg, fgSoft)),
            Container(height: 1, color: fg.withOpacity(0.10)),
            // 底部章节切换
            SizedBox(
              height: 46,
              child: Row(
                children: [
                  Expanded(
                    child: _NavButton(
                      label: '‹ 上一章',
                      enabled: _index > 0,
                      color: fg,
                      onTap: () => _goChapter(-1),
                    ),
                  ),
                  Text(
                    '${(_index + 1).toString().padLeft(2, '0')} / '
                    '${_total.toString().padLeft(2, '0')}',
                    style: mono(size: 10, color: fgSoft, letterSpacing: 1.4),
                  ),
                  Expanded(
                    child: _NavButton(
                      label: '下一章 ›',
                      enabled: _index < _total - 1,
                      color: fg,
                      alignRight: true,
                      onTap: () => _goChapter(1),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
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
                style: serif(size: 14, color: fgSoft, height: 1.6),
              ),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _authRequired
                    ? _loginAndReload
                    : () => _loadInitial(_index, restore: false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: fg,
                  side: BorderSide(color: fgSoft.withOpacity(0.5)),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                ),
                child: Text(
                  _authRequired ? '登录后继续阅读' : '重试',
                  style: serif(size: 13, weight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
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
                'CHAPTER ${(chapterIndex + 1).toString().padLeft(2, '0')}',
                style: mono(size: 9, color: fgSoft, letterSpacing: 1.8),
              ),
              const Spacer(),
              Text(
                content.wordCount > 0 ? '${content.wordCount} 字' : '',
                style: mono(size: 9, color: fgSoft, letterSpacing: 1),
              ),
            ],
          ),
          const SizedBox(height: 10),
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
          const SizedBox(height: 16),
          Container(width: 28, height: 2, color: fg),
          const SizedBox(height: 24),
          ...content.blocks.map((block) {
            if (block.isImage) {
              return _ReaderImage(url: resolveImageUrl(block.image!));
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
              style: mono(size: 10, color: fgSoft, letterSpacing: 2),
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
                style: serif(size: 11.5, color: fgSoft),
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
              style: serif(size: 12.5, color: fgSoft, height: 1.5),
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
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 9,
                ),
              ),
              child: Text(
                _nextAuth ? '登录后继续阅读' : '重试加载下一章',
                style: serif(size: 12.5, weight: FontWeight.w500),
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
            style: mono(size: 10, color: fgSoft, letterSpacing: 2),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          '继续下滑加载下一章',
          style: serif(size: 11, color: fgSoft.withOpacity(0.8)),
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
          style: serif(
            size: 12.5,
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

  const _ReaderImage({required this.url});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Image.network(
          url,
          headers: BilinovelApi.imageHeaders,
          fit: BoxFit.fitWidth,
          width: double.infinity,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return Container(
              height: 180,
              color: kPaperDeep.withOpacity(0.25),
              alignment: Alignment.center,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: kInkFaint,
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
            color: kPaperDeep.withOpacity(0.25),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.broken_image_outlined, color: kInkFaint, size: 22),
                const SizedBox(height: 6),
                Text(
                  '图片加载失败',
                  style: serif(size: 11, color: kInkFaint),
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
    final theme = state.readerTheme;
    return Container(
      decoration: const BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
      child: SafeArea(
        top: false,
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
                  style: serif(size: 17, weight: FontWeight.w600, letterSpacing: 1),
                ),
                const Spacer(),
                Text(
                  'READING OPTIONS',
                  style: mono(size: 8.5, color: kInkFaint, letterSpacing: 1.6),
                ),
              ],
            ),
            const SizedBox(height: 20),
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
            const SizedBox(height: 20),
            Text(
              '背景',
              style: mono(size: 9.5, color: kInkFaint, letterSpacing: 1.6),
            ),
            const SizedBox(height: 10),
            Row(
              children: ReaderTheme.values.map((t) {
                final active = t == theme;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => state.setReaderTheme(t),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: Color(t.bg),
                          border: Border.all(
                            color: active ? kInk : kLine,
                            width: active ? 1.6 : 1,
                          ),
                          borderRadius: BorderRadius.circular(4),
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
                              style: serif(
                                size: 10,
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
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _ToggleButton(
                    label: '衬线体',
                    active: !state.useSans,
                    serifStyle: true,
                    onTap: () => state.setUseSans(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ToggleButton(
                    label: '无衬线体',
                    active: state.useSans,
                    serifStyle: false,
                    onTap: () => state.setUseSans(true),
                  ),
                ),
              ],
            ),
          ],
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
        Text(label, style: serif(size: 13.5, color: kInk)),
        const Spacer(),
        _RoundButton(icon: Icons.remove, onTap: onMinus),
        SizedBox(
          width: 76,
          child: Text(
            value,
            textAlign: TextAlign.center,
            style: mono(size: 12, color: kInkSoft, letterSpacing: 0.6),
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
  final bool serifStyle;
  final VoidCallback onTap;

  const _ToggleButton({
    required this.label,
    required this.active,
    required this.serifStyle,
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
          color: active ? kInk : kPaper,
          border: Border.all(color: active ? kInk : kLine),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: serif(
            size: 13,
            weight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? kPaper : kInkSoft,
            family: serifStyle ? kSerif : kSans,
          ),
        ),
      ),
    );
  }
}
