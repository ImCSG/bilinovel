import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../store.dart';
import '../theme.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _unameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _unameCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final uname = _unameCtrl.text.trim();
    final pass = _passCtrl.text;
    if (uname.isEmpty || pass.isEmpty) {
      setState(() => _error = '请输入账号和密码');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = AppScope.of(context, listen: false);
    try {
      await state.login(uname, pass);
      // 登录成功后立即在后台拉取/合并云书架并上传本地书架与进度
      unawaited(state.syncCloud());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '登录失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kPaper,
      body: PaperBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 4, 16, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      icon: Icon(Icons.arrow_back, color: kInk, size: 20),
                    ),
                    const Spacer(),
                    Text(
                      '账号登录',
                      style: sans(size: 12.5, color: kInkFaint),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '登录文库账号',
                        style: serif(
                          size: 28,
                          weight: FontWeight.w600,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '使用哔哩轻小说（bilinovel.net）站点账号登录。'
                        '登录后即可阅读全部书籍、搜索与查看排行；书架与阅读记录会保存在本机，'
                        '并自动同步到你的文库云书架。',
                        style: sans(size: 13, height: 1.75, color: kInkSoft),
                      ),
                      const SizedBox(height: 32),
                      _label('账号'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _unameCtrl,
                        enabled: !_busy,
                        textInputAction: TextInputAction.next,
                        style: sans(size: 15),
                        decoration: _inputDecoration('邮箱 / 用户名'),
                      ),
                      const SizedBox(height: 18),
                      _label('密码'),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _passCtrl,
                        enabled: !_busy,
                        obscureText: _obscure,
                        onSubmitted: (_) => _submit(),
                        style: sans(size: 15),
                        decoration: _inputDecoration('密码').copyWith(
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 18,
                              color: kInkFaint,
                            ),
                          ),
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: kDanger.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(kRadiusSmall),
                            border: Border.all(
                              color: kDanger.withOpacity(0.28),
                            ),
                          ),
                          child: Text(
                            _error!,
                            style: sans(size: 12.5, color: kDanger, height: 1.5),
                          ),
                        ),
                      ],
                      const SizedBox(height: 28),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: _busy ? null : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: kAccent,
                            foregroundColor: kOnAccent,
                            disabledBackgroundColor: kSurfaceHigh,
                            disabledForegroundColor: kInkFaint,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(kRadius),
                            ),
                          ),
                          child: _busy
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: kOnAccent,
                                  ),
                                )
                              : Text(
                                  '登录',
                                  style: sans(
                                    size: 15,
                                    weight: FontWeight.w600,
                                    color: kOnAccent,
                                    letterSpacing: 2,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.lock_outline,
                              size: 13,
                              color: kInkFaint,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '密码仅用于向官方接口换取登录凭证，不会上传到其他服务器。',
                              style: sans(
                                size: 11.5,
                                color: kInkFaint,
                                height: 1.6,
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _label(String text) => Text(
        text,
        style: sans(size: 12.5, weight: FontWeight.w500, color: kInkSoft),
      );

  InputDecoration _inputDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: sans(size: 14, color: kInkFaint),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: kLine),
        ),
      );
}
