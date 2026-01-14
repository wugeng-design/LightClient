/// 群成员操作菜单 - 显示成员操作底部弹窗，执行管理操作
///
/// v2.10: 使用 GroupOperationService，根据 DataSourceMode 自动选择实现：
/// - apiIncremental: 使用业务 API
/// - xmpp: 使用 XMPP 协议
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationListDataSourceModeProvider, apiGroupSyncServiceProvider;
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../data/features/groups/services/group_operation_service.dart';
import '../../../data/features/groups/services/group_operation_service_provider.dart';
import '../../../domain/entities/group.dart' show GroupRole;
import '../../../domain/entities/group_member.dart';
import '../../providers/group/group_members_provider.dart';
import '../../providers/infrastructure/api_data_providers.dart';
import '../../theme/im_design_tokens.dart';
import '../base/im_avatar.dart';
import 'group_role_tag.dart';

/// 显示群成员操作菜单
void showGroupMemberActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String groupBareJid,
  required ImGroupMember member,
  required GroupRole myRole,
}) {
  final colors = ImDesignTokens.colorSchemeOf(context);

  showModalBottomSheet(
    context: context,
    backgroundColor: colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => _GroupMemberActionsContent(
      groupBareJid: groupBareJid,
      member: member,
      myRole: myRole,
    ),
  );
}

class _GroupMemberActionsContent extends ConsumerWidget {
  const _GroupMemberActionsContent({
    required this.groupBareJid,
    required this.member,
    required this.myRole,
  });

  final String groupBareJid;
  final ImGroupMember member;
  final GroupRole myRole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 成员信息头部
          _buildHeader(colors),
          const Divider(height: 1),

          // 群主专属操作（匿名成员不能被设为管理员或群主）
          if (myRole.isOwner && !member.isAnonymous) ...[
            // 设为/取消管理员（只对 member 角色显示）
            if (member.role == GroupRole.member)
              _buildActionTile(
                icon: Icons.admin_panel_settings_outlined,
                label: l10n.setAdmin,
                onTap: () {
                  Navigator.pop(context);
                  _setAdmin(context, ref, true, l10n);
                },
                colors: colors,
              )
            else if (member.role == GroupRole.admin)
              _buildActionTile(
                icon: Icons.person_outline,
                label: l10n.removeAdmin,
                onTap: () {
                  Navigator.pop(context);
                  _setAdmin(context, ref, false, l10n);
                },
                colors: colors,
              ),

            // 转让群主（只对 member 和 admin 显示，visitor/unknown 不能成为群主）
            if (member.role == GroupRole.member || member.role == GroupRole.admin)
              _buildActionTile(
                icon: Icons.swap_horiz,
                label: l10n.transferOwner,
                onTap: () {
                  Navigator.pop(context);
                  _showTransferOwnerConfirm(context, ref, l10n);
                },
                colors: colors,
              ),
          ],

          // 移除成员
          if (myRole.canRemoveMember && member.canBeRemoved)
            _buildActionTile(
              icon: Icons.person_remove_outlined,
              label: l10n.removeMember,
              onTap: () {
                Navigator.pop(context);
                _showRemoveMemberConfirm(context, ref, l10n);
              },
              colors: colors,
              isDestructive: true,
            ),

          const SizedBox(height: 8),

