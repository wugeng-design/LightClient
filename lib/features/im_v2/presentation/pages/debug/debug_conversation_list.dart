/// Debug 会话列表组件
///
/// 显示会话列表，支持添加新会话和选择会话
library;

import 'package:flutter/material.dart';

import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/transient_state_provider.dart';

/// 会话列表组件
class DebugConversationList extends StatelessWidget {
  const DebugConversationList({
    super.key,
    required this.conversations,
    required this.currentConversation,
    required this.transientState,
    required this.newConversationController,
    required this.onAddConversation,
    required this.onSelectConversation,
  });

  final List<String> conversations;
  final String? currentConversation;
  final ImTransientState transientState;
  final TextEditingController newConversationController;
  final VoidCallback onAddConversation;
  final ValueChanged<String> onSelectConversation;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildAddConversationBar(),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: conversations.length,
            itemBuilder: (context, index) {
              final conversationBareJid = conversations[index];
              return _buildConversationTile(conversationBareJid);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAddConversationBar() {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: newConversationController,
              decoration: const InputDecoration(
                hintText: 'JID',
                isDense: true,
                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(),
              ),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 20),
            onPressed: onAddConversation,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildConversationTile(String conversationBareJid) {
    final isSelected = currentConversation != null &&
        JidHelper.equalsBareJid(conversationBareJid, currentConversation!);
    final isTyping = transientState.isTyping(conversationBareJid);
    final presence = transientState.getPresence(conversationBareJid);
    final isOnline = presence?.isOnline ?? false;

    return ListTile(
      dense: true,
      selected: isSelected,
      selectedTileColor: Colors.blue.withValues(alpha: 0.1),
      leading: Stack(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: Colors.grey[300],
            child: Text(
              (JidHelper.getJidLocalpart(conversationBareJid) ?? conversationBareJid).substring(0, 1).toUpperCase(),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: isOnline ? Colors.green : Colors.grey,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
            ),
          ),
        ],
      ),
      title: Text(
        JidHelper.getJidLocalpart(conversationBareJid) ?? conversationBareJid,
        style: const TextStyle(fontSize: 13),
      ),
      subtitle: isTyping
          ? const Text(
              '正在输入...',
              style: TextStyle(fontSize: 10, color: Colors.blue),
            )
          : Text(
              conversationBareJid,
              style: const TextStyle(fontSize: 10),
              overflow: TextOverflow.ellipsis,
            ),
      onTap: () => onSelectConversation(conversationBareJid),
    );
  }
}
