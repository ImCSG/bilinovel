import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_page.dart';

class ShelfPage extends StatelessWidget {
  final VoidCallback? onExplore;

  const ShelfPage({super.key, this.onExplore});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final books = state.shelf;
    return SafeArea(
      bottom: false,
      child: PaperBackdrop(
        child: Column(
          children: [
            PageHeader(
              eyebrow: 'BOOKSHELF / LOCAL',
              title: '我的书架',
              trailing: '${books.length} 本',
            ),
            Expanded(
              child: books.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_stories_outlined,
                            size: 36,
                            color: kInkFaint,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            '书架还是空的',
                            style: serif(
                              size: 15,
                              color: kInkSoft,
                              weight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '在书籍详情页点击「加书架」即可收藏',
                            style: serif(size: 12, color: kInkFaint),
                          ),
                          if (onExplore != null) ...[
                            const SizedBox(height: 18),
                            OutlinedButton(
                              onPressed: onExplore,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: kInk,
                                side: const BorderSide(color: kLine),
                                shape: const StadiumBorder(),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 10,
                                ),
                              ),
                              child: Text('去发现好书', style: serif(size: 13)),
                            ),
                          ],
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                      itemCount: books.length,
                      itemBuilder: (context, i) {
                        final novel = books[i];
                        return _ShelfItem(
                          novel: novel,
                          progressText: _progressText(state.getProgress(novel.id)),
                          onOpen: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DetailPage(
                                articleId: novel.id,
                                preview: novel,
                              ),
                            ),
                          ),
                          onRemove: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                backgroundColor: kCard,
                                title: Text(
                                  '移出书架',
                                  style: serif(
                                    size: 16,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                                content: Text(
                                  '确定将《${novel.title}》移出书架吗？阅读进度会保留。',
                                  style: serif(size: 13, color: kInkSoft, height: 1.6),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(false),
                                    child: Text(
                                      '取消',
                                      style: serif(size: 13, color: kInkSoft),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(true),
                                    child: Text(
                                      '移出',
                                      style: serif(
                                        size: 13,
                                        color: kDanger,
                                        weight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await state.removeFromShelf(novel.id);
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  String _progressText(ReadingProgress? p) {
    if (p == null) return '尚未开始阅读';
    final title = p.chapterTitle.isEmpty ? '第 ${p.chapterIndex + 1} 章' : p.chapterTitle;
    return '读到 第 ${p.chapterIndex + 1} 章 · $title';
  }
}

class _ShelfItem extends StatelessWidget {
  final Novel novel;
  final String progressText;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  const _ShelfItem({
    required this.novel,
    required this.progressText,
    required this.onOpen,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        onTap: onOpen,
        onLongPress: onRemove,
        borderRadius: BorderRadius.circular(4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCover(
              url: novel.cover,
              title: novel.title,
              width: 62,
              height: 86,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            novel.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: serif(
                              size: 16,
                              weight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: onRemove,
                          behavior: HitTestBehavior.opaque,
                          child: const Padding(
                            padding: EdgeInsets.only(left: 8, bottom: 6),
                            child: Icon(
                              Icons.more_horiz,
                              size: 18,
                              color: kInkFaint,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${novel.author} · ${novel.statusText}',
                      style: serif(size: 11.5, color: kInkSoft),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: kPaperDeep.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.bookmark_border,
                            size: 12,
                            color: kInkFaint,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              progressText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: serif(size: 11, color: kInkSoft),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
