/// 撤回消息气泡组件
///
/// Phase 14: 撤回消息显示为居中系统消息样式
/// Phase 24: 支持"重新编辑"功能（5分钟内可重新编辑）
///
/// 设计说明：
/// - 撤回消息显示为居中的系统消息样式
/// - 自己撤回的消息显示"重新编辑"链接
/// - 点击"重新编辑"时异步查询 RetractedOriginals 表
/// - 超过5分钟后原内容自动清理，"重新编辑"不再可用
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../theme/im_design_tokens.dart';

/// 撤回消息气泡
///
/// 显示为居中的系统消息样式：
/// - 自己撤回：显示"你撤回了一条消息"+"重新编辑"
/// - 对方撤回：显示"对方撤回了一条消息"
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
    final displayText = isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: isSentByMe && onReEdit != null
            ? _buildWithReEdit(colors, displayText)
            : _buildTextOnly(colors, displayText),
      ),
    );
  }

  /// 构建纯文本样式（不可重新编辑）
  Widget _buildTextOnly(ImColorScheme colors, String displayText) {
    return Text(
      displayText,
      style: TextStyle(
        color: colors.textTertiary,
        fontSize: 12,
      ),
    );
  }

  /// 构建带"重新编辑"的样式
  Widget _buildWithReEdit(ImColorScheme colors, String displayText) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: displayText,
            style: TextStyle(
              color: colors.textTertiary,
              fontSize: 12,
            ),
          ),
          const TextSpan(text: ' '),
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: GestureDetector(
              onTap: () => onReEdit?.call(message.id),
              child: Text(
                '重新编辑',
                style: TextStyle(
                  color: colors.primary,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
