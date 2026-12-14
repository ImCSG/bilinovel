import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_page.dart';

class _RankTab {
  final String label;
  final int type;
  final bool hasPeriod;

  const _RankTab(this.label, this.type, {this.hasPeriod = false});
}

class RankingPage extends StatefulWidget {
  const RankingPage({super.key});

  @override
  State<RankingPage> createState() => _RankingPageState();
}

class _RankingPageState extends State<RankingPage> {
  static const _tabs = [
    _RankTab('今日', 0, hasPeriod: true),
    _RankTab('点击', 1, hasPeriod: true),
    _RankTab('新书', 2),
    _RankTab('完结', 3),
    _RankTab('鲜花', 4, hasPeriod: true),
    _RankTab('收藏', 5, hasPeriod: true),
    _RankTab('推荐', 6, hasPeriod: true),
    _RankTab('更新', 7, hasPeriod: true),
  ];
  static const _periods = [
    ['day', '日榜'],
    ['week', '周榜'],
    ['month', '月榜'],
  ];

  int _tabIndex = 0;
  String _period = 'week';
  bool _loading = true;
  String? _error;
  List<Novel> _list = [];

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
    final tab = _tabs[_tabIndex];
    final api = AppScope.of(context, listen: false).api;
    try {
      final list = await api.getRanking(
        type: tab.type,
        page: 1,
        limit: 20,
        period: tab.hasPeriod ? _period : null,
      );
      if (!mounted) return;
      setState(() {
        _list = list;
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
        _error = '排行榜加载失败，请稍后重试';
        _loading = false;
      });
    }
  }

  void _selectTab(int i) {
    if (_tabIndex == i) return;
    setState(() {
      _tabIndex = i;
      _list = [];
    });
    _load();
  }

  void _selectPeriod(String p) {
    if (_period == p) return;
    setState(() {
      _period = p;
      _list = [];
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final tab = _tabs[_tabIndex];
    return SafeArea(
      bottom: false,
      child: PaperBackdrop(
        child: Column(
          children: [
            const PageHeader(
              eyebrow: 'RANKING / BILINOVEL',
              title: '排行榜',
            ),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _tabs.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final active = i == _tabIndex;
                  return GestureDetector(
                    onTap: () => _selectTab(i),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: active ? kInk : kCard.withOpacity(0.55),
                        border: Border.all(color: active ? kInk : kLine),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        _tabs[i].label,
                        style: serif(
                          size: 12.5,
                          color: active ? kPaper : kInkSoft,
                          weight: active ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  if (tab.hasPeriod)
                    ..._periods.map((p) {
                      final active = p[0] == _period;
                      return GestureDetector(
                        onTap: () => _selectPeriod(p[0]),
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                p[1],
                                style: serif(
                                  size: 12.5,
                                  color: active ? kInk : kInkFaint,
                                  weight: active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Container(
                                width: 16,
                                height: 1.5,
                                color: active ? kInk : Colors.transparent,
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  const Spacer(),
                  Text(
                    'TOP ${_list.length}',
                    style: mono(size: 8.5, color: kInkFaint, letterSpacing: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Container(height: 1, color: kLine.withOpacity(0.7)),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) return const LoadingView(label: '正在更新榜单');
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);
    if (_list.isEmpty) {
      return Center(
        child: Text('暂无榜单数据', style: serif(size: 13, color: kInkFaint)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: kInk,
      backgroundColor: kCard,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 32),
        itemCount: _list.length,
        itemBuilder: (context, i) {
          final novel = _list[i];
          return InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DetailPage(articleId: novel.id, preview: novel),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 38,
                    child: Text(
                      (i + 1).toString().padLeft(2, '0'),
                      style: mono(
                        size: 18,
                        color: i < 3 ? kInk : kInkFaint,
                        weight: i < 3 ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                  BookCover(
                    url: novel.cover,
                    title: novel.title,
                    width: 48,
                    height: 66,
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
                          '${novel.author} · ${novel.statusText}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: serif(size: 11.5, color: kInkSoft),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (novel.wordsText.isNotEmpty) novel.wordsText,
                            if (novel.lastUpdate.isNotEmpty) novel.lastUpdate,
                          ].join(' · '),
                          style: mono(
                            size: 8.5,
                            color: kInkFaint,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 18, color: kInkFaint),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
