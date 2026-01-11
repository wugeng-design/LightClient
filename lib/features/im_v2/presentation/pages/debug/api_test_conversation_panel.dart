/// API 测试会话列表面板
///
/// 显示从 API 获取的会话列表，支持选中高亮。
library;

import 'package:flutter/material.dart';

import '../../widgets/base/im_avatar.dart';
import 'api_test_models.dart';

/// 会话列表面板
class ApiTestConversationPanel extends StatelessWidget {
  const ApiTestConversationPanel({
    super.key,
    required this.conversations,
    required this.selectedId,
    required this.onSelect,
    this.isLoading = false,
  });

  final List<ApiConversationDto> conversations;
  final int? selectedId;
  final ValueChanged<ApiConversationDto> onSelect;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (conversations.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 8),
            Text(
              '暂无会话',
              style: TextStyle(color: Colors.grey[600]),
            ),
            const SizedBox(height: 4),
            Text(
              '点击「获取会话」按钮加载',
              style: TextStyle(fontSize: 12, color: Colors.grey[500]),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: conversations.length,
      itemBuilder: (context, index) {
        final conversation = conversations[index];
        final isSelected = conversation.id == selectedId;

        return _ConversationTile(
          conversation: conversation,
          isSelected: isSelected,
          onTap: () => onSelect(conversation),
        );
      },
    );
  }
}

/// 会话列表项
class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.conversation,
    required this.isSelected,
    required this.onTap,
  });

  final ApiConversationDto conversation;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: isSelected
            ? Theme.of(context).colorScheme.primaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: isSelected
            ? Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: 1.5,
              )
            : null,
      ),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        leading: ImAvatar.small(
          bareJid: conversation.roomBareJid,
          name: conversation.name,
          avatarUrl: conversation.avatar,
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                conversation.name,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // 角色标签
            if (conversation.isAdmin)
              Container(
                margin: const EdgeInsets.only(left: 4),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: conversation.myRole == 2
                      ? Colors.orange.withValues(alpha: 0.2)
                      : Colors.green.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
                child: Text(
                  conversation.roleName,
                  style: TextStyle(
                    fontSize: 9,
                    color:
                        conversation.myRole == 2 ? Colors.orange : Colors.green,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Row(
          children: [
            // 类型标签
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(2),
              ),
              child: Text(
                conversation.typeName,
                style: const TextStyle(fontSize: 9, color: Colors.blue),
              ),
            ),
            const SizedBox(width: 4),
            // ID
            Text(
              'ID:${conversation.id}',
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
            ),
            const SizedBox(width: 4),
            // 成员数
            Text(
              '${conversation.memberCount}人',
              style: TextStyle(fontSize: 10, color: Colors.grey[600]),
            ),
            // 禁言状态
            if (conversation.muteAll) ...[
              const SizedBox(width: 4),
              Icon(Icons.volume_off, size: 12, color: Colors.orange[700]),
            ],
            if (conversation.myMuted) ...[
              const SizedBox(width: 4),
              Icon(Icons.mic_off, size: 12, color: Colors.red[400]),
            ],
          ],
        ),
        trailing: isSelected
            ? Icon(
                Icons.check_circle,
                color: Theme.of(context).colorScheme.primary,
                size: 20,
              )
            : const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }
}
