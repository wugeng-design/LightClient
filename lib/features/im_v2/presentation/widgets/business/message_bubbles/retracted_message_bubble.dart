/// 撤回消息气泡组件
///
/// Phase 14: 撤回消息显示
/// Phase 24: 支持"重新编辑"功能（5分钟内可重新编辑）
///
/// 设计说明：
/// - 撤回消息保留头像和昵称，只替换气泡内容
/// - 气泡内显示"消息已撤回"
/// - 自己撤回的消息可点击"重新编辑"
/// - 超过5分钟后原内容自动清理，"重新编辑"不再可用
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../theme/im_design_tokens.dart';

/// 撤回消息气泡
///
/// 显示为普通消息气泡样式（保留头像和昵称）：
/// - 气泡内容：显示"消息已撤回"
/// - 自己撤回：可点击"重新编辑"
/// - 对方撤回：仅显示撤回提示
///
/// 支持所有消息类型（TextMessage、ImageMessage 等）
class RetractedMessageBubble extends StatelessWidget {
  const RetractedMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.onReEdit,
  });

  /// 消息对象（支持所有消息类型）
  final chat_core.Message message;

  /// 是否是自己发送的消息
  final bool isSentByMe;

  /// 重新编辑回调（传递消息ID，由调用方异步查询原内容）
  ///
  /// 调用方需要：
  /// 1. 用 messageId 查询 RetractedOriginals 表
  /// 2. 检查是否在5分钟时限内
  /// 3. 如果有效，将原内容填入输入框
  final void Function(String messageId)? onReEdit;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Container(
      constraints: const BoxConstraints(minWidth: 60),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isSentByMe ? colors.messageBubbleSent : colors.messageBubbleReceived,
        borderRadius: BorderRadius.circular(16),
      ),
      child: isSentByMe && onReEdit != null
          ? _buildWithReEdit(colors)
          : _buildTextOnly(colors),
    );
  }

  /// 构建纯文本样式（不可重新编辑）
  Widget _buildTextOnly(ImColorScheme colors) {
    return Text(
      '消息已撤回',
      style: TextStyle(
        fontSize: 14,
        color: colors.textTertiary,
        fontStyle: FontStyle.italic,
      ),
    );
  }

  /// 构建带"重新编辑"的样式
  Widget _buildWithReEdit(ImColorScheme colors) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '消息已撤回',
          style: TextStyle(
            fontSize: 14,
            color: colors.textTertiary,
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => onReEdit?.call(message.id),
          child: Text(
            '重新编辑',
            style: TextStyle(
              fontSize: 14,
              color: colors.primary,
            ),
          ),
        ),
      ],
    );
  }
}
