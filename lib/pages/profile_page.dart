import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'avatar_crop_page.dart';
import 'email_verify_page.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _uploadingAvatar = false;

  Future<void> _ensureLogin() async {
    final state = AppScope.of(context, listen: false);
    if (state.loggedIn) return;
    final ok = await openLoginPage(context);
    if (!mounted) return;
    if (ok) await state.refreshUserInfo();
  }

  Future<void> _openEmailPage() async {
    await _ensureLogin();
    if (!mounted) return;
    final state = AppScope.of(context, listen: false);
    if (!state.loggedIn) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EmailVerifyPage()),
    );
  }

  Future<void> _changeAvatar() async {
    await _ensureLogin();
    if (!mounted) return;
    final state = AppScope.of(context, listen: false);
    if (!state.loggedIn) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: kCard,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Row(
                children: [
                  Text('更换头像',
                      style: sans(size: 16, weight: FontWeight.w600)),
                  const Spacer(),
                  Text('1:1 裁剪 · 120px',
                      style: sans(size: 11, color: kInkFaint)),
                ],
              ),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_outlined,
                  size: 20, color: kInkSoft),
              title: Text('从相册选择', style: sans(size: 14)),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: Icon(Icons.photo_camera_outlined,
                  size: 20, color: kInkSoft),
              title: Text('拍照', style: sans(size: 14)),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              title: Center(
                child: Text('取消',
                    style: sans(size: 13, color: kInkFaint)),
              ),
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    await _pickAndUpload(source);
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
      );
    } catch (_) {
      if (!mounted) return;
      showToast(context, '无法打开相册或相机，请检查权限');
      return;
    }
    if (file == null || !mounted) return;

    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      if (!mounted) return;
      showToast(context, '读取图片失败，请换一张');
      return;
    }
    if (!mounted) return;

    img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      showToast(context, '图片解码失败，请换一张');
      return;
    }
    final upright = img.bakeOrientation(decoded);

    final cropped = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (_) => AvatarCropPage(
          previewBytes: Uint8List.fromList(img.encodeJpg(upright, quality: 82)),
          source: upright,
        ),
      ),
    );
    if (cropped == null || cropped.isEmpty || !mounted) return;
    await _uploadAvatar(cropped);
  }

  Future<void> _uploadAvatar(Uint8List bytes) async {
    final state = AppScope.of(context, listen: false);
    setState(() => _uploadingAvatar = true);
    try {
      await state.api.uploadAvatar(bytes);
      await state.refreshUserInfo();
      state.bumpAvatarCache();
      if (!mounted) return;
      showToast(context, '头像已更新，其他设备稍后自动同步');
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message);
    } catch (_) {
      if (!mounted) return;
      showToast(context, '头像上传失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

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
              eyebrow: '',
              title: '我的',
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _UserCard(
                state: state,
                onAvatarTap: _changeAvatar,
              ),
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
            if (state.loggedIn) ...[
              const SizedBox(height: 24),
              const _SectionLabel(title: '账号'),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _AccountCard(
                  state: state,
                  uploadingAvatar: _uploadingAvatar,
                  onEmailTap: _openEmailPage,
                  onAvatarTap: _changeAvatar,
                ),
              ),
            ],
            const SizedBox(height: 24),
            const _SectionLabel(title: '云同步'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _CloudSyncCard(state: state),
            ),
            const SizedBox(height: 24),
            const _SectionLabel(title: '阅读偏好'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                decoration: minimalCard(),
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
                              style: sans(size: 11, color: kInkFaint),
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
            const _SectionLabel(title: '外观'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: _AppearanceCard(state: state),
            ),
            const SizedBox(height: 24),
            const _SectionLabel(title: '关于'),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: minimalCard(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AboutRow(label: '应用', value: '哔哩轻小说阅读器'),
                    _AboutRow(label: '版本', value: '1.4.0'),
                    _AboutRow(label: '数据来源', value: 'api.readpai.com'),
                    _AboutRow(label: '界面参考', value: 'Wenku8_Flutter'),
                    const SizedBox(height: 10),
                    Text(
                      '本应用为第三方阅读工具，仅调用哔哩轻小说（bilinovel.net）官方接口展示内容；'
                      '小说与插图的版权归原作者及站点所有。书架与阅读记录保存在本机，'
                      '登录后同时同步到文库云书架。',
                      style: sans(size: 11.5, color: kInkFaint, height: 1.7),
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
  final VoidCallback onAvatarTap;

  const _UserCard({required this.state, required this.onAvatarTap});

  Widget _avatarContent(String avatarChar) {
    final url = state.avatarUrl;
    final fallback = Text(
      avatarChar,
      style: sans(
        size: 20,
        weight: FontWeight.w600,
        color: state.loggedIn ? kPaper : kInkSoft,
      ),
    );
    if (url == null) return fallback;
    return Image.network(
      url,
      headers: BilinovelApi.avatarHeaders,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => fallback,
    );
  }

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
      decoration: minimalCard(),
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAvatarTap,
            child: SizedBox(
              width: 60,
              height: 60,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      width: 54,
                      height: 54,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: kLine),
                      ),
                      child: ClipOval(
                        child: Container(
                          color: state.loggedIn ? kInk : kPaperDeep,
                          alignment: Alignment.center,
                          child: _avatarContent(avatarChar),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 19,
                      height: 19,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kCard,
                        border: Border.all(color: kLine),
                      ),
                      child: Icon(Icons.photo_camera_outlined,
                          size: 10, color: kInkSoft),
                    ),
                  ),
                ],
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
                  style: sans(size: 17, weight: FontWeight.w600),
                ),
                const SizedBox(height: 5),
                Text(
                  state.loggedIn
                      ? '已登录文库账号 · 书架与阅读记录自动同步到云书架'
                      : '登录后可阅读全部书籍、搜索与查看个人书架',
                  style: sans(size: 11.5, color: kInkFaint, height: 1.5),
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
                      style: sans(size: 16, weight: FontWeight.w600),
                    ),
                    content: Text(
                      '退出后需要重新登录才能阅读需要账号的书籍，本地书架与阅读进度不会丢失。',
                      style: sans(size: 13, color: kInkSoft, height: 1.6),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(false),
                        child: Text(
                          '取消',
                          style: sans(size: 13, color: kInkSoft),
                        ),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: Text(
                          '退出',
                          style: sans(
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
                side: BorderSide(color: kLine),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
              ),
              child: Text('退出', style: sans(size: 12)),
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
                style: sans(size: 13, weight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final AppState state;
  final bool uploadingAvatar;
  final VoidCallback onEmailTap;
  final VoidCallback onAvatarTap;

  const _AccountCard({
    required this.state,
    required this.uploadingAvatar,
    required this.onEmailTap,
    required this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    final email = state.email;
    final verified = state.emailVerified;
    return Container(
      decoration: minimalCard(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _AccountRow(
            icon: Icons.mark_email_read_outlined,
            title: '邮箱认证',
            subtitle: email.isEmpty ? '账号尚未填写邮箱' : email,
            trailing: _EmailChip(verified: verified),
            onTap: onEmailTap,
          ),
          Container(
            height: 1,
            color: kLine,
            margin: const EdgeInsets.only(left: 42),
          ),
          _AccountRow(
            icon: Icons.photo_camera_outlined,
            title: '更换头像',
            subtitle: '上传后在其他设备也会同步显示',
            trailing: uploadingAvatar
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: kInkSoft,
                    ),
                  )
                : Icon(Icons.chevron_right,
                    size: 18, color: kInkFaint),
            onTap: uploadingAvatar ? null : onAvatarTap,
          ),
        ],
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  const _AccountRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 18, color: kInkSoft),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: sans(size: 13.5, weight: FontWeight.w500)),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(size: 11, color: kInkFaint),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _EmailChip extends StatelessWidget {
  final bool verified;

  const _EmailChip({required this.verified});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: verified ? kAccentSoft : kPaperDeep,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: kLine),
      ),
      child: Text(
        verified ? '已认证' : '未认证',
        style: sans(
          size: 10.5,
          color: verified ? kAccent : kInkSoft,
          weight: FontWeight.w500,
        ),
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
      decoration: minimalCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: sans(
                  size: 24,
                  weight: FontWeight.w600,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: sans(size: 11, color: kInkFaint),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: sans(size: 11, color: kInkFaint),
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
        decoration: minimalCard(),
        child: Row(
          children: [
            Icon(Icons.cloud_queue, size: 20, color: kInkFaint),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '未登录。登录后可把书架与阅读记录同步到文库云书架。',
                style: sans(size: 12, color: kInkSoft, height: 1.6),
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
                side: BorderSide(color: kLine),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              child: Text('去登录', style: sans(size: 12)),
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
      decoration: minimalCard(
        color: isError ? kDanger.withOpacity(0.08) : kCard,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (syncing)
                SizedBox(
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
                  style: sans(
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
                  side: BorderSide(color: kLine),
                  shape: const StadiumBorder(),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                child: Text(
                  syncing ? '同步中' : '立即同步',
                  style: sans(size: 12, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '同步账号：${state.uname.isNotEmpty ? state.uname : '已登录'} · $detail',
            style: sans(size: 11, color: kInkFaint, height: 1.5),
          ),
          const SizedBox(height: 4),
          Text(
            '书架增减与阅读进度会自动上传；离线或失败时不影响本地阅读，恢复后可手动同步。',
            style: sans(size: 11, color: kInkFaint, height: 1.6),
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
  final String title;

  const _SectionLabel({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Text(
        title,
        style: serif(size: 17, weight: FontWeight.w600, letterSpacing: 0.5),
      ),
    );
  }
}

class _AppearanceCard extends StatelessWidget {
  final AppState state;

  const _AppearanceCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final current = state.themeSetting;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: minimalCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '主题外观',
            style: sans(size: 13, color: kInkSoft),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final setting in AppThemeSetting.values) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () => state.setThemeSetting(setting),
                    behavior: HitTestBehavior.opaque,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: current == setting ? kInk : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: current == setting ? kInk : kLine,
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        setting.label,
                        style: sans(
                          size: 12.5,
                          color: current == setting ? kPaper : kInkSoft,
                          weight: current == setting
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                ),
                if (setting != AppThemeSetting.values.last)
                  const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '深色模式会对整个应用（发现、书架、排行、详情、阅读器界面、我的）生效。',
            style: sans(size: 11, color: kInkFaint, height: 1.5),
          ),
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
          Text(label, style: sans(size: 13.5, color: kInkSoft)),
          const Spacer(),
          Text(
            value,
            style: sans(size: 13.5, weight: FontWeight.w500, color: kInk),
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
              style: sans(size: 12, color: kInkFaint),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: sans(size: 12.5, color: kInkSoft),
            ),
          ),
        ],
      ),
    );
  }
}
