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
  final ScrollController _scroll = ScrollController();
  final GlobalKey _catalogKey = GlobalKey();

  Novel? _novel;
  BookCatalog? _catalog;
  bool _loading = true;
  bool _authRequired = false;
  bool _introExpanded = false;
  bool _descending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _novel = widget.preview;
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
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

  void _scrollToCatalog() {
    final ctx = _catalogKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: 0.04,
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
              _buildTopBar(),
              Expanded(child: _buildBody(state, novel)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.arrow_back_rounded, color: kInk, size: 21),
          ),
          Expanded(
            child: Text(
              '作品详情',
              textAlign: TextAlign.center,
              style: sans(size: 14, weight: FontWeight.w500, color: kInk),
            ),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: _loading
                ? Center(
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: kInkFaint,
                      ),
                    ),
                  )
                : IconButton(
                    onPressed: _load,
                    icon: Icon(
                      Icons.refresh_rounded,
                      color: kInk,
                      size: 20,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(AppState state, Novel? novel) {
    if (novel == null) {
      if (_loading) return _buildLoading();
      return _buildAuthOrError();
    }
    final catalog = _catalog;
    final onShelf = state.isOnShelf(novel.id);
    final progress = state.getProgress(novel.id);
    final totalChapters = catalog?.flat.length ?? 0;
    int startIndex = 0;
    String readLabel = '开始阅读';
    if (catalog != null && catalog.flat.isNotEmpty && progress != null) {
      final idx = catalog.indexOfChapter(progress.chapterId);
      if (idx >= 0) {
        startIndex = idx;
        readLabel = '继续阅读';
      }
    }

    final entries = _buildEntries(catalog);

    return CustomScrollView(
      controller: _scroll,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      slivers: [
        SliverToBoxAdapter(child: _buildHero(novel)),
        SliverToBoxAdapter(child: _buildStats(novel, catalog)),
        if (progress != null && catalog != null && totalChapters > 0)
          SliverToBoxAdapter(
            child: _buildProgressCard(
              progress,
              startIndex,
              totalChapters,
            ),
          ),
        SliverToBoxAdapter(
          child: _buildActions(
            novel,
            onShelf,
            catalog,
            readLabel,
            startIndex,
          ),
        ),
        if (novel.intro.isNotEmpty)
          SliverToBoxAdapter(child: _buildIntro(novel)),
        SliverToBoxAdapter(child: _buildCatalogHeader(catalog)),
        if (catalog == null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: _error != null ? _errorCard() : _catalogLoadingCard(),
            ),
          )
        else
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _buildEntry(
                entries[index],
                novel,
                catalog,
                progress,
              ),
              childCount: entries.length,
            ),
          ),
        if (catalog != null && entries.isNotEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 20),
              child: EndMark(text: '— 目录完 —'),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 44)),
      ],
    );
  }

  List<_CatalogEntry> _buildEntries(BookCatalog? catalog) {
    if (catalog == null) return const [];
    final groups = <List<_CatalogEntry>>[];
    int flat = 0;
    for (final vol in catalog.volumes) {
      final group = <_CatalogEntry>[_CatalogEntry.volume(vol)];
      for (final ch in vol.chapters) {
        group.add(_CatalogEntry.chapter(ch, flat++));
      }
      groups.add(group);
    }
    final ordered = _descending ? groups.reversed.toList() : groups;
    final entries = <_CatalogEntry>[];
    for (final group in ordered) {
      entries.addAll(_descending ? group.reversed : group);
    }
    return entries;
  }

  Widget _buildHero(Novel novel) {
    final starColor =
        appIsDark ? const Color(0xFFE7B45C) : const Color(0xFFB8862F);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        children: [
          SizedBox(
            width: 124,
            height: 172,
            child: Stack(
              alignment: Alignment.center,
              children: [
                BookCover(
                  url: novel.cover,
                  title: novel.title,
                  width: 116,
                  height: 168,
                  radius: kRadiusSmall,
                ),
                if (novel.rating > 0)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: kLine),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.star_rounded,
                            size: 13,
                            color: starColor,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            novel.rating.toStringAsFixed(1),
                            style: sans(
                              size: 11,
                              weight: FontWeight.w600,
                              color: kInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            novel.title,
            textAlign: TextAlign.center,
            style: serif(
              size: 23,
              weight: FontWeight.w700,
              height: 1.35,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${novel.author} 著',
            textAlign: TextAlign.center,
            style: sans(size: 13, color: kInkSoft),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: novel.finished ? kAccentSoft : kCard,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: novel.finished
                        ? kAccent.withOpacity(0.35)
                        : kLine,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: novel.finished ? kAccent : kInkFaint,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      novel.statusText,
                      style: sans(
                        size: 11.5,
                        weight: FontWeight.w500,
                        color: novel.finished ? kAccent : kInkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              if (novel.lastUpdate.isNotEmpty)
                Text(
                  '更新于 ${novel.lastUpdate}',
                  style: sans(size: 11.5, color: kInkFaint),
                ),
            ],
          ),
          if (novel.tags.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: novel.tags
                  .map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: kLine),
                      ),
                      child: Text(
                        t,
                        style: sans(size: 11.5, color: kInkSoft),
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

  Widget _buildStats(Novel novel, BookCatalog? catalog) {
    final String ratingText =
        novel.rating > 0 ? novel.rating.toStringAsFixed(1) : '—';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
        decoration: minimalCard(),
        child: Row(
          children: [
            Expanded(
              child: _StatCell(
                label: '字数',
                value: novel.wordsText.isEmpty ? '—' : novel.wordsText,
              ),
            ),
            _StatDivider(),
            Expanded(
              child: _StatCell(
                label: '状态',
                value: novel.statusText,
              ),
            ),
            _StatDivider(),
            Expanded(
              child: _StatCell(
                label: '评分',
                value: ratingText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressCard(
    ReadingProgress progress,
    int startIndex,
    int totalChapters,
  ) {
    final overall = ((startIndex + progress.fraction.clamp(0.0, 1.0)) /
            totalChapters)
        .clamp(0.0, 1.0)
        .toDouble();
    final title = progress.chapterTitle.trim().isNotEmpty
        ? progress.chapterTitle.trim()
        : '第 ${startIndex + 1} 章';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: minimalCard(color: kAccentSoft),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.bookmark_rounded,
                  size: 14,
                  color: kAccent,
                ),
                const SizedBox(width: 6),
                Text(
                  '上次读到',
                  style: sans(
                    size: 12,
                    weight: FontWeight.w500,
                    color: kAccent,
                  ),
                ),
                const Spacer(),
                Text(
                  '${(overall * 100).round()}%',
                  style: sans(
                    size: 12,
                    weight: FontWeight.w600,
                    color: kAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: serif(
                size: 14.5,
                weight: FontWeight.w600,
                color: kInk,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '第 ${startIndex + 1} / $totalChapters 章',
              style: sans(size: 11.5, color: kInkSoft),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: overall,
                minHeight: 4,
                backgroundColor: kLine.withOpacity(0.7),
                valueColor: AlwaysStoppedAnimation<Color>(kAccent),
              ),
            ),
          ],
        ),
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
    final canRead = catalog != null && catalog.flat.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 46,
              child: ElevatedButton(
                onPressed: canRead
                    ? () => _openReader(novel, catalog, startIndex)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: kAccent,
                  foregroundColor: kOnAccent,
                  disabledBackgroundColor: kLine,
                  disabledForegroundColor: kInkFaint,
                  elevation: 0,
                  shadowColor: Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(kRadiusSmall),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      size: 17,
                      color: canRead ? kOnAccent : kInkFaint,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      readLabel,
                      style: sans(
                        size: 14.5,
                        weight: FontWeight.w600,
                        color: canRead ? kOnAccent : kInkFaint,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: () => _toggleShelf(novel),
              style: OutlinedButton.styleFrom(
                foregroundColor: onShelf ? kAccent : kInk,
                backgroundColor: onShelf ? kAccentSoft : kCard,
                side: BorderSide(
                  color: onShelf
                      ? kAccent.withOpacity(0.4)
                      : kLine,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 13),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    onShelf
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    size: 17,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    onShelf ? '在书架' : '加书架',
                    style: sans(size: 13, weight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 46,
            height: 46,
            child: OutlinedButton(
              onPressed: _scrollToCatalog,
              style: OutlinedButton.styleFrom(
                foregroundColor: kInkSoft,
                backgroundColor: kCard,
                side: BorderSide(color: kLine),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(kRadiusSmall),
                ),
                padding: EdgeInsets.zero,
              ),
              child: const Icon(Icons.format_list_bulleted_rounded, size: 19),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIntro(Novel novel) {
    final canExpand = novel.intro.length > 110;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '作品简介',
            style: serif(
              size: 19,
              weight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            decoration: minimalCard(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  novel.intro,
                  maxLines: _introExpanded ? null : 5,
                  overflow:
                      _introExpanded ? null : TextOverflow.ellipsis,
                  style: serif(
                    size: 13.5,
                    color: kInkSoft,
                    height: 1.85,
                  ),
                ),
                if (canExpand) ...[
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _introExpanded = !_introExpanded),
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 2,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _introExpanded ? '收起' : '展开全部',
                              style: sans(
                                size: 12.5,
                                color: kAccent,
                                weight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              _introExpanded
                                  ? Icons.expand_less_rounded
                                  : Icons.expand_more_rounded,
                              size: 16,
                              color: kAccent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogHeader(BookCatalog? catalog) {
    final count = catalog?.flat.length ?? 0;
    return Padding(
      key: _catalogKey,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Row(
        children: [
          Text(
            '目录',
            style: serif(
              size: 19,
              weight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 8),
          if (catalog != null)
            Text(
              '共 $count 章',
              style: sans(size: 12, color: kInkFaint),
            ),
          const Spacer(),
          if (_loading && catalog != null)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: kInkFaint,
                ),
              ),
            ),
          if (catalog != null && count > 0)
            GestureDetector(
              onTap: () => setState(() => _descending = !_descending),
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: kCard,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: kLine),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _descending
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 13,
                      color: kInkSoft,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _descending ? '倒序' : '正序',
                      style: sans(
                        size: 12,
                        color: kInkSoft,
                        weight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEntry(
    _CatalogEntry entry,
    Novel novel,
    BookCatalog catalog,
    ReadingProgress? progress,
  ) {
    if (entry.volume != null) {
      final vol = entry.volume!;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
            color: kPaperDeep,
            borderRadius: BorderRadius.circular(kRadiusSmall),
            border: Border.all(color: kLine),
          ),
          child: Row(
            children: [
              Icon(
                Icons.folder_open_rounded,
                size: 15,
                color: kInkSoft,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  vol.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: serif(
                    size: 14,
                    weight: FontWeight.w600,
                    color: kInk,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${vol.chapters.length} 章',
                style: sans(size: 11, color: kInkFaint),
              ),
            ],
          ),
        ),
      );
    }
    final ch = entry.chapter!;
    final isCurrent = progress?.chapterId == ch.id;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
      child: Material(
        color: isCurrent ? kAccentSoft : kCard,
        borderRadius: BorderRadius.circular(kRadiusSmall),
        child: InkWell(
          borderRadius: BorderRadius.circular(kRadiusSmall),
          onTap: () => _openReader(novel, catalog, entry.flatIndex ?? 0),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(kRadiusSmall),
              border: Border.all(
                color: isCurrent
                    ? kAccent.withOpacity(0.35)
                    : kLine.withOpacity(0.8),
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    ((entry.flatIndex ?? 0) + 1).toString().padLeft(2, '0'),
                    style: sans(
                      size: 11.5,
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
                      size: 14,
                      color: isCurrent ? kAccent : kInk,
                      weight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                      height: 1.45,
                    ),
                  ),
                ),
                if (isCurrent) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: kAccent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '在读',
                      style: sans(
                        size: 10,
                        color: kOnAccent,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                if (ch.words > 0) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${ch.words}字',
                    style: sans(size: 11, color: kInkFaint),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _catalogLoadingCard() {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: minimalCard(),
      child: Row(
        children: [
          SizedBox(
            width: 17,
            height: 17,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              color: kInkFaint,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '正在载入目录…',
            style: sans(size: 13, color: kInkSoft),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 1.8, color: kInkFaint),
          ),
          const SizedBox(height: 14),
          Text(
            '正在载入书籍信息',
            style: sans(size: 13, color: kInkSoft),
          ),
        ],
      ),
    );
  }

  Widget _buildAuthOrError() {
    if (_authRequired) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            decoration: minimalCard(radius: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: kPaperDeep,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 23,
                    color: kInkSoft,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _error ?? '本书需要登录后阅读',
                  textAlign: TextAlign.center,
                  style: sans(size: 13.5, color: kInkSoft, height: 1.6),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: _loginAndReload,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kAccent,
                      foregroundColor: kOnAccent,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(kRadiusSmall),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                    ),
                    child: Text(
                      '登录后查看',
                      style: sans(
                        size: 14,
                        weight: FontWeight.w600,
                        color: kOnAccent,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ErrorView(message: _error ?? '加载失败', onRetry: _load);
  }

  Widget _errorCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: minimalCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.error_outline_rounded,
                size: 16,
                color: kDanger,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _error ?? '目录加载失败',
                  style: sans(size: 13, color: kInkSoft, height: 1.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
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
                    style: sans(size: 13, weight: FontWeight.w600),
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
                child: Text('重试', style: sans(size: 13)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;

  const _StatCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: serif(
            size: 15.5,
            weight: FontWeight.w600,
            color: kInk,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: sans(
            size: 11,
            color: kInkFaint,
          ),
        ),
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 26,
      color: kLine,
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
