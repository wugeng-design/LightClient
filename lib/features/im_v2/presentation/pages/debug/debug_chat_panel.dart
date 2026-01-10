/// Debug 聊天面板组件
///
/// 显示当前会话的消息列表和输入框
library;

import 'package:flutter/material.dart';

import 'package:arise_edx/features/im_v2/domain/entities/chat_state.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/conversation/transient_state_provider.dart';

/// 聊天面板组件
class DebugChatPanel extends StatelessWidget {
  const DebugChatPanel({
    super.key,
    required this.currentConversation,
    required this.messages,
    required this.transientState,
    required this.scrollController,
    required this.messageController,
    required this.onSendMessage,
  });

  final String? currentConversation;
  final List<ImMessage> messages;
  final ImTransientState transientState;
  final ScrollController scrollController;
  final TextEditingController messageController;
  final VoidCallback onSendMessage;

  @override
  Widget build(BuildContext context) {
    if (currentConversation == null) {
      return const Center(child: Text('选择或创建一个会话'));
    }

    final chatState = transientState.getChatState(currentConversation!);
    final presence = transientState.getPresence(currentConversation!);

    return Column(
      children: [
        _buildHeader(chatState, presence),
        Expanded(
          child: ListView.builder(
            controller: scrollController,
            padding: const EdgeInsets.all(8),
            itemCount: messages.length,
            itemBuilder: (context, index) => _buildMessageItem(messages[index]),
          ),
        ),
        _buildInputBar(),
      ],
    );
  }

  Widget _buildHeader(ChatState? chatState, dynamic presence) {
    return Container(
      padding: const EdgeInsets.all(8),
      color: Colors.grey[100],
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  currentConversation!,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Row(
                  children: [
                    if (presence != null) ...[
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: presence.isOnline ? Colors.green : Colors.grey,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        presence.show ?? 'online',
                        style: const TextStyle(fontSize: 11),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (chatState != null)
                      Text(
                        chatState == ChatState.composing
                            ? '正在输入...'
                            : chatState.tagName,
                        style: TextStyle(
                          fontSize: 11,
                          color: chatState == ChatState.composing
                              ? Colors.blue
                              : Colors.grey,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(ImMessage msg) {
    final isSent = msg.isSentByMe;

    return Align(
      alignment: isSent ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSent ? Colors.blue[100] : Colors.grey[200],
          borderRadius: BorderRadius.circular(12),
        ),
        constraints: const BoxConstraints(maxWidth: 300),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(msg.body),
            const SizedBox(height: 2),
            Text(
              '${msg.timestamp.hour}:${msg.timestamp.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: messageController,
              decoration: const InputDecoration(
                hintText: '输入消息...',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => onSendMessage(),
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: onSendMessage,
            child: const Text('发送'),
          ),
        ],
      ),
    );
  }
}
