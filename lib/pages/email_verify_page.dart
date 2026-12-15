import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// 邮箱认证：发送 6 位验证码 → 确认 → 显示认证状态。
/// 接口与文案对齐官方客户端（user/email-verification/code/send|confirm）。
class EmailVerifyPage extends StatefulWidget {
  const EmailVerifyPage({super.key});

  @override
  State<EmailVerifyPage> createState() => _EmailVerifyPageState();
}

class _EmailVerifyPageState extends State<EmailVerifyPage> {
  final TextEditingController _codeCtrl = TextEditingController();
  final FocusNode _codeFocus = FocusNode();

  Timer? _timer;
  int _countdown = 0;
  bool _sending = false;
  bool _confirming = false;
  bool _verified = false;
  bool _codeSent = false;

  @override
  void initState() {
    super.initState();
    _verified = AppScope.of(context, listen: false).emailVerified;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeCtrl.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    final start = seconds.clamp(30, 300).toInt();
    setState(() => _countdown = start);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _countdown--;
        if (_countdown <= 0) {
          _countdown = 0;
          timer.cancel();
        }
      });
    });
  }

  Future<void> _sendCode() async {
    if (_sending || _countdown > 0) return;
    final state = AppScope.of(context, listen: false);
    setState(() => _sending = true);
    try {
      final resend = await state.api.sendEmailVerificationCode();
      if (!mounted) return;
      setState(() => _codeSent = true);
      _startCountdown(resend);
      _codeFocus.requestFocus();
      showToast(context, '验证码已发送至 ${state.email}');
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message);
    } catch (_) {
      if (!mounted) return;
      showToast(context, '验证码发送失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirm() async {
    if (_confirming) return;
    final code = _codeCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      showToast(context, '请输入 6 位数字验证码');
      return;
    }
    final state = AppScope.of(context, listen: false);
    setState(() => _confirming = true);
    try {
      await state.api.confirmEmailVerificationCode(code);
      await state.refreshUserInfo();
      if (!mounted) return;
      _timer?.cancel();
      setState(() {
        _countdown = 0;
        _verified = true;
      });
      showToast(context, '邮箱认证成功');
    } on ApiException catch (e) {
      if (!mounted) return;
      showToast(context, e.message);
    } catch (_) {
      if (!mounted) return;
      showToast(context, '认证失败，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final verified = _verified || state.emailVerified;
    final email = state.email;

    return Scaffold(
      backgroundColor: kPaper,
      body: PaperBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(),
                      const SizedBox(height: 20),
                      if (email.isNotEmpty)
                        _buildMailCard(email: email, verified: verified),
                      if (email.isNotEmpty) const SizedBox(height: 14),
                      if (!state.loggedIn)
                        _buildGuestCard()
                      else if (verified)
                        _buildSuccessCard()
                      else if (email.isEmpty)
                        _buildEmptyCard()
                      else
                        _buildFormCard(email),
                      const SizedBox(height: 18),
                      _buildFootnote(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 18, 2),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, size: 18),
            color: kInkSoft,
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              '账号 / 邮箱认证',
              style: mono(size: 10, color: kInkFaint, letterSpacing: 2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('ACCOUNT / EMAIL',
            style: mono(size: 10, color: kInkFaint, letterSpacing: 2.4)),
        const SizedBox(height: 6),
        Text('邮箱认证',
            style: serif(size: 28, weight: FontWeight.w700, height: 1.1)),
      ],
    );
  }

  Widget _buildMailCard({required String email, required bool verified}) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('绑定邮箱',
              style: mono(size: 9, color: kInkFaint, letterSpacing: 2.2)),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.alternate_email, size: 15, color: kInkSoft),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: serif(size: 15, weight: FontWeight.w500),
                ),
              ),
              const SizedBox(width: 8),
              _StatusChip(verified: verified),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard(String email) {
    final ready = _codeCtrl.text.trim().length == 6;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('验证邮箱', style: serif(size: 17, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            '向 $email 发送 6 位验证码，收到后填入下方。',
            style: serif(size: 12, color: kInkSoft, height: 1.65),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _codeCtrl,
            focusNode: _codeFocus,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            style: const TextStyle(
              fontFamily: kMono,
              fontSize: 22,
              letterSpacing: 8,
              fontWeight: FontWeight.w600,
              color: kInk,
            ),
            decoration: const InputDecoration(
              hintText: '······',
              counterText: '',
              hintStyle: TextStyle(
                fontFamily: kMono,
                fontSize: 22,
                letterSpacing: 8,
                color: kInkFaint,
              ),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _confirm(),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _secondaryButton(
                  label: _countdown > 0
                      ? '重新发送 ${_countdown}s'
                      : (_codeSent ? '重新发送' : '发送验证码'),
                  onTap: (_sending || _countdown > 0) ? null : _sendCode,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _primaryButton(
                  label: _confirming ? '认证中…' : '确认认证',
                  onTap: (ready && !_confirming) ? _confirm : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '验证码 10 分钟内有效，请勿转给他人。',
            style: mono(size: 9, color: kInkFaint, letterSpacing: 1.2),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: kAccentSoft,
              border: Border.all(color: kLine),
            ),
            child: const Icon(Icons.mark_email_read_outlined,
                size: 25, color: kAccent),
          ),
          const SizedBox(height: 14),
          Text('Email 验证成功！',
              style: serif(size: 19, weight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            '恭喜您，Email 验证成功，在个人信息页面可以查看您的 Email 验证状态！',
            textAlign: TextAlign.center,
            style: serif(size: 12.5, color: kInkSoft, height: 1.75),
          ),
          const SizedBox(height: 18),
          _primaryButton(
            label: '返回个人信息',
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: kInkFaint),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '账号尚未填写邮箱，请联系管理员处理后再进行认证。',
              style: serif(size: 13, color: kInkSoft, height: 1.7),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: kCard,
        border: Border.all(color: kLine),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('请先登录账号', style: serif(size: 15, weight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('登录后才能发送验证码并完成邮箱认证。',
              style: serif(size: 12, color: kInkSoft, height: 1.6)),
          const SizedBox(height: 14),
          _primaryButton(
            label: '去登录',
            onTap: () async {
              final ok = await openLoginPage(context);
              if (!context.mounted) return;
              if (ok) {
                setState(() {});
                await AppScope.of(context, listen: false).refreshUserInfo();
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFootnote() {
    return Text(
      '邮箱认证由哔哩轻小说站点提供，阅读器只代为发送与确认验证码。',
      style: serif(size: 11, color: kInkFaint, height: 1.7),
    );
  }

  Widget _primaryButton({required String label, VoidCallback? onTap}) {
    final enabled = onTap != null;
    return SizedBox(
      height: 44,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: kInk,
          foregroundColor: kPaper,
          disabledBackgroundColor: kPaperDeep,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Text(
          label,
          style: serif(
            size: 14.5,
            weight: FontWeight.w600,
            color: enabled ? kPaper : kInkFaint,
          ),
        ),
      ),
    );
  }

  Widget _secondaryButton({required String label, VoidCallback? onTap}) {
    final enabled = onTap != null;
    return SizedBox(
      height: 44,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: kInk,
          side: BorderSide(color: enabled ? kInkSoft : kLine),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: EdgeInsets.zero,
        ),
        child: Text(
          label,
          style: serif(
            size: 13.5,
            weight: FontWeight.w500,
            color: enabled ? kInk : kInkFaint,
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.verified});

  final bool verified;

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
        style: mono(
          size: 9,
          color: verified ? kAccent : kInkSoft,
          letterSpacing: 1,
        ),
      ),
    );
  }
}
