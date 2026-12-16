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
    AppScope.of(context);
    final tab = _tabs[_tabIndex];
    return SafeArea(
      bottom: false,
      child: PaperBackdrop(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '排行榜',
                    style: serif(
                      size: 24,
                      weight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '共 ${_list.length} 本',
                    style: sans(size: 12, color: kInkFaint),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 32,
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
                        color: active ? kInk : kCard,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: active ? kInk : kLine,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        _tabs[i].label,
                        style: sans(
                          size: 13,
                          color: active ? kPaper : kInkSoft,
                          weight: active ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (tab.hasPeriod) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: kSurfaceHigh,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: _periods.map((p) {
                          final active = p[0] == _period;
                          return GestureDetector(
                            onTap: () => _selectPeriod(p[0]),
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: active ? kCard : Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: active ? kLine : Colors.transparent,
                                  width: 0.8,
                                ),
                              ),
                              child: Text(
                                p[1],
                                style: sans(
                                  size: 12,
                                  color: active ? kInk : kInkSoft,
                                  weight: active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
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
        child: Text('暂无榜单数据', style: sans(size: 13, color: kInkFaint)),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: kInk,
      backgroundColor: kCard,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
        itemCount: _list.length,
        itemBuilder: (context, i) {
          final novel = _list[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        DetailPage(articleId: novel.id, preview: novel),
                  ),
                ),
                borderRadius: BorderRadius.circular(kRadius),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: minimalCard(),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${i + 1}',
                          style: serif(
                            size: 18,
                            color: i < 3 ? kAccent : kInkFaint,
                            weight: i < 3 ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      BookCover(
                        url: novel.cover,
                        title: novel.title,
                        width: 46,
                        height: 64,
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
                              style: sans(size: 11.5, color: kInkSoft),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                if (novel.wordsText.isNotEmpty) novel.wordsText,
                                if (novel.lastUpdate.isNotEmpty)
                                  novel.lastUpdate,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: sans(size: 11, color: kInkFaint),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
