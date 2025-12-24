import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/core.dart';
import '../../../features/profile/presentation/pages/agreement_page.dart';

/// 首次启动协议弹窗
///
/// 功能：
/// - 首次启动时显示隐私政策和用户协议
/// - 用户必须同意后才能使用应用
/// - 提供查看协议详情的链接
/// - 不同意则退出应用
///
/// 使用方式：
/// 1. 作为 Widget 直接嵌入（推荐）
/// 2. 通过 showDialog 显示
class AgreementDialog extends ConsumerStatefulWidget {
  const AgreementDialog({
    required this.onAgreed,
    this.isOverlay = true,
    super.key,
  });

  /// 用户同意后的回调
  final VoidCallback onAgreed;

  /// 是否作为叠加层使用（直接嵌入 Widget 树）
  /// false 时作为 AlertDialog 使用（通过 showDialog 显示）
  final bool isOverlay;

  @override
  ConsumerState<AgreementDialog> createState() => _AgreementDialogState();
}

class _AgreementDialogState extends ConsumerState<AgreementDialog> {
  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    final dialogContent = Container(
      margin: const EdgeInsets.symmetric(horizontal: 32),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000), // 10% black
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 标题
          Text(
            l10n.agreementDialogTitle,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: theme.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          // 内容
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 14,
                color: theme.textSecondary,
                height: 1.6,
              ),
              children: [
                TextSpan(text: l10n.agreementDialogContent.split('《')[0]),
                TextSpan(
                  text: '《${l10n.userAgreement}》',
                  style: TextStyle(
                    color: theme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _openAgreement(context, AgreementType.user),
                ),
                TextSpan(text: l10n.agreementDialogAnd),
                TextSpan(
                  text: '《${l10n.privacyPolicy}》',
                  style: TextStyle(
                    color: theme.primary,
                    fontWeight: FontWeight.w500,
                  ),
                  recognizer: TapGestureRecognizer()
                    ..onTap = () => _openAgreement(context, AgreementType.privacy),
                ),
                TextSpan(
                  text: l10n.agreementDialogContent.contains('方可使用')
                      ? '后，方可使用本应用。'
                      : ' before using this app.',
                ),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          // 同意按钮
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: _onAgree,
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                l10n.agreementDialogAgree,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          // 不同意按钮
          SizedBox(
            width: double.infinity,
            height: 44,
            child: TextButton(
              onPressed: _onDisagree,
              style: TextButton.styleFrom(
                foregroundColor: theme.textSecondary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Text(
                l10n.agreementDialogDisagree,
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );

    if (widget.isOverlay) {
      return dialogContent;
    }

    // 作为 AlertDialog 使用时的包装
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        child: dialogContent,
      ),
    );
  }

  void _openAgreement(BuildContext context, AgreementType type) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => AgreementPage(type: type),
      ),
    );
  }

  Future<void> _onAgree() async {
    await AppConfigStorage.saveAgreementAccepted(true);
    widget.onAgreed();
  }

  void _onDisagree() {
    _showExitConfirmDialog();
  }

  void _showExitConfirmDialog() {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: theme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(
          l10n.agreementDialogMustAgree,
          style: TextStyle(
            fontSize: 16,
            color: theme.textPrimary,
          ),
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              l10n.cancel,
              style: TextStyle(color: theme.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              // 退出应用
              exit(0);
            },
            child: Text(
              l10n.agreementDialogExit,
              style: TextStyle(color: theme.error),
            ),
          ),
        ],
      ),
    );
  }
}
