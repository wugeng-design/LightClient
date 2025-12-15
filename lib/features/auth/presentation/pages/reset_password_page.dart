import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_localizations.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../providers/auth_provider.dart';
import '../widgets/password_field.dart';
import '../widgets/reset_password_widgets.dart';

/// 重置密码页面
///
/// 基于 Figma 设计稿 (973:14781)
/// 单页面布局：邮箱 + 验证码 + 新密码
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _verificationCodeController = TextEditingController();
  final _newPasswordController = TextEditingController();

  bool _isSendingCode = false;
  bool _isResetting = false;

  // Countdown
  Timer? _countdownTimer;
  int _countdownSeconds = 0;

  @override
  void dispose() {
    _emailController.dispose();
    _verificationCodeController.dispose();
    _newPasswordController.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _sendVerificationCode() async {
    // 先验证邮箱
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      AppToast.warning(context, AppLocalizations.of(context).emailRequired);
      return;
    }
    if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(email)) {
      AppToast.warning(context, AppLocalizations.of(context).emailInvalid);
      return;
    }

    setState(() => _isSendingCode = true);

    try {
      final authNotifier = ref.read(authProvider.notifier);
      final result = await authNotifier.sendVerificationCode(email);

      if (mounted) {
        setState(() {
          _countdownSeconds = result.expiresIn;
          _isSendingCode = false;
        });

        _startCountdown();

        AppToast.success(context, AppLocalizations.of(context).verificationCodeSent);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSendingCode = false);
        AppToast.error(
          context,
          '${AppLocalizations.of(context).sendVerificationCodeFailed}: ${e.toString()}',
        );
      }
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          if (_countdownSeconds > 0) {
            _countdownSeconds--;
          } else {
            timer.cancel();
          }
        });
      }
    });
  }

  Future<void> _resetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isResetting = true);

    try {
      final email = _emailController.text.trim();
      final verificationCode = _verificationCodeController.text.trim();
      final newPassword = _newPasswordController.text;

      final authNotifier = ref.read(authProvider.notifier);
      await authNotifier.resetPassword(email, verificationCode, newPassword);

      if (mounted) {
        AppToast.success(context, AppLocalizations.of(context).passwordResetSuccess);
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isResetting = false);
        AppToast.error(
          context,
          '${AppLocalizations.of(context).passwordResetFailed}: ${e.toString()}',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 840;

    return Scaffold(
      body: ResetPasswordBackground(
        child: isDesktop
            ? _buildDesktopLayout(context)
            : _buildMobileLayout(context),
      ),
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Card(
          elevation: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: SingleChildScrollView(
              child: _buildForm(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final contentHeight = constraints.maxHeight;

          return Column(
            children: [
              // 自定义导航栏：只有返回按钮，没有右侧"账号登录"
              _buildNavBar(context),
              // 内容区域
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 30),
                  child: _buildForm(context, contentHeight - 54), // 减去导航栏高度
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 自定义导航栏 - Figma: 高度 54px, 只有返回按钮
  Widget _buildNavBar(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          // 返回按钮
          GestureDetector(
            onTap: () => context.pop(),
            child: const SizedBox(
              width: 20,
              height: 20,
              child: Icon(
                Icons.arrow_back_ios,
                size: 20,
                color: Color(0xFF222222),
              ),
            ),
          ),
          const Spacer(),
          // 不显示右侧"账号登录"按钮（根据用户要求）
        ],
      ),
    );
  }

  Widget _buildForm(BuildContext context, [double? contentHeight]) {
    final l10n = AppLocalizations.of(context);

    // Figma 设计稿基准高度 (内容区域)
    // 页面高度 874px - 状态栏 54px - 导航栏 54px - navbar 90px = 676px
    const figmaContentHeight = 676.0;

    // Figma 设计稿中的绝对位置（相对于导航栏底部）
    // 标题 top: 121px - 108px = 13px (108 = 54状态栏 + 54导航栏)
    // 邮箱标签 top: 223px - 108px = 115px
    // 邮箱输入框 top: 261px - 108px = 153px
    // 验证码标签 top: 343px - 108px = 235px
    // 验证码输入框 top: 381px - 108px = 273px
    // 新密码标签 top: 463px - 108px = 355px
    // 新密码输入框 top: 501px - 108px = 393px
    // 登录按钮 top: 662px - 108px = 554px

    // 计算比例因子
    final scale = contentHeight != null ? contentHeight / figmaContentHeight : 1.0;

    // 使用比例计算间距
    final topPadding = 13.0 * scale; // 标题顶部间距
    final titleToEmailLabel = (115.0 - 13.0 - 22.0) * scale; // 标题到邮箱标签 (80px)
    final emailLabelToInput = (153.0 - 115.0 - 22.0) * scale; // 标签到输入框 (16px)
    final emailInputToCodeLabel = (235.0 - 153.0 - 50.0) * scale; // 邮箱输入到验证码标签 (32px)
    final codeLabelToInput = (273.0 - 235.0 - 22.0) * scale; // 验证码标签到输入框 (16px)
    final codeInputToPasswordLabel = (355.0 - 273.0 - 50.0) * scale; // 验证码输入到密码标签 (32px)
    final passwordLabelToInput = (393.0 - 355.0 - 22.0) * scale; // 密码标签到输入框 (16px)
    final bottomPadding = 72.0 * scale; // 按钮底部间距

    // 计算剩余空间
    const fixedHeight = 22.0 + 22.0 + 50.0 + 22.0 + 50.0 + 22.0 + 50.0 + 50.0; // 标题+3组标签输入+按钮
    final spacingHeight = topPadding +
        titleToEmailLabel +
        emailLabelToInput +
        emailInputToCodeLabel +
        codeLabelToInput +
        codeInputToPasswordLabel +
        passwordLabelToInput +
        bottomPadding;

    final remainingSpace = contentHeight != null
        ? (contentHeight - fixedHeight - spacingHeight).clamp(20.0, double.infinity)
        : 100.0;

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题
            SizedBox(height: topPadding),
            Text(
              l10n.resetPassword,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: ResetPasswordColors.textDark,
              ),
            ),
            SizedBox(height: titleToEmailLabel),

            // 邮箱标签
            FormLabelRow(text: l10n.email, icon: Icons.email_outlined),
            SizedBox(height: emailLabelToInput),
            // 邮箱输入框
            SizedBox(
              height: 50,
              child: TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                style: const TextStyle(fontSize: 17, color: ResetPasswordColors.textDark),
                decoration: AuthInputDecoration.basic(hint: l10n.emailHint),
                validator: (value) {
                  if (value == null || value.isEmpty) return l10n.emailRequired;
                  if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(value)) {
                    return l10n.emailInvalid;
                  }
                  return null;
                },
              ),
            ),
            SizedBox(height: emailInputToCodeLabel),

            // 验证码标签
            FormLabelRow(text: l10n.verificationCode, icon: Icons.verified_user_outlined),
            SizedBox(height: codeLabelToInput),
            // 验证码输入框（带获取验证码按钮）
            SizedBox(
              height: 50,
              child: TextFormField(
                controller: _verificationCodeController,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 17, color: ResetPasswordColors.textDark),
                decoration: AuthInputDecoration.withSuffix(
                  hint: l10n.emailHint,
                  suffix: GetVerificationCodeButton(
                    countdownSeconds: _countdownSeconds,
                    isSending: _isSendingCode,
                    buttonText: l10n.getVerificationCode,
                    onPressed: _sendVerificationCode,
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return l10n.verificationCodeRequired;
                  }
                  return null;
                },
              ),
            ),
            SizedBox(height: codeInputToPasswordLabel),

            // 新密码标签
            FormLabelRow(text: l10n.newPassword, icon: Icons.lock_outline),
            SizedBox(height: passwordLabelToInput),
            // 新密码输入框
            SizedBox(
              height: 50,
              child: PasswordField(
                controller: _newPasswordController,
                labelText: '',
                style: const TextStyle(fontSize: 17, color: ResetPasswordColors.textDark),
                decoration: AuthInputDecoration.basic(hint: l10n.emailHint),
                validator: (value) {
                  if (value == null || value.isEmpty) return l10n.passwordRequired;
                  if (value.length < 6) return l10n.passwordTooShort;
                  return null;
                },
              ),
            ),

            // 动态间距
            SizedBox(height: remainingSpace),

            // 登录按钮（实际是重置密码按钮）
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isResetting ? null : _resetPassword,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ResetPasswordColors.primaryBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                  elevation: 0,
                ),
                child: _isResetting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        l10n.login, // Figma 设计稿显示"登录"
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),

            SizedBox(height: bottomPadding),
          ],
        ),
      ),
    );
  }
}
