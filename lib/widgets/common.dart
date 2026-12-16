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
              Icon(Icons.menu_book_outlined, color: kInkFaint, size: 26),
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
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: kInkSoft,
              ),
            ),
            const SizedBox(height: 14),
            Text(label, style: sans(size: 12.5, color: kInkFaint, letterSpacing: 0.3)),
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
            Icon(Icons.cloud_off_outlined, color: kInkFaint, size: 30),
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
                  side: BorderSide(color: kLine),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                ),
                child: Text('重试', style: sans(size: 13, color: kInk, weight: FontWeight.w500)),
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
        child: Text(text, style: sans(size: 12, color: kInkFaint, letterSpacing: 1.2)),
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
        content: Text(message, style: sans(size: 13.5, color: kPaper)),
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
                if (eyebrow.isNotEmpty) ...[
                  Text(
                    eyebrow,
                    style: sans(
                      size: 11,
                      color: kInkFaint,
                      letterSpacing: 0.6,
                      weight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      title,
                      style: serif(
                        size: 25,
                        weight: FontWeight.w600,
                        letterSpacing: 0.8,
                        height: 1.15,
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          trailing!,
                          style: sans(size: 11.5, color: kInkFaint),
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
                  radius: 8,
                ),
                if (badge != null)
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: kInk.withOpacity(0.86),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badge!,
                        style: sans(size: 9.5, color: kPaper, letterSpacing: 0.4),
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
              style: sans(size: 13, weight: FontWeight.w500, height: 1.3),
            ),
            const SizedBox(height: 2),
            Text(
              novel.author,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sans(size: 11, color: kInkFaint),
            ),
          ],
        ),
      ),
    );
  }
}
