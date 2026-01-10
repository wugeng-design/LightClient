/// 群详情页 - 异步操作 Mixin
///
/// 提取所有异步业务操作，保持主页面简洁
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../../core/i18n/app_localizations.dart';
import '../../../../../../shared/widgets/overlay/overlay.dart';
import '../../../../domain/usecases/group/disband_group_usecase.dart';
import '../../../../domain/usecases/group/leave_group_usecase.dart';
import '../../../providers/message/messages_provider.dart';
import '../../../providers/usecase_providers.dart';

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
  Future<GroupActionResult> leaveGroup(String groupBareJid) async {
    final useCase = ref.read(leaveGroupUseCaseProvider);
    final result = await useCase.execute(
      LeaveGroupRequest(groupBareJid: groupBareJid),
    );

    if (result.success) {
      return const GroupActionResult.success();
    } else {
      return GroupActionResult.failure(result.errorMessage);
    }
  }

  /// 解散群聊
  Future<GroupActionResult> disbandGroup(String groupBareJid) async {
    final useCase = ref.read(disbandGroupUseCaseProvider);
    final result = await useCase.execute(
      DisbandGroupRequest(groupBareJid: groupBareJid),
    );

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