          // 取消按钮
          _buildActionTile(
            icon: Icons.close,
            label: l10n.cancel,
            onTap: () => Navigator.pop(context),
            colors: colors,
          ),

          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// 成员信息头部
  Widget _buildHeader(ImColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          ImAvatar(
            bareJid: member.memberXmppJid,
            name: member.nickname,
            size: 48,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.nickname.isNotEmpty
                      ? member.nickname
                      : '', // v13: 无 fallback，留空（不显示 JID）
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                if (member.role != GroupRole.member)
                  GroupRoleTag(
                    role: member.role,
                    margin: const EdgeInsets.only(top: 4),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 操作项
  Widget _buildActionTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required ImColorScheme colors,
    bool isDestructive = false,
  }) {
    final color = isDestructive ? colors.error : colors.textPrimary;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        label,
        style: TextStyle(fontSize: 16, color: color),
      ),
      onTap: onTap,
    );
  }

  // ===========================================================================
  // 业务操作
  // ===========================================================================

  /// 通用确认对话框
  void _showConfirmDialog({
    required BuildContext context,
    required String title,
    required String content,
    required AppLocalizations l10n,
    required VoidCallback onConfirm,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              onConfirm();
            },
            child: Text(
              l10n.confirm,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  /// 设置/取消管理员
  ///
  /// v2.10: 使用 GroupOperationService.setMemberRole
  Future<void> _setAdmin(BuildContext context, WidgetRef ref, bool isAdmin, AppLocalizations l10n) async {
    // 在 async 操作前捕获 provider，避免 widget disposed 后使用 ref
    final service = ref.read(groupOperationServiceProvider);
    final container = ProviderScope.containerOf(context);

    final result = await service.setMemberRole(
      roomBareJid: groupBareJid,
      memberJid: member.memberXmppJid,
      memberUserId: member.uid,
      role: isAdmin ? GroupMemberRole.admin : GroupMemberRole.member,
    );
    if (!context.mounted) return;
    if (result.success) {
      // 静默从服务器同步，确保本地角色数据一致性
      _silentSyncFromServer(container);
      container.invalidate(groupMembersProvider(groupBareJid));
      AppToast.success(context, isAdmin ? l10n.setAdmin : l10n.removeAdmin);
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }

  /// 显示转让群主确认
  ///
  /// v2.10: 使用 GroupOperationService.transferOwner
  void _showTransferOwnerConfirm(BuildContext context, WidgetRef ref, AppLocalizations l10n) {
    // 在显示对话框前捕获所需的 provider，避免对话框回调中 ref 失效
    final service = ref.read(groupOperationServiceProvider);
    final container = ProviderScope.containerOf(context);

    _showConfirmDialog(
      context: context,
      title: l10n.transferOwner,
      content: l10n.transferOwnerConfirm,
      l10n: l10n,
      onConfirm: () => _transferOwnerWithCapture(
        context,
        container,
        service,
        l10n,
      ),
    );
  }

  /// 转让群主（使用预捕获的 service）
  Future<void> _transferOwnerWithCapture(
    BuildContext context,
    ProviderContainer container,
    GroupOperationService service,
    AppLocalizations l10n,
  ) async {
    final result = await service.transferOwner(
      roomBareJid: groupBareJid,
      newOwnerJid: member.memberXmppJid,
      newOwnerUserId: member.uid,
    );
    if (!context.mounted) return;
    if (result.success) {
      // 静默从服务器同步，确保本地角色数据一致性
      _silentSyncFromServer(container);
      container.invalidate(groupMembersProvider(groupBareJid));
      container.invalidate(groupInfoProvider(groupBareJid));
      AppToast.success(context, l10n.transferOwnerSuccess);
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }

  /// 显示移除成员确认
  ///
  /// v2.10: 使用 GroupOperationService.removeMember
  void _showRemoveMemberConfirm(BuildContext context, WidgetRef ref, AppLocalizations l10n) {
    // 在显示对话框前捕获所需的 provider，避免对话框回调中 ref 失效
    final service = ref.read(groupOperationServiceProvider);
    final container = ProviderScope.containerOf(context);

    _showConfirmDialog(
      context: context,
      title: l10n.removeMember,
      content: l10n.removeMemberConfirm,
      l10n: l10n,
      onConfirm: () => _removeMemberWithCapture(
        context,
        container,
        service,
        l10n,
      ),
    );
  }

  /// 移除成员（使用预捕获的 service）
  Future<void> _removeMemberWithCapture(
    BuildContext context,
    ProviderContainer container,
    GroupOperationService service,
    AppLocalizations l10n,
  ) async {
    final result = await service.removeMember(
      roomBareJid: groupBareJid,
      memberJid: member.memberXmppJid,
      memberUserId: member.uid,
    );
    if (!context.mounted) return;
    if (result.success) {
      // apiIncremental 模式：删除本地记录
      await _removeLocalMemberRecord(container);
      container.invalidate(groupMembersProvider(groupBareJid));
      AppToast.success(context, l10n.removeMemberSuccess);
    } else {
      AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
    }
  }

  /// 删除本地成员记录（apiIncremental 模式）
  Future<void> _removeLocalMemberRecord(ProviderContainer container) async {
    final mode = container.read(conversationListDataSourceModeProvider);
    if (mode != DataSourceMode.apiIncremental) return;

    try {
      final apiGroupMembersDao = container.read(apiGroupMembersDaoProvider);
      if (apiGroupMembersDao == null) return;

      final normalizedRoomJid = JidHelper.normalizeBareJid(groupBareJid);
      final normalizedMemberJid = JidHelper.normalizeBareJid(member.memberXmppJid);

      // 标记为非活跃（保留历史记录）或直接删除
      await apiGroupMembersDao.setMemberInactive(normalizedRoomJid, normalizedMemberJid);
      imLog('本地成员记录已标记为非活跃: $normalizedMemberJid', tag: 'GroupMemberActions');

      // 静默从服务器同步，确保本地数据一致性
      _silentSyncFromServer(container);
    } catch (e) {
      imLogError('删除本地成员记录失败: $e', tag: 'GroupMemberActions');
    }
  }

  /// 静默从服务器同步群成员（不阻塞 UI）
  void _silentSyncFromServer(ProviderContainer container) {
    final mode = container.read(conversationListDataSourceModeProvider);
    if (mode != DataSourceMode.apiIncremental) return;

    // 异步执行，不等待结果
    Future(() async {
      try {
        final apiGroupsDao = container.read(apiGroupsDaoProvider);
        if (apiGroupsDao == null) return;

        final normalizedRoomJid = JidHelper.normalizeBareJid(groupBareJid);
        final group = await apiGroupsDao.getGroup(normalizedRoomJid);
        if (group?.conversationId == null) {
          imLogWarn('静默同步: 无 conversationId', tag: 'GroupMemberActions');
          return;
        }

        final apiGroupSyncService = container.read(apiGroupSyncServiceProvider);
        await apiGroupSyncService.syncGroupMembers(
          conversationId: group!.conversationId!,
          roomBareJid: normalizedRoomJid,
        );
        imLog('静默同步群成员完成', tag: 'GroupMemberActions');

        // 同步完成后再次刷新 provider
        container.invalidate(groupMembersProvider(groupBareJid));
      } catch (e) {
        imLogError('静默同步群成员失败: $e', tag: 'GroupMemberActions');
      }
    });
  }
}
