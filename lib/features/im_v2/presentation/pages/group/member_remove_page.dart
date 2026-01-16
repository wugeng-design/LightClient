/// 移除群成员页面
///
/// 支持多选批量移除群成员，类似微信风格：
/// - 列表显示可移除的成员（排除自己和群主）
/// - 每个成员前有选择框
/// - 底部显示选中数量和确认按钮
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
import '../../providers/connection/connection_provider.dart' show connectedImJidProvider;
import '../../providers/group/group_members_provider.dart';
import '../../providers/infrastructure/api_data_providers.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';
import '../../widgets/business/group_role_tag.dart';

/// 移除群成员页面
///
/// ⭐ 阶段3优化：只需传入 groupBareJid，其他数据通过 Provider 获取
///
/// 返回值：被移除的成员数量（int），如果取消则返回 null
class MemberRemovePage extends ConsumerStatefulWidget {
  const MemberRemovePage({
    super.key,
    required this.groupBareJid,
  });

  /// 群 JID（必需）
  final String groupBareJid;

  @override
  ConsumerState<MemberRemovePage> createState() => _MemberRemovePageState();
}

class _MemberRemovePageState extends ConsumerState<MemberRemovePage> {
  /// 选中的成员 (JID -> UID)
  ///
  /// 存储 JID 到 UID 的映射，用于 API 模式调用
  final Map<String, int?> _selectedMembers = {};

