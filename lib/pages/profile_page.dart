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
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const EmailVerifyPage()));
  }

  Future<void> _changeAvatar() async {
    if (_uploadingAvatar) return;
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
                  Text('更换头像', style: sans(size: 16, weight: FontWeight.w600)),
                  const Spacer(),
                  Text(
                    '1:1 裁剪 · 120px',
                    style: sans(size: 11, color: kInkFaint),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.photo_library_outlined,
                size: 20,
                color: kInkSoft,
              ),
              title: Text('从相册选择', style: sans(size: 14)),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: Icon(
                Icons.photo_camera_outlined,
                size: 20,
                color: kInkSoft,
              ),
              title: Text('拍照', style: sans(size: 14)),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              title: Center(
                child: Text('取消', style: sans(size: 13, color: kInkFaint)),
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
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '我的',
                    style: sans(
                      size: 27,
                      weight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '哔哩轻小说',
                      style: sans(
                        size: 11.5,
                        color: kInkFaint,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _UserCard(
                state: state,
                uploadingAvatar: _uploadingAvatar,
                onAvatarTap: _changeAvatar,
              ),
            ),
            if (state.loggedIn) ...[
              const _SectionLabel(title: '账号'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _AccountCard(state: state, onEmailTap: _openEmailPage),
              ),
            ],
            const _SectionLabel(title: '云同步'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _CloudSyncCard(state: state),
            ),
            const _SectionLabel(title: '阅读偏好'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _appCard(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  children: [
                    _PrefRow(
                      label: '字号',
                      value: '${(state.fontScale * 100).round()}%',
                    ),
                    _PrefDivider(),
                    _PrefRow(
                      label: '行距',
                      value: state.lineHeight.toStringAsFixed(2),
                    ),
                    _PrefDivider(),
                    _PrefRow(label: '背景', value: theme.label),
                    _PrefDivider(),
                    _PrefRow(
                      label: '字体',
                      value: state.useSans ? '无衬线体' : '衬线体',
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '可在阅读页右上角「AA」中随时调整',
                            style: sans(size: 11.5, color: kInkFaint),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const _SectionLabel(title: '外观与交互'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _AppearanceCard(state: state),
            ),
            const _SectionLabel(title: '关于'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _appCard(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _AboutRow(label: '应用', value: '哔哩轻小说阅读器'),
                    _AboutRow(label: '版本', value: '1.6.1'),
                    _AboutRow(label: '数据来源', value: 'api.readpai.com'),
                    _AboutRow(label: '界面参考', value: 'Wenku8_Flutter'),
                    const SizedBox(height: 8),
                    Text(
                      '本应用为第三方阅读工具，仅调用哔哩轻小说（bilinovel.net）官方接口展示内容；'
                      '小说与插图的版权归原作者及站点所有。书架保存在本机，'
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

/// 正式 App 风格的卡片：圆角、细边、轻微层次阴影。
BoxDecoration _appCardDecoration() {
  return BoxDecoration(
    color: kCard,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: kLine, width: 0.8),
    boxShadow: appIsDark
        ? null
        : [
            BoxShadow(
              color: Colors.black.withOpacity(0.035),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
  );
}

Widget _appCard({
  required Widget child,
  EdgeInsetsGeometry? padding,
  Color? color,
}) {
  return Container(
    padding: padding ?? const EdgeInsets.all(16),
    decoration: color == null
        ? _appCardDecoration()
        : _appCardDecoration().copyWith(color: color),
    child: child,
  );
}

class _SectionLabel extends StatelessWidget {
  final String title;

  const _SectionLabel({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      child: Text(
        title,
        style: sans(
          size: 12.5,
          weight: FontWeight.w600,
          color: kInkSoft,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _UserCard extends StatelessWidget {
  final AppState state;
  final bool uploadingAvatar;
  final VoidCallback onAvatarTap;

  const _UserCard({
    required this.state,
    required this.uploadingAvatar,
    required this.onAvatarTap,
  });

  Widget _avatarContent(String avatarChar) {
    final url = state.avatarUrl;
    final fallback = Text(
      avatarChar,
      style: sans(
        size: 21,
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
    return _appCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAvatarTap,
            child: SizedBox(
              width: 62,
              height: 62,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    child: Container(
                      width: 56,
                      height: 56,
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
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: kCard,
                        border: Border.all(color: kLine),
                      ),
                      alignment: Alignment.center,
                      child: uploadingAvatar
                          ? SizedBox(
                              width: 11,
                              height: 11,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.6,
                                color: kInkSoft,
                              ),
                            )
                          : Icon(
                              Icons.photo_camera_outlined,
                              size: 12,
                              color: kInkSoft,
                            ),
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
                  style: sans(size: 18, weight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  state.loggedIn ? '点击头像更换头像 · 书架与进度自动同步' : '登录后可阅读全部书籍并同步书架',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: sans(size: 11.5, color: kInkFaint, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                minimumSize: const Size(0, 38),
              ),
              child: Text('退出', style: sans(size: 12.5)),
            )
          else
            FilledButton(
              onPressed: () async {
                final ok = await openLoginPage(context);
                if (ok && context.mounted) {
                  showToast(context, '登录成功，正在同步云书架');
                }
              },
              style: FilledButton.styleFrom(
                backgroundColor: kInk,
                foregroundColor: kPaper,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 10,
                ),
                minimumSize: const Size(0, 40),
              ),
              child: Text(
                '登录',
                style: sans(size: 13.5, weight: FontWeight.w600, color: kPaper),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final AppState state;
  final VoidCallback onEmailTap;

  const _AccountCard({required this.state, required this.onEmailTap});

  @override
  Widget build(BuildContext context) {
    final email = state.email;
    final verified = state.emailVerified;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onEmailTap,
      child: _appCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: kAccentSoft,
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.mark_email_read_outlined,
                size: 19,
                color: kAccent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('邮箱认证', style: sans(size: 14, weight: FontWeight.w500)),
                  const SizedBox(height: 3),
                  Text(
                    email.isEmpty ? '账号尚未填写邮箱，联系管理员处理后再认证' : email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sans(size: 11.5, color: kInkFaint),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _EmailChip(verified: verified),
            const SizedBox(width: 2),
            Icon(Icons.chevron_right, size: 18, color: kInkFaint),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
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

class _CloudSyncCard extends StatelessWidget {
  final AppState state;

  const _CloudSyncCard({required this.state});

  @override
  Widget build(BuildContext context) {
    if (!state.loggedIn) {
      return _appCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: kPaperDeep,
                borderRadius: BorderRadius.circular(11),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.cloud_queue, size: 19, color: kInkFaint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '云书架未开启',
                    style: sans(size: 14, weight: FontWeight.w500),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '登录后可在上方一键开启，书架与阅读进度会自动同步。',
                    style: sans(size: 11.5, color: kInkFaint, height: 1.5),
                  ),
                ],
              ),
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
      final stage = state.syncStage;
      statusText = stage.isEmpty ? '正在同步云书架…' : '正在同步：$stage';
    } else if (isError) {
      statusText = state.syncError ?? '同步失败，请稍后重试';
    } else if (status == SyncStatus.ok) {
      statusText = '云书架已同步';
    } else {
      statusText = '云书架待同步';
    }
    final detail = timeText.isEmpty ? '尚未同步过' : '上次同步：$timeText';
    return _appCard(
      color: isError ? kDanger.withOpacity(0.06) : null,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isError
                      ? kDanger.withOpacity(0.12)
                      : (status == SyncStatus.ok ? kAccentSoft : kPaperDeep),
                  borderRadius: BorderRadius.circular(11),
                ),
                alignment: Alignment.center,
                child: syncing
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          color: kAccent,
                        ),
                      )
                    : Icon(
                        isError
                            ? Icons.cloud_off_outlined
                            : (status == SyncStatus.ok
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_queue),
                        size: 19,
                        color: isError
                            ? kDanger
                            : (status == SyncStatus.ok ? kAccent : kInkSoft),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      statusText,
                      style: sans(
                        size: 14,
                        weight: FontWeight.w500,
                        color: isError ? kDanger : kInk,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(detail, style: sans(size: 11.5, color: kInkFaint)),
                  ],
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
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  minimumSize: const Size(0, 36),
                ),
                child: Text(
                  syncing ? '同步中' : '立即同步',
                  style: sans(size: 12, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 0.8, color: kLine),
          const SizedBox(height: 10),
          Text(
            '同步账号：${state.uname.isNotEmpty ? state.uname : '已登录'}',
            style: sans(size: 11.5, color: kInkFaint, height: 1.5),
          ),
          const SizedBox(height: 3),
          Text(
            '书架增减与阅读进度会自动上传；离线或失败时不影响本地阅读，恢复后可手动同步。',
            style: sans(size: 11.5, color: kInkFaint, height: 1.6),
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

class _AppearanceCard extends StatelessWidget {
  final AppState state;

  const _AppearanceCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final currentTheme = state.themeSetting;
    final currentFlip = state.tabFlipDirection;
    return _appCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('主题外观', style: sans(size: 13.5, weight: FontWeight.w500)),
          const SizedBox(height: 10),
          _Segmented<AppThemeSetting>(
            values: AppThemeSetting.values,
            selected: currentTheme,
            labelOf: (v) => v.label,
            onChanged: (v) => state.setThemeSetting(v),
          ),
          const SizedBox(height: 8),
          Text(
            '深色模式会对整个应用（发现、书架、排行、详情、阅读器界面、我的）生效。',
            style: sans(size: 11.5, color: kInkFaint, height: 1.5),
          ),
          const SizedBox(height: 14),
          Container(height: 0.8, color: kLine),
          const SizedBox(height: 14),
          Text('底栏翻页动画', style: sans(size: 13.5, weight: FontWeight.w500)),
          const SizedBox(height: 10),
          _Segmented<TabFlipDirection>(
            values: TabFlipDirection.values,
            selected: currentFlip,
            labelOf: (v) => v.label,
            onChanged: (v) => state.setTabFlipDirection(v),
          ),
          const SizedBox(height: 8),
          Text(
            currentFlip.description,
            style: sans(size: 11.5, color: kInkFaint, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _Segmented<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  const _Segmented({
    required this.values,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: kPaperDeep,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final value in values)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == value ? kCard : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: selected == value ? kLine : Colors.transparent,
                      width: 0.8,
                    ),
                    boxShadow: selected == value && !appIsDark
                        ? [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    labelOf(value),
                    style: sans(
                      size: 12.5,
                      color: selected == value ? kInk : kInkSoft,
                      weight: selected == value
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PrefDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(height: 0.8, color: kLine);
  }
}

class _PrefRow extends StatelessWidget {
  final String label;
  final String value;

  const _PrefRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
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
            width: 72,
            child: Text(label, style: sans(size: 12, color: kInkFaint)),
          ),
          Expanded(
            child: Text(value, style: sans(size: 12.5, color: kInkSoft)),
          ),
        ],
      ),
    );
  }
}
