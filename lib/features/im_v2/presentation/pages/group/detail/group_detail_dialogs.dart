/// 群详情页 - 对话框 Mixin
///
/// 提取所有确认对话框逻辑，保持主页面简洁
import 'package:flutter/material.dart';

import '../../../../../../core/i18n/app_localizations.dart';

/// 群详情页对话框 Mixin
///
/// 包含：
/// - 清空聊天记录确认
/// - 退出群聊确认
/// - 解散群聊确认
mixin GroupDetailDialogs<T extends StatefulWidget> on State<T> {
  /// 显示清空聊天记录确认对话框
  void showClearHistoryDialog({
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.clearChatHistory),
        content: Text(l10n.clearGroupChatHistoryConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              onConfirm();
            },
            child: Text(
              l10n.clear,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 显示退出群聊确认对话框
  void showLeaveGroupDialog({
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.leaveGroup),
        content: Text(l10n.leaveGroupConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onConfirm();
            },
            child: Text(
              l10n.leaveGroup,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 显示解散群聊确认对话框
  void showDisbandGroupDialog({
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.disbandGroup),
        content: Text(l10n.disbandGroupConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onConfirm();
            },
            child: Text(
              l10n.confirm,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
