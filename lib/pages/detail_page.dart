import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'reader_page.dart';

class DetailPage extends StatefulWidget {
  final int articleId;
  final Novel? preview;

  const DetailPage({super.key, required this.articleId, this.preview});

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  Novel? _novel;
  BookCatalog? _catalog;
  bool _loading = true;
  bool _authRequired = false;
  bool _introExpanded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _novel = widget.preview;
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _authRequired = false;
      });
    }
    final api = AppScope.of(context, listen: false).api;
    try {
      final results = await Future.wait([
        api.getNovelInfo(widget.articleId),
        api.getCatalog(widget.articleId),
      ]);
      if (!mounted) return;
      setState(() {
        _novel = results[0] as Novel;
        _catalog = results[1] as BookCatalog;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _authRequired = e.isAuthError;
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  Future<void> _loginAndReload() async {
    final ok = await openLoginPage(context);
    if (ok) await _load();
  }

  Future<void> _toggleShelf(Novel novel) async {
    final state = AppScope.of(context, listen: false);
    if (state.isOnShelf(novel.id)) {
      await state.removeFromShelf(novel.id);
      if (!mounted) return;
      showToast(context, '已移出书架');
    } else {
      await state.addToShelf(novel);
      if (!mounted) return;
      showToast(context, '已加入书架');
    }
    if (mounted) setState(() {});
  }

  void _openReader(Novel novel, BookCatalog catalog, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReaderPage(
          novel: novel,
          catalog: catalog,
          initialIndex: index.clamp(0, catalog.flat.length - 1).toInt(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final novel = _novel;
    return Scaffold(
      backgroundColor: kPaper,
      body: PaperBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back, color: kInk, size: 20),
                    ),
                    Text(
                      'NOVEL / BV-${widget.articleId.toString().padLeft(6, '0')}',
                      style: mono(size: 9.5, color: kInkFaint, letterSpacing: 1.6),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
              Expanded(child: _buildBody(state, novel)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(AppState state, Novel? novel) {
    if (novel == null) {
      if (_loading) return const LoadingView(label: '正在载入书籍信息');
      return _buildAuthOrError();
    }
    final catalog = _catalog;
    final onShelf = state.isOnShelf(novel.id);
    final progress = state.getProgress(novel.id);
    int startIndex = 0;
    String readLabel = '开始阅读';
    if (catalog != null && catalog.flat.isNotEmpty && progress != null) {
      final idx = catalog.indexOfChapter(progress.chapterId);
      if (idx >= 0) {
        startIndex = idx;
        readLabel = '继续阅读';
      }
    }

    final entries = <_CatalogEntry>[];
    int flat = 0;
    if (catalog != null) {
      for (final vol in catalog.volumes) {
        entries.add(_CatalogEntry.volume(vol));
        for (final ch in vol.chapters) {
          entries.add(_CatalogEntry.chapter(ch, flat++));
        }
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 36),
      itemCount: 4 + entries.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _buildHeader(novel, onShelf, catalog, readLabel, startIndex);
        if (index == 1) return _buildActions(novel, onShelf, catalog, readLabel, startIndex);
        if (index == 2) return _buildIntro(novel);
        if (index == 3) {
          if (_error != null) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
              child: _errorCard(),
            );
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '目录',
                  style: serif(size: 19, weight: FontWeight.w600, letterSpacing: 1),
                ),
                const SizedBox(width: 10),
                if (catalog != null)
                  Text(
                    'CONTENTS / ${catalog.flat.length} 章',
                    style: mono(size: 9, color: kInkFaint, letterSpacing: 1.4),
                  ),
                const Spacer(),
                if (_loading)
                  const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 1.5, color: kInkFaint),
                  ),
              ],
            ),
          );
        }
        final i = index - 4;
        if (i >= entries.length) {
          if (catalog == null) return const SizedBox.shrink();
          return const EndMark(text: '— 目录完 —');
        }
        final entry = entries[i];
        if (entry.volume != null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
            child: Row(
              children: [
                Container(width: 3, height: 14, color: kInk),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.volume!.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serif(
                      size: 14,
                      weight: FontWeight.w600,
                      color: kInkSoft,
                    ),
                  ),
                ),
                Text(
                  '${entry.volume!.chapters.length} 章',
                  style: mono(size: 9, color: kInkFaint),
                ),
              ],
            ),
          );
        }
        final ch = entry.chapter!;
        final isCurrent = progress?.chapterId == ch.id;
        return InkWell(
          onTap: catalog == null
              ? null
              : () => _openReader(novel, catalog, entry.flatIndex ?? 0),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 10, 20, 10),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    ((entry.flatIndex ?? 0) + 1).toString().padLeft(2, '0'),
                    style: mono(
                      size: 9.5,
                      color: isCurrent ? kAccent : kInkFaint,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    ch.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: serif(
                      size: 13.5,
                      color: isCurrent ? kAccent : kInk,
                      weight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                      height: 1.45,
                    ),
                  ),
                ),
                if (ch.words > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${ch.words}字',
                    style: mono(size: 8.5, color: kInkFaint, letterSpacing: 0.4),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    Novel novel,
    bool onShelf,
    BookCatalog? catalog,
    String readLabel,
    int startIndex,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: kInk.withOpacity(0.16),
                      blurRadius: 14,
                      offset: const Offset(4, 8),
                    ),
                  ],
                ),
                child: BookCover(
                  url: novel.cover,
                  title: novel.title,
                  width: 108,
                  height: 150,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      novel.title,
                      style: serif(
                        size: 20,
                        weight: FontWeight.w600,
                        height: 1.35,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      novel.author,
                      style: serif(size: 13, color: kInkSoft),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _InfoChip(text: novel.statusText),
                        if (novel.wordsText.isNotEmpty)
                          _InfoChip(text: novel.wordsText),
                        if (novel.rating > 0)
                          _InfoChip(
                            text: '${novel.rating.toStringAsFixed(1)} 分',
                          ),
                      ],
                    ),
                    if (novel.lastUpdate.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '更新于 ${novel.lastUpdate}',
                        style: mono(size: 9, color: kInkFaint, letterSpacing: 0.8),
                      ),
                    ],
                    if (novel.lastChapter.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        '最新：${novel.lastChapter}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: serif(size: 11.5, color: kInkFaint),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (novel.tags.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: novel.tags
                  .map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: kLine),
                        color: kCard.withOpacity(0.5),
                      ),
                      child: Text(
                        t,
                        style: serif(size: 11, color: kInkSoft),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActions(
    Novel novel,
    bool onShelf,
    BookCatalog? catalog,
    String readLabel,
    int startIndex,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: ElevatedButton(
                onPressed: catalog == null || catalog.flat.isEmpty
                    ? null
                    : () => _openReader(novel, catalog, startIndex),
                style: ElevatedButton.styleFrom(
                  backgroundColor: kInk,
                  foregroundColor: kPaper,
                  disabledBackgroundColor: kLine,
                  disabledForegroundColor: kInkFaint,
                  elevation: 0,
                  shape: const RoundedRectangleBorder(),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.menu_book_outlined, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      readLabel,
                      style: serif(
                        size: 14,
                        weight: FontWeight.w600,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              onPressed: () => _toggleShelf(novel),
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: BorderSide(color: onShelf ? kInk : kLine),
                backgroundColor: onShelf ? kAccentSoft.withOpacity(0.5) : null,
                shape: const RoundedRectangleBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    onShelf ? Icons.bookmark_added : Icons.bookmark_add_outlined,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    onShelf ? '在书架' : '加书架',
                    style: serif(size: 13, weight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro(Novel novel) {
    if (novel.intro.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('简介', style: mono(size: 9.5, color: kInkFaint, letterSpacing: 1.8)),
          const SizedBox(height: 8),
          Text(
            novel.intro,
            maxLines: _introExpanded ? null : 5,
            overflow: _introExpanded ? null : TextOverflow.ellipsis,
            style: serif(size: 13, color: kInkSoft, height: 1.8),
          ),
          if (novel.intro.length > 110)
            GestureDetector(
              onTap: () => setState(() => _introExpanded = !_introExpanded),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _introExpanded ? '收起' : '展开全部',
                  style: serif(size: 12, color: kAccent, weight: FontWeight.w500),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAuthOrError() {
    if (_authRequired) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 30, color: kInkFaint),
              const SizedBox(height: 12),
              Text(
                _error ?? '本书需要登录后阅读',
                textAlign: TextAlign.center,
                style: serif(size: 14, color: kInkSoft, height: 1.6),
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: _loginAndReload,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kInk,
                  foregroundColor: kPaper,
                  elevation: 0,
                  shape: const RoundedRectangleBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 26,
                    vertical: 12,
                  ),
                ),
                child: Text(
                  '登录后查看',
                  style: serif(size: 14, weight: FontWeight.w600, letterSpacing: 1),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return ErrorView(message: _error ?? '加载失败', onRetry: _load);
  }

  Widget _errorCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard.withOpacity(0.7),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _error ?? '目录加载失败',
            style: serif(size: 13, color: kInkSoft, height: 1.5),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (_authRequired)
                TextButton(
                  onPressed: _loginAndReload,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    foregroundColor: kAccent,
                  ),
                  child: Text(
                    '登录文库账号',
                    style: serif(size: 13, weight: FontWeight.w600),
                  ),
                ),
              if (_authRequired) const SizedBox(width: 16),
              TextButton(
                onPressed: _load,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 32),
                  foregroundColor: kInkSoft,
                ),
                child: Text('重试', style: serif(size: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  final String text;

  const _InfoChip({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: kAccentSoft.withOpacity(0.6),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        text,
        style: mono(size: 9, color: kAccent, letterSpacing: 0.4),
      ),
    );
  }
}

class _CatalogEntry {
  final Volume? volume;
  final Chapter? chapter;
  final int? flatIndex;

  const _CatalogEntry.volume(Volume v)
      : volume = v,
        chapter = null,
        flatIndex = null;

  const _CatalogEntry.chapter(Chapter c, int idx)
      : volume = null,
        chapter = c,
        flatIndex = idx;
}
