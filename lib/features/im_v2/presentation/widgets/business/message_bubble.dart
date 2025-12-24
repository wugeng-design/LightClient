/// 消息气泡组件
///
/// Phase 12.2: 基础消息气泡
/// Phase 12.3: 使用 flutter_chat_ui 替换
///
/// 功能:
/// - 区分发送/接收消息样式
/// - 显示消息状态（发送中/已发送/已读/失败）
/// - 显示时间
/// - 支持长按菜单（Phase 13）
import 'package:flutter/material.dart';

import '../../../domain/entities/im_message.dart';
import '../../theme/im_design_tokens.dart';

/// 消息气泡
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.onLongPress,
    this.onTap,
  });

  /// 消息实体
  final ImMessage message;

  /// 长按回调（用于显示菜单）
  final VoidCallback? onLongPress;

  /// 点击回调
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final isSentByMe = message.isSentByMe;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            isSentByMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          GestureDetector(
            onLongPress: onLongPress,
            onTap: onTap,
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.7,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isSentByMe
                    ? colors.messageBubbleSent
                    : colors.messageBubbleReceived,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 消息内容
                  Text(
                    message.displayBody,
                    style: TextStyle(
                      color: isSentByMe ? Colors.black87 : colors.textPrimary,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // 时间和状态
                  _buildFooter(colors, isSentByMe),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建底部（时间 + 状态）
  Widget _buildFooter(ImColorScheme colors, bool isSentByMe) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _formatTime(message.timestamp),
          style: TextStyle(
            color: isSentByMe ? Colors.black45 : colors.textTertiary,
            fontSize: 11,
          ),
        ),
        if (isSentByMe) ...[
          const SizedBox(width: 4),
          _buildStatusIcon(message.status, colors),
        ],
      ],
    );
  }

  /// 构建消息状态图标
  Widget _buildStatusIcon(MessageStatus status, ImColorScheme colors) {
    IconData icon;
    Color color;

    switch (status) {
      case MessageStatus.sending:
        return SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: Colors.black45,
          ),
        );
      case MessageStatus.sent:
        icon = Icons.check;
        color = Colors.black45;
        break;
      case MessageStatus.delivered:
        icon = Icons.done_all;
        color = Colors.black45;
        break;
      case MessageStatus.read:
        icon = Icons.done_all;
        color = colors.primary;
        break;
      case MessageStatus.failed:
        icon = Icons.error_outline;
        color = colors.error;
        break;
      case MessageStatus.pendingSend:
        // 待发送状态：显示等待图标
        return SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            color: Colors.orange,
          ),
        );
    }

    return Icon(icon, size: 14, color: color);
  }

  /// 格式化时间
  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
