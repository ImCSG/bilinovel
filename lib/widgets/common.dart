import 'package:flutter/material.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../pages/login_page.dart';

/// 书本封面：带纸面占位和加载失败回退。
class BookCover extends StatelessWidget {
  final String url;
  final String? title;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;

  const BookCover({
    super.key,
    required this.url,
    this.title,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius = 3,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = url.trim();
    Widget fallback() => Container(
          color: kPaperDeep,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.menu_book_outlined, color: kInkFaint, size: 26),
              if (title != null) ...[
                const SizedBox(height: 6),
                Text(
                  title!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: serif(size: 11, color: kInkSoft, height: 1.3),
                ),
              ],
            ],
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: resolved.isEmpty
            ? fallback()
            : Image.network(
                resolved,
                width: width,
                height: height,
                fit: fit,
                headers: BilinovelApi.imageHeaders,
                gaplessPlayback: true,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return Container(color: kPaperDeep);
                },
                errorBuilder: (context, error, stack) => fallback(),
              ),
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  final String label;

  const LoadingView({super.key, this.label = '加载中'});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: kInkSoft,
              ),
            ),
            const SizedBox(height: 14),
            Text(label, style: mono(size: 11, color: kInkFaint)),
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const ErrorView({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, color: kInkFaint, size: 30),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: serif(size: 14, color: kInkSoft, height: 1.6),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onRetry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  side: const BorderSide(color: kLine),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                ),
                child: Text('重试', style: mono(size: 12)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 章节/列表底部的“已到底”提示。
class EndMark extends StatelessWidget {
  final String text;

  const EndMark({super.key, this.text = '— 完 —'});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Center(
        child: Text(text, style: mono(size: 11, color: kInkFaint, letterSpacing: 2)),
      ),
    );
  }
}

/// 统一的错误提示条。
void showToast(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message, style: serif(size: 13, color: kPaper)),
        backgroundColor: kInk,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
}

/// 跳转登录页；登录成功返回 true。
Future<bool> openLoginPage(BuildContext context) async {
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const LoginPage()),
  );
  return result == true;
}

/// 遇到 401 时弹出登录引导；返回用户是否已登录。
Future<bool> handleAuthError(BuildContext context, Object error) async {
  if (error is ApiException && error.isAuthError) {
    final ok = await openLoginPage(context);
    return ok;
  }
  return false;
}

/// 统一的页面头部（小号等宽标签 + 大标题），模仿参考 UI 的编辑排版。
class PageHeader extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String? trailing;
  final Widget? action;

  const PageHeader({
    super.key,
    required this.eyebrow,
    required this.title,
    this.trailing,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: mono(size: 10, color: kInkFaint, letterSpacing: 2),
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      title,
                      style: serif(
                        size: 26,
                        weight: FontWeight.w600,
                        letterSpacing: 1.5,
                        height: 1.1,
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text(
                          trailing!,
                          style: mono(size: 10, color: kInkFaint, letterSpacing: 1.2),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// 横向滚动的小说卡片（用于首页 / 排行）。
class NovelTile extends StatelessWidget {
  final Novel novel;
  final double width;
  final VoidCallback? onTap;
  final String? badge;

  const NovelTile({
    super.key,
    required this.novel,
    this.width = 104,
    this.onTap,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                BookCover(
                  url: novel.cover,
                  title: novel.title,
                  width: width,
                  height: width * 1.38,
                ),
                if (badge != null)
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      color: kInk.withOpacity(0.82),
                      child: Text(
                        badge!,
                        style: mono(size: 9, color: kPaper, letterSpacing: 1),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              novel.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: serif(size: 13, weight: FontWeight.w600, height: 1.3),
            ),
            const SizedBox(height: 2),
            Text(
              novel.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: serif(size: 11, color: kInkFaint),
            ),
          ],
        ),
      ),
    );
  }
}
