/// 群详情页 - 对话框 Mixin
///
/// 提取所有确认对话框逻辑，保持主页面简洁
import 'package:flutter/material.dart';

import '../../../../../../core/i18n/app_localizations.dart';
import '../../../../../../shared/widgets/overlay/app_alert.dart';

/// 群详情页对话框 Mixin
///
/// 包含：
/// - 清空聊天记录确认
/// - 退出群聊确认
/// - 解散群聊确认
mixin GroupDetailDialogs<T extends StatefulWidget> on State<T> {
  /// 显示清空聊天记录确认对话框
  Future<void> showClearHistoryDialog({
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) async {
    final confirmed = await AppAlert.confirm(
      context,
      title: l10n.clearChatHistory,
      content: l10n.clearGroupChatHistoryConfirm,
      cancelText: l10n.cancel,
      confirmText: l10n.clear,
      isDangerous: true,
    );

    if (confirmed) {
      onConfirm();
    }
  }

  /// 显示退出群聊确认对话框
  Future<void> showLeaveGroupDialog({
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) async {
    final confirmed = await AppAlert.confirm(
      context,
      title: l10n.leaveGroup,
      content: l10n.leaveGroupConfirm,
      cancelText: l10n.cancel,
      confirmText: l10n.leaveGroup,
      isDangerous: true,
    );

    if (confirmed) {
      onConfirm();
    }
  }

  /// 显示解散群聊确认对话框
  Future<void> showDisbandGroupDialog({
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) async {
    final confirmed = await AppAlert.confirm(
      context,
      title: l10n.disbandGroup,
      content: l10n.disbandGroupConfirm,
      cancelText: l10n.cancel,
      confirmText: l10n.confirm,
      isDangerous: true,
    );

    if (confirmed) {
      onConfirm();
    }
  }
}
