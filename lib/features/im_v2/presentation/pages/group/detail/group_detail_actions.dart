/// 群详情页 - 异步操作 Mixin
///
/// 提取所有异步业务操作，保持主页面简洁
///
/// v2.10: 使用 GroupOperationService 替代 UseCase
/// 根据 DataSourceMode 自动选择 API 或 XMPP 实现
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../../core/i18n/app_localizations.dart';
import '../../../../../../shared/widgets/overlay/overlay.dart';
import '../../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../../providers/message/messages_provider.dart';

/// 群详情页操作结果
class GroupActionResult {
  final bool success;
  final String? errorMessage;

  const GroupActionResult.success()
      : success = true,
        errorMessage = null;

  const GroupActionResult.failure(this.errorMessage) : success = false;
}

/// 群详情页异步操作 Mixin
///
/// 包含：
/// - 清空聊天记录
/// - 退出群聊
/// - 解散群聊
mixin GroupDetailActions<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  /// 清空聊天记录
  Future<GroupActionResult> clearChatHistory(String groupBareJid) async {
    try {
      final actions = ref.read(messageActionsProvider);
      await actions.deleteConversationMessages(groupBareJid);
      return const GroupActionResult.success();
    } catch (e) {
      return GroupActionResult.failure(e.toString());
    }
  }

  /// 退出群聊
  ///
  /// v2.10: 使用 GroupOperationService，根据 DataSourceMode 自动选择实现：
  /// - apiIncremental: API (DELETE /api/v2/im/conversations/:id/members/me)
  /// - xmpp: XMPP (unavailable presence)
  Future<GroupActionResult> leaveGroup(String groupBareJid) async {
    final service = ref.read(groupOperationServiceProvider);
    final result = await service.leaveGroup(groupBareJid);

    if (result.success) {
      return const GroupActionResult.success();
    } else {
      return GroupActionResult.failure(result.errorMessage);
    }
  }

  /// 解散群聊
  ///
  /// v2.10: 使用 GroupOperationService，根据 DataSourceMode 自动选择实现：
  /// - apiIncremental: API (DELETE /api/v2/im/conversations/:id)
  /// - xmpp: XMPP (destroy room)
  Future<GroupActionResult> disbandGroup(String groupBareJid) async {
    final service = ref.read(groupOperationServiceProvider);
    final result = await service.disbandGroup(groupBareJid);

    if (result.success) {
      return const GroupActionResult.success();
    } else {
      return GroupActionResult.failure(result.errorMessage);
    }
  }

  /// 显示操作成功提示
  void showSuccessSnackBar(BuildContext context, String message) {
    AppToast.success(context, message);
  }

  /// 显示操作失败提示
  void showErrorSnackBar(BuildContext context, AppLocalizations l10n,
      [String? errorMessage]) {
    AppToast.error(context, errorMessage ?? l10n.operationFailed);
  }
}
