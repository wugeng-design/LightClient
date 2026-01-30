/// 修改密码页面 (Change Password Page - Clean Architecture)
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/core.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../providers/auth_provider.dart';
import '../widgets/password_field.dart';

/// 修改密码页
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _oldPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: theme.surface,
      appBar: AppBar(
        title: Text(l10n.changePassword),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 响应式：大屏限制最大宽度并居中
            final maxWidth = constraints.maxWidth > 600 ? 500.0 : double.infinity;

            return SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 旧密码输入
                          PasswordField(
                            controller: _oldPasswordController,
                            labelText: l10n.currentPassword,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return l10n.enterCurrentPassword;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          // 新密码输入
                          PasswordField(
                            controller: _newPasswordController,
                            labelText: l10n.newPassword,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return l10n.enterNewPassword;
                              }
                              if (value.length < 8 || value.length > 20) {
                                return l10n.passwordLengthRequirement;
                              }
                              if (!RegExp(r'[0-9]').hasMatch(value)) {
                                return l10n.passwordNeedNumber;
                              }
                              if (!RegExp(r'[a-zA-Z]').hasMatch(value)) {
                                return l10n.passwordNeedLetter;
                              }
                              if (!RegExp(r'[!@#$%^&*(),.?":{}|<>]').hasMatch(value)) {
                                return l10n.passwordNeedSpecial;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          // 确认密码输入
                          PasswordField(
                            controller: _confirmPasswordController,
                            labelText: l10n.confirmNewPassword,
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return l10n.pleaseConfirmPassword;
                              }
                              if (value != _newPasswordController.text) {
                                return l10n.passwordMismatch;
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),

                          // 密码要求提示
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: theme.primary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: theme.primary.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.passwordRequirements,
                                  style: AppTypography.labelMedium.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: theme.primary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  l10n.passwordRequirementsList,
                                  style: AppTypography.bodySmall.copyWith(
                                    color: theme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),

                          // 修改密码按钮
                          SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _handleChangePassword,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: theme.primary,
                                foregroundColor: theme.textOnPrimary,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: _isLoading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        valueColor: AlwaysStoppedAnimation<Color>(theme.textOnPrimary),
                                      ),
                                    )
                                  : Text(
                                      l10n.changePassword,
                                      style: AppTypography.labelLarge.copyWith(
                                        color: theme.textOnPrimary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 跳过按钮
                          TextButton(
                            onPressed: _isLoading ? null : _handleSkip,
                            child: Text(
                              l10n.skip,
                              style: AppTypography.bodySmall.copyWith(
                                color: theme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  /// 跳过修改密码（调试用）
  void _handleSkip() {
    // 先设置 isFirstLogin=false，避免路由守卫又跳回来
    ref.read(authProvider.notifier).skipPasswordChange();
    // 然后跳转到首页
    context.go('/');
  }

  void _handleChangePassword() async {
    if (!_formKey.currentState!.validate()) return;

    final l10n = AppLocalizations.of(context);
    setState(() => _isLoading = true);

    try {
      final authNotifier = ref.read(authProvider.notifier);
      final currentToken = await authNotifier.getCurrentToken();

      if (currentToken == null) {
        throw Exception(l10n.errorAuth);
      }

      await authNotifier.changePassword(_oldPasswordController.text, _newPasswordController.text);

      if (mounted) {
        // 修改密码成功后，退出并跳转到登录页面重新认证
        AppToast.success(context, '密码修改成功，请重新登录');
        await authNotifier.logout();
        if (mounted) {
          context.go('/login');
        }
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, _extractErrorMessage(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// 从异常中提取错误消息（支持 i18n）
  String _extractErrorMessage(Object e) {
    final l10n = AppLocalizations.of(context);

    if (e is AppError) {
      // 根据错误码返回本地化消息
      return switch (e.code) {
        BusinessErrorCodes.authOldPasswordEmpty => l10n.enterCurrentPassword,
        BusinessErrorCodes.authNewPasswordEmpty => l10n.enterNewPassword,
        BusinessErrorCodes.authPasswordSameAsOld => l10n.passwordSameAsOld,
        BusinessErrorCodes.authPasswordTooShort => l10n.passwordMinLength,
        BusinessErrorCodes.authPasswordTooLong => l10n.passwordLengthRequirement,
        BusinessErrorCodes.authPasswordNeedNumber => l10n.passwordNeedNumber,
        BusinessErrorCodes.authPasswordNeedLetter => l10n.passwordNeedLetter,
        BusinessErrorCodes.authPasswordNeedSpecial => l10n.passwordNeedSpecial,
        _ => e.message, // 其他错误码使用默认消息
      };
    }
    return e.toString().replaceFirst('Exception: ', '');
  }
}
