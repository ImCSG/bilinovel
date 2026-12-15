import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/spine_shelf.dart';
import 'detail_page.dart';
import 'search_page.dart';

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({super.key});

  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  bool _loading = true;
  String? _error;
  List<Novel> _weekHot = [];
  List<Novel> _today = [];
  List<Novel> _click = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final api = AppScope.of(context, listen: false).api;
    try {
      final results = await Future.wait([
        api.getWeekHot(page: 1, limit: 10),
        api.getRanking(type: 0, page: 1, limit: 8),
        api.getRanking(type: 1, page: 1, limit: 10, period: 'week'),
      ]);
      if (!mounted) return;
      setState(() {
        _weekHot = results[0];
        _today = results[1];
        _click = results[2];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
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

  void _openDetail(Novel novel) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DetailPage(articleId: novel.id, preview: novel),
      ),
    );
  }

  /// 书架开页动画结束后，用淡入转场进入详情，衔接更自然。
  void _openDetailFromShelf(Novel novel) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, __, ___) =>
            DetailPage(articleId: novel.id, preview: novel),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          );
        },
      ),
    );
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SearchPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final carouselBooks = _weekHot.isNotEmpty ? _weekHot : _click;
    return SafeArea(
      bottom: false,
      child: PaperBackdrop(
        child: RefreshIndicator(
          onRefresh: _load,
          color: kInk,
          backgroundColor: kCard,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              // 顶部报头
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 16, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '哔哩轻小说',
                              style: serif(
                                size: 25,
                                weight: FontWeight.w600,
                                letterSpacing: 2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(color: kInk, width: 0.8),
                              ),
                              child: Text(
                                'BILINOVEL',
                                style: mono(
                                  size: 8,
                                  color: kInk,
                                  letterSpacing: 1.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'READING ARCHIVE / 阅读文库',
                          style: mono(
                            size: 9.5,
                            color: kInkFaint,
                            letterSpacing: 2.2,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    _CircleIconButton(
                      icon: Icons.search,
                      onTap: _openSearch,
                    ),
                  ],
                ),
              ),
              // 搜索条
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: GestureDetector(
                  onTap: _openSearch,
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: kCard.withOpacity(0.75),
                      border: Border.all(color: kLine),
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search, size: 17, color: kInkFaint),
                        const SizedBox(width: 8),
                        Text(
                          '搜索书名、作者或标签',
                          style: serif(size: 13, color: kInkFaint),
                        ),
                        const Spacer(),
                        Text(
                          'SEARCH',
                          style: mono(size: 8.5, color: kInkFaint),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_loading)
                const SizedBox(height: 360, child: LoadingView(label: '正在整理书架'))
              else if (_error != null)
                SizedBox(
                  height: 360,
                  child: ErrorView(message: _error!, onRetry: _load),
                )
              else ...[
                const SizedBox(height: 14),
                if (carouselBooks.isNotEmpty && _weekHot.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '本周书架',
                          style: serif(
                            size: 17,
                            weight: FontWeight.w600,
                            letterSpacing: 1,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'WEEKLY SHELF',
                            style: mono(
                              size: 8.5,
                              color: kInkFaint,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SpineShelf(
                    key: ValueKey(
                      'discover-spines-${carouselBooks.map((n) => n.id).join('-')}',
                    ),
                    books: carouselBooks,
                    onOpen: _openDetailFromShelf,
                  ),
                ],
                if (_today.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const _SectionTitle(
                    eyebrow: 'EDITOR\'S PICK',
                    title: '今日推荐',
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 208,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      itemCount: _today.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 14),
                      itemBuilder: (context, i) => NovelTile(
                        novel: _today[i],
                        width: 100,
                        onTap: () => _openDetail(_today[i]),
                      ),
                    ),
                  ),
                ],
                if (_click.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  const _SectionTitle(
                    eyebrow: 'WEEKLY RANKING',
                    title: '本周热榜',
                  ),
                  const SizedBox(height: 4),
                  ...List.generate(
                    _click.take(8).length,
                    (i) => _RankRow(
                      rank: i + 1,
                      novel: _click[i],
                      onTap: () => _openDetail(_click[i]),
                    ),
                  ),
                ],
                const EndMark(text: '— ARCHIVE END —'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: kLine),
          color: kCard.withOpacity(0.6),
        ),
        child: Icon(icon, size: 18, color: kInk),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String eyebrow;
  final String title;

  const _SectionTitle({required this.eyebrow, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            title,
            style: serif(
              size: 19,
              weight: FontWeight.w600,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              eyebrow,
              style: mono(size: 9, color: kInkFaint, letterSpacing: 1.6),
            ),
          ),
          Container(width: 26, height: 1, color: kInkFaint),
        ],
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  final int rank;
  final Novel novel;
  final VoidCallback onTap;

  const _RankRow({required this.rank, required this.novel, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: kLine.withOpacity(0.4),
      highlightColor: kLine.withOpacity(0.2),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Text(
                rank.toString().padLeft(2, '0'),
                style: mono(
                  size: 17,
                  color: rank <= 3 ? kInk : kInkFaint,
                  weight: FontWeight.w600,
                ),
              ),
            ),
            BookCover(
              url: novel.cover,
              title: novel.title,
              width: 44,
              height: 60,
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
                      size: 14.5,
                      weight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    novel.author,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: serif(size: 11.5, color: kInkSoft),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (novel.tags.isNotEmpty)
                        Expanded(
                          child: Text(
                            novel.tags.take(2).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: mono(size: 9, color: kInkFaint, letterSpacing: 0.6),
                          ),
                        ),
                      if (novel.wordsText.isNotEmpty)
                        Text(
                          novel.wordsText,
                          style: mono(size: 9, color: kInkFaint, letterSpacing: 0.6),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, size: 18, color: kInkFaint),
          ],
        ),
      ),
    );
  }
}
