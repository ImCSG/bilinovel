import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  List<String> _tags = [];
  String? _selectedTag;
  List<Novel> _results = [];
  bool _loading = false;
  bool _loadingMore = false;
  bool _searched = false;
  String? _error;
  int _page = 1;
  static const int _pageSize = 20;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _loadTags();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadTags() async {
    try {
      final tags = await AppScope.of(context, listen: false).api.getTags();
      if (!mounted) return;
      setState(() => _tags = tags);
    } catch (_) {
      // 标签加载失败不影响搜索
    }
  }

  Future<void> _search({bool reset = true}) async {
    final keyword = _ctrl.text.trim();
    if (keyword.isEmpty && _selectedTag == null) {
      setState(() => _error = '请输入书名、作者或选择标签');
      return;
    }
    FocusScope.of(context).unfocus();
    if (reset) {
      setState(() {
        _page = 1;
        _results = [];
        _hasMore = false;
        _searched = true;
        _loading = true;
        _error = null;
      });
    } else {
      setState(() {
        _page += 1;
        _loadingMore = true;
      });
    }
    final api = AppScope.of(context, listen: false).api;
    try {
      final list = await api.search(
        keyword: _selectedTag == null ? keyword : null,
        tagName: _selectedTag,
        page: _page,
        size: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _results = list;
        } else {
          _results.addAll(list);
        }
        _hasMore = list.length >= _pageSize;
        _loading = false;
        _loadingMore = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isAuthError) {
        final ok = await openLoginPage(context);
        if (!mounted) return;
        if (ok) {
          await _search(reset: reset);
          return;
        }
        setState(() {
          _error = '搜索需要登录，请先登录文库账号';
          _loading = false;
          _loadingMore = false;
        });
        return;
      }
      setState(() {
        _error = e.message;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = '搜索失败，请稍后重试';
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _selectTag(String tag) {
    setState(() {
      if (_selectedTag == tag) {
        _selectedTag = null;
      } else {
        _selectedTag = tag;
        _ctrl.clear();
      }
    });
    if (_selectedTag != null) {
      _search();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      backgroundColor: kPaper,
      body: PaperBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.arrow_back, color: kInk, size: 20),
                    ),
                    Expanded(
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: minimalCard(radius: 12),
                        child: Row(
                          children: [
                            Icon(Icons.search, size: 18, color: kInkFaint),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _ctrl,
                                autofocus: false,
                                textInputAction: TextInputAction.search,
                                onSubmitted: (_) {
                                  setState(() => _selectedTag = null);
                                  _search();
                                },
                                style: sans(size: 14.5),
                                decoration: const InputDecoration(
                                  hintText: '搜索书名、作者或标签',
                                  isDense: true,
                                  filled: false,
                                  contentPadding: EdgeInsets.zero,
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _search,
                      style: TextButton.styleFrom(
                        backgroundColor: kAccent,
                        foregroundColor: kOnAccent,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        '搜索',
                        style: sans(
                          size: 13.5,
                          weight: FontWeight.w600,
                          color: kOnAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!state.loggedIn)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 2),
                  child: GestureDetector(
                    onTap: () async {
                      final ok = await openLoginPage(context);
                      if (ok && _searched) _search();
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: minimalCard(color: kAccentSoft, radius: 12),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, size: 16, color: kAccent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '搜索功能需要登录文库账号',
                              style: sans(size: 12.5, color: kInkSoft),
                            ),
                          ),
                          Text(
                            '去登录',
                            style: sans(
                              size: 12.5,
                              weight: FontWeight.w600,
                              color: kAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // 标签区
              if (_tags.isNotEmpty) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 32,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    itemCount: _tags.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final tag = _tags[i];
                      final active = tag == _selectedTag;
                      return GestureDetector(
                        onTap: () => _selectTag(tag),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(horizontal: 13),
                          decoration: BoxDecoration(
                            color: active ? kInk : kCard,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: active ? kInk : kLine,
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            tag,
                            style: sans(
                              size: 12.5,
                              color: active ? kPaper : kInkSoft,
                              weight: active ? FontWeight.w500 : FontWeight.w400,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(label: '正在检索书库');
    if (_error != null) {
      return ErrorView(
        message: _error!,
        onRetry: _searched ? _search : null,
      );
    }
    if (!_searched) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_stories_outlined, size: 30, color: kInkFaint),
            const SizedBox(height: 12),
            Text(
              '输入关键词，或点选上方标签开始检索',
              style: sans(size: 13, color: kInkFaint),
            ),
          ],
        ),
      );
    }
    if (_results.isEmpty) {
      return Center(
        child: Text('没有找到相关书籍', style: sans(size: 13, color: kInkFaint)),
      );
    }
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      itemCount: _results.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == _results.length) {
          if (_hasMore) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: OutlinedButton(
                  onPressed: _loadingMore ? null : () => _search(reset: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kInk,
                    disabledForegroundColor: kInkFaint,
                    side: BorderSide(color: kLine),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 9,
                    ),
                  ),
                  child: Text(
                    _loadingMore ? '加载中…' : '加载更多',
                    style: sans(size: 13, weight: FontWeight.w500),
                  ),
                ),
              ),
            );
          }
          return const EndMark(text: '已经到底了');
        }
        final novel = _results[i];
        return GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DetailPage(articleId: novel.id, preview: novel),
            ),
          ),
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: minimalCard(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BookCover(
                  url: novel.cover,
                  title: novel.title,
                  width: 58,
                  height: 80,
                  radius: 6,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        novel.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: serif(
                          size: 15,
                          weight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${novel.author} · ${novel.statusText}'
                        '${novel.wordsText.isNotEmpty ? ' · ${novel.wordsText}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sans(size: 11.5, color: kInkSoft),
                      ),
                      const SizedBox(height: 6),
                      if (novel.intro.isNotEmpty)
                        Text(
                          novel.intro,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: sans(
                            size: 12,
                            color: kInkFaint,
                            height: 1.5,
                          ),
                        ),
                      if (novel.tags.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          novel.tags.take(4).join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: sans(size: 11, color: kInkFaint),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
