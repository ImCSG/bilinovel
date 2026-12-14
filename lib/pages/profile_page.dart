import 'package:flutter/material.dart';

import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = state.readerTheme;
    return SafeArea(
      bottom: false,
      child: PaperBackdrop(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const PageHeader(
              eyebrow: 'PROFILE / LOCAL',
              title: '我的',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _UserCard(state: state),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      value: '${state.shelf.length}',
                      label: '书架藏书',
                      unit: '本',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      value: '${state.progressCount}',
                      label: '阅读记录',
                      unit: '本',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const _SectionLabel(eyebrow: 'CLOUD', title: '云同步'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _CloudSyncCard(state: state),
            ),
            const SizedBox(height: 24),
            const _SectionLabel(eyebrow: 'READING', title: '阅读偏好'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: kCard.withOpacity(0.65),
                  border: Border.all(color: kLine),
                ),
                child: Column(
                  children: [
                    _PrefRow(
                      label: '字号',
                      value: '${(state.fontScale * 100).round()}%',
                    ),
                    _PrefRow(
                      label: '行距',
                      value: state.lineHeight.toStringAsFixed(2),
                    ),
                    _PrefRow(label: '背景', value: theme.label),
                    _PrefRow(
                      label: '字体',
                      value: state.useSans ? '无衬线体' : '衬线体',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '在阅读页右上角「AA」中随时调整',
                              style: serif(size: 11, color: kInkFaint),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const _SectionLabel(eyebrow: 'ABOUT', title: '关于'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: kCard.withOpacity(0.65),
                  border: Border.all(color: kLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AboutRow(label: '应用', value: '哔哩轻小说阅读器'),
                    _AboutRow(label: '版本', value: '1.0.0'),
                    _AboutRow(label: '数据来源', value: 'api.readpai.com'),
                    _AboutRow(label: '界面参考', value: 'Wenku8_Flutter'),
                    const SizedBox(height: 10),
                    Text(
                      '本应用为第三方阅读工具，仅调用哔哩轻小说（bilinovel.net）官方接口展示内容；'
                      '小说与插图的版权归原作者及站点所有。书架与阅读记录保存在本机，'
                      '登录后同时同步到文库云书架。',
                      style: serif(size: 11.5, color: kInkFaint, height: 1.7),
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

class _UserCard extends StatelessWidget {
  final AppState state;

  const _UserCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final info = state.userInfo;
    final nickname = info != null
        ? (info['nickname'] ??
                info['nikename'] ??
                info['uname'] ??
                info['username'] ??
                info['email'])
            ?.toString()
        : null;
    final display = (nickname != null && nickname.trim().isNotEmpty)
        ? nickname.trim()
        : (state.uname.isNotEmpty ? state.uname : '已登录');
    final avatarChar = display.isNotEmpty ? display.characters.first : '读';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: kCard.withOpacity(0.75),
        border: Border.all(color: kLine),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: state.loggedIn ? kInk : kPaperDeep,
              border: Border.all(color: kLine),
            ),
            child: Text(
              avatarChar,
              style: serif(
                size: 20,
                weight: FontWeight.w600,
                color: state.loggedIn ? kPaper : kInkSoft,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.loggedIn ? display : '未登录',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: serif(size: 17, weight: FontWeight.w600),
                ),
                const SizedBox(height: 5),
                Text(
                  state.loggedIn
                      ? '已登录文库账号 · 书架与阅读记录自动同步到云书架'
                      : '登录后可阅读全部书籍、搜索与查看个人书架',
                  style: serif(size: 11.5, color: kInkFaint, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (state.loggedIn)
            OutlinedButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: kCard,
                    title: Text(
                      '退出登录',
                      style: serif(size: 16, weight: FontWeight.w600),
                    ),
                    content: Text(
                      '退出后需要重新登录才能阅读需要账号的书籍，本地书架与阅读进度不会丢失。',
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
                          '退出',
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
                  await state.logout();
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: kInkSoft,
                side: const BorderSide(color: kLine),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: Text('退出', style: serif(size: 12)),
            )
          else
            ElevatedButton(
              onPressed: () async {
                final ok = await openLoginPage(context);
                if (ok && context.mounted) {
                  showToast(context, '登录成功，正在同步云书架');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: kInk,
                foregroundColor: kPaper,
                elevation: 0,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
              ),
              child: Text(
                '登录',
                style: serif(size: 13, weight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String value;
  final String label;
  final String unit;

  const _StatCard({
    required this.value,
    required this.label,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: BoxDecoration(
        color: kCard.withOpacity(0.65),
        border: Border.all(color: kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: serif(
                  size: 24,
                  weight: FontWeight.w600,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: serif(size: 11, color: kInkFaint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: mono(size: 9, color: kInkFaint, letterSpacing: 1.2),
          ),
        ],
      ),
    );
  }
}

class _CloudSyncCard extends StatelessWidget {
  final AppState state;

  const _CloudSyncCard({required this.state});

  @override
  Widget build(BuildContext context) {
    if (!state.loggedIn) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: kCard.withOpacity(0.65),
          border: Border.all(color: kLine),
        ),
        child: Row(
          children: [
            const Icon(Icons.cloud_queue, size: 20, color: kInkFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '未登录。登录后可把书架与阅读记录同步到文库云书架。',
                style: serif(size: 12, color: kInkSoft, height: 1.6),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                final ok = await openLoginPage(context);
                if (!context.mounted) return;
                if (ok) showToast(context, '登录成功，正在同步云书架');
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: kInk,
                side: const BorderSide(color: kLine),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              child: Text('去登录', style: serif(size: 12)),
            ),
          ],
        ),
      );
    }
    final status = state.syncStatus;
    final syncing = status == SyncStatus.syncing;
    final isError = status == SyncStatus.error;
    final timeText = _formatSyncTime(state.lastSyncAt);
    String statusText;
    if (syncing) {
      statusText = '正在同步云书架…';
    } else if (isError) {
      statusText = state.syncError ?? '同步失败，请稍后重试';
    } else if (status == SyncStatus.ok) {
      statusText = '云书架已同步';
    } else {
      statusText = '云书架待同步';
    }
    final detail = timeText.isEmpty ? '尚未同步过' : '上次同步：$timeText';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kCard.withOpacity(0.65),
        border: Border.all(color: isError ? kDanger.withOpacity(0.4) : kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (syncing)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: kInkSoft,
                  ),
                )
              else
                Icon(
                  isError
                      ? Icons.cloud_off_outlined
                      : (status == SyncStatus.ok
                          ? Icons.cloud_done_outlined
                          : Icons.cloud_queue),
                  size: 18,
                  color: isError ? kDanger : kInkSoft,
                ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  statusText,
                  style: serif(
                    size: 13,
                    weight: FontWeight.w500,
                    color: isError ? kDanger : kInk,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: syncing
                    ? null
                    : () async {
                        final ok = await state.syncNow();
                        if (!context.mounted) return;
                        showToast(
                          context,
                          ok ? '云同步完成' : (state.syncError ?? '同步失败'),
                        );
                      },
                style: OutlinedButton.styleFrom(
                  foregroundColor: kInk,
                  disabledForegroundColor: kInkFaint,
                  side: const BorderSide(color: kLine),
                  shape: const StadiumBorder(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                child: Text(
                  syncing ? '同步中' : '立即同步',
                  style: serif(size: 12, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '同步账号：${state.uname.isNotEmpty ? state.uname : '已登录'} · $detail',
            style: serif(size: 11, color: kInkFaint, height: 1.5),
          ),
          const SizedBox(height: 4),
          Text(
            '书架增减与阅读进度会自动上传；离线或失败时不影响本地阅读，恢复后可手动同步。',
            style: serif(size: 11, color: kInkFaint, height: 1.6),
          ),
        ],
      ),
    );
  }
}

String _formatSyncTime(DateTime? t) {
  if (t == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  final now = DateTime.now();
  final sameDay =
      t.year == now.year && t.month == now.month && t.day == now.day;
  if (sameDay) return '今天 ${two(t.hour)}:${two(t.minute)}';
  return '${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

class _SectionLabel extends StatelessWidget {
  final String eyebrow;
  final String title;

  const _SectionLabel({required this.eyebrow, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            title,
            style: serif(size: 17, weight: FontWeight.w600, letterSpacing: 1),
          ),
          const SizedBox(width: 10),
          Text(
            eyebrow,
            style: mono(size: 8.5, color: kInkFaint, letterSpacing: 1.6),
          ),
          const Spacer(),
          Container(width: 22, height: 1, color: kInkFaint),
        ],
      ),
    );
  }
}

class _PrefRow extends StatelessWidget {
  final String label;
  final String value;

  const _PrefRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Text(label, style: serif(size: 13, color: kInkSoft)),
          const Spacer(),
          Text(
            value,
            style: serif(size: 13, weight: FontWeight.w500, color: kInk),
          ),
        ],
      ),
    );
  }
}

class _AboutRow extends StatelessWidget {
  final String label;
  final String value;

  const _AboutRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 68,
            child: Text(
              label,
              style: mono(size: 9.5, color: kInkFaint, letterSpacing: 0.8),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: serif(size: 12.5, color: kInkSoft),
            ),
          ),
        ],
      ),
    );
  }
}
