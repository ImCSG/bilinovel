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
  AppState? _state;
  late int _index;
  ChapterContent? _content;
  bool _loading = true;
  bool _authRequired = false;
  String? _error;
  bool _restoring = false;
  double _fraction = 0;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);

  Chapter get _chapter => widget.catalog.flat[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex
        .clamp(0, widget.catalog.flat.length - 1)
        .toInt();
    _scroll = ScrollController();
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_state == null) {
      _state = AppScope.of(context, listen: false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadChapter(restoreInitial: true);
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

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    _fraction = max <= 0 ? 0 : (_scroll.offset / max).clamp(0.0, 1.0).toDouble();
    if (_restoring) return;
    final now = DateTime.now();
    if (now.difference(_lastSave).inMilliseconds > 1200) {
      _saveProgressNow();
    }
  }

  void _saveProgressNow() {
    final state = _state;
    final content = _content;
    if (state == null || content == null) return;
    if (widget.catalog.flat.isEmpty) return;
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

  Future<void> _loadChapter({required bool restoreInitial}) async {
    final state = _state!;
    final chapter = _chapter;
    final progress = state.getProgress(widget.novel.id);
    final double desiredFraction =
        restoreInitial && progress?.chapterId == chapter.id
            ? progress!.fraction.clamp(0.0, 1.0).toDouble()
            : 0.0;
    _restoring = true;
    _fraction = desiredFraction;
    setState(() {
      _loading = true;
      _error = null;
      _authRequired = false;
      _content = null;
    });

    final cached = ChapterCache.get(widget.novel.id, chapter.id);
    if (cached != null) {
      setState(() {
        _content = cached;
        _loading = false;
      });
      _applyRestore(desiredFraction);
      return;
    }

    try {
      final content = await state.api.getChapterText(widget.novel.id, chapter.id);
      ChapterCache.put(widget.novel.id, chapter.id, content);
      if (!mounted) return;
      setState(() {
        _content = content;
        _loading = false;
      });
      _applyRestore(desiredFraction);
    } on ApiException catch (e) {
      if (!mounted) return;
      _restoring = false;
      setState(() {
        _authRequired = e.isAuthError;
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      _restoring = false;
      setState(() {
        _error = '章节加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  void _applyRestore(double fraction) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scroll.hasClients) {
        final max = _scroll.position.maxScrollExtent;
        final target =
            max <= 0 ? 0.0 : (max * fraction).clamp(0.0, max).toDouble();
        _scroll.jumpTo(target);
      }
      _restoring = false;
      _saveProgressNow();
    });
  }

  Future<void> _goChapter(int delta) async {
    final next = _index + delta;
    if (next < 0 || next >= widget.catalog.flat.length) return;
    _saveProgressNow();
    setState(() => _index = next);
    await _loadChapter(restoreInitial: false);
  }

  Future<void> _loginAndReload() async {
    final ok = await openLoginPage(context);
    if (ok) await _loadChapter(restoreInitial: false);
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
    final total = widget.catalog.flat.length;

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
                    '${total.toString().padLeft(2, '0')}',
                    style: mono(size: 10, color: fgSoft, letterSpacing: 1.4),
                  ),
                  Expanded(
                    child: _NavButton(
                      label: '下一章 ›',
                      enabled: _index < total - 1,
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
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 1.8, color: fgSoft),
        ),
      );
    }
    if (_error != null) {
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
                    : () => _loadChapter(restoreInitial: false),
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
    final content = _content;
    if (content == null) return const SizedBox.shrink();

    final paragraphs = content.blocks.where((b) => !b.isImage).toList();
    final bodyStyle = serif(
      size: 16.5 * state.fontScale,
      color: fg,
      height: state.lineHeight,
      family: state.useSans ? kSans : kSerif,
    );

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 40),
      children: [
        Row(
          children: [
            Text(
              'CHAPTER ${(_index + 1).toString().padLeft(2, '0')}',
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
          content.chapterName.isNotEmpty ? content.chapterName : _chapter.title,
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
      ],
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