  /// 是否正在执行删除操作
  bool _isRemoving = false;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);
    final membersAsync = ref.watch(groupMembersProvider(widget.groupBareJid));
    final groupAsync = ref.watch(groupInfoProvider(widget.groupBareJid));
    final currentUserJid = ref.watch(connectedImJidProvider) ?? '';

    final myRole = groupAsync.valueOrNull?.myRole ?? GroupRole.member;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n),
      body: Column(
        children: [
          // 成员列表
          Expanded(
            child: membersAsync.when(
              data: (members) {
                // 过滤可移除的成员
                final removableMembers = _getRemovableMembers(
                  members,
                  myRole,
                  currentUserJid,
                );

                if (removableMembers.isEmpty) {
                  return _buildEmptyState(colors, l10n);
                }

                return ListView.builder(
                  itemCount: removableMembers.length,
                  itemBuilder: (context, index) {
                    final member = removableMembers[index];
                    final isSelected = _selectedMembers.containsKey(member.memberXmppJid);
                    return _MemberRemoveTile(
                      member: member,
                      isSelected: isSelected,
                      onTap: () => _toggleSelection(member),
                      colors: colors,
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  l10n.loadFailed,
                  style: TextStyle(color: colors.textSecondary),
                ),
              ),
            ),
          ),

          // 底部操作栏
          if (_selectedMembers.isNotEmpty) _buildBottomBar(colors, l10n),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ImColorScheme colors, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        l10n.removeMember,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
    );
  }

  /// 获取可移除的成员列表
  ///
  /// 排除：
  /// - 当前用户自己
  /// - 群主（owner）
  /// - 匿名成员
  /// - 如果我是管理员，只能移除普通成员
  List<ImGroupMember> _getRemovableMembers(
    List<ImGroupMember> members,
    GroupRole myRole,
    String currentUserJid,
  ) {
    return members.where((member) {
      // 排除自己
      if (JidHelper.equalsBareJid(member.memberXmppJid, currentUserJid)) {
        return false;
      }

      // 排除群主
      if (member.role == GroupRole.owner) {
        return false;
      }

      // 排除匿名成员
      if (member.isAnonymous) {
        return false;
      }

      // 管理员只能移除普通成员
      if (myRole == GroupRole.admin && member.role != GroupRole.member) {
        return false;
      }

      return true;
    }).toList();
  }

  void _toggleSelection(ImGroupMember member) {
    setState(() {
      if (_selectedMembers.containsKey(member.memberXmppJid)) {
        _selectedMembers.remove(member.memberXmppJid);
      } else {
        _selectedMembers[member.memberXmppJid] = member.uid;
      }
    });
  }

  Widget _buildEmptyState(ImColorScheme colors, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.people_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.noMembersToRemove,
            style: TextStyle(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomBar(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: 12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        boxShadow: [
          BoxShadow(
            color: colors.textPrimary.withAlpha(10),
            offset: const Offset(0, -2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        children: [
          // 已选择数量
          Text(
            '${l10n.selected} ${_selectedMembers.length} ${l10n.people}',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 14,
            ),
          ),
          const Spacer(),
          // 确认删除按钮
          ElevatedButton(
            onPressed: _isRemoving ? null : _onConfirmRemove,
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: _isRemoving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(l10n.confirmRemove),
          ),
        ],
      ),
    );
  }

  /// 确认移除
  Future<void> _onConfirmRemove() async {
    if (_selectedMembers.isEmpty || _isRemoving) return;

    final l10n = AppLocalizations.of(context);

    // 显示确认对话框
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.removeMember),
        content: Text(l10n.removeMembersConfirm(_selectedMembers.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isRemoving = true);

    try {
      final service = ref.read(groupOperationServiceProvider);

      // 收集所有有效的 userId
      final userIds = _selectedMembers.values
          .whereType<int>()
          .toList();

      if (userIds.isEmpty) {
        // 如果没有有效的 userId，回退到逐个删除
        await _removeOneByOne(service, l10n);
        return;
      }

      // 使用批量删除 API
      final result = await service.removeMembersBatch(
        roomBareJid: widget.groupBareJid,
        memberUserIds: userIds,
      );

      if (!mounted) return;

      if (result.success) {
        // 更新本地记录
        await _removeLocalMemberRecords(_selectedMembers.keys.toList());

        // 刷新成员列表
        ref.invalidate(groupMembersProvider(widget.groupBareJid));

        if (!mounted) return;

        final successCount = _selectedMembers.length;
        AppToast.success(context, l10n.removeMembersSuccess(successCount));

        // 返回移除的数量
        Navigator.of(context).pop(successCount);
      } else {
        if (!mounted) return;
        AppToast.error(context, result.errorMessage ?? l10n.operationFailed);
        setState(() => _isRemoving = false);
      }
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, l10n.operationFailed);
      setState(() => _isRemoving = false);
    }
  }

  /// 逐个移除成员（回退方案）
  Future<void> _removeOneByOne(GroupOperationService service, AppLocalizations l10n) async {
    final successfulJids = <String>[];
    int failCount = 0;

    for (final entry in _selectedMembers.entries) {
      final memberJid = entry.key;
      final memberUserId = entry.value;
      final result = await service.removeMember(
        roomBareJid: widget.groupBareJid,
        memberJid: memberJid,
        memberUserId: memberUserId,
      );
      if (result.success) {
        successfulJids.add(memberJid);
      } else {
        failCount++;
      }
    }

    if (!mounted) return;

    await _removeLocalMemberRecords(successfulJids);
    ref.invalidate(groupMembersProvider(widget.groupBareJid));

    final successCount = successfulJids.length;

    if (!mounted) return;

    if (failCount == 0) {
      AppToast.success(context, l10n.removeMembersSuccess(successCount));
    } else {
      AppToast.warning(
        context,
        '${l10n.removeMembersPartial(successCount, failCount)}',
      );
    }

    Navigator.of(context).pop(successCount);
  }

  /// 删除本地成员记录（apiIncremental 模式）
  Future<void> _removeLocalMemberRecords(List<String> memberJids) async {
    final mode = ref.read(conversationListDataSourceModeProvider);
    if (mode != DataSourceMode.apiIncremental) return;

    try {
      final apiGroupMembersDao = ref.read(apiGroupMembersDaoProvider);
      if (apiGroupMembersDao == null) return;

      final normalizedRoomJid = JidHelper.normalizeBareJid(widget.groupBareJid);
      for (final jid in memberJids) {
        final normalizedMemberJid = JidHelper.normalizeBareJid(jid);
        await apiGroupMembersDao.setMemberInactive(normalizedRoomJid, normalizedMemberJid);
      }
      imLog('本地成员记录已标记为非活跃: ${memberJids.length} 个', tag: 'MemberRemovePage');

      // 静默从服务器同步，确保本地数据一致性
      _silentSyncFromServer();
    } catch (e) {
      imLogError('删除本地成员记录失败: $e', tag: 'MemberRemovePage');
    }
  }

  /// 静默从服务器同步群成员（不阻塞 UI）
  void _silentSyncFromServer() {
    final mode = ref.read(conversationListDataSourceModeProvider);
    if (mode != DataSourceMode.apiIncremental) return;

    // 异步执行，不等待结果
    Future(() async {
      try {
        final apiGroupsDao = ref.read(apiGroupsDaoProvider);
        if (apiGroupsDao == null) return;

        final normalizedRoomJid = JidHelper.normalizeBareJid(widget.groupBareJid);
        final group = await apiGroupsDao.getGroup(normalizedRoomJid);
        if (group?.conversationId == null) {
          imLogWarn('静默同步: 无 conversationId', tag: 'MemberRemovePage');
          return;
        }

        final apiGroupSyncService = ref.read(apiGroupSyncServiceProvider);
        await apiGroupSyncService.syncGroupMembers(
          conversationId: group!.conversationId!,
          roomBareJid: normalizedRoomJid,
        );
        imLog('静默同步群成员完成', tag: 'MemberRemovePage');

        // 同步完成后再次刷新 UI
        if (mounted) {
          ref.invalidate(groupMembersProvider(widget.groupBareJid));
        }
      } catch (e) {
        imLogError('静默同步群成员失败: $e', tag: 'MemberRemovePage');
      }
    });
  }
}

/// 成员列表项（带选择框）
class _MemberRemoveTile extends StatelessWidget {
  const _MemberRemoveTile({
    required this.member,
    required this.isSelected,
    required this.onTap,
    required this.colors,
  });

  final ImGroupMember member;
  final bool isSelected;
  final VoidCallback onTap;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 选择框
          Container(
            width: 24,
            height: 24,
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? colors.error : Colors.transparent,
              border: Border.all(
                color: isSelected ? colors.error : colors.textTertiary,
                width: 2,
              ),
            ),
            child: isSelected
                ? const Icon(
                    Icons.remove,
                    size: 16,
                    color: Colors.white,
                  )
                : null,
          ),
          // 头像
          ImAvatar(
            bareJid: member.memberXmppJid,
            name: member.nickname,
            size: 40,
          ),
        ],
      ),
      title: Text(
        member.nickname.isNotEmpty ? member.nickname : '',
        style: TextStyle(color: colors.textPrimary),
      ),
      subtitle: member.role != GroupRole.member
          ? GroupRoleTag(
              role: member.role,
              margin: const EdgeInsets.only(top: 4),
            )
          : null,
      onTap: onTap,
    );
  }
}
