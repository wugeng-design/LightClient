/// 撤回消息气泡组件
///
/// Phase 14: 撤回消息显示
/// Phase 24: 支持"重新编辑"功能（5分钟内可重新编辑）
///
/// 设计说明：
/// - 撤回消息显示为居中的系统消息样式，不显示头像和昵称
/// - 显示格式："XXX撤回了一条消息"
/// - 自己撤回的消息可点击"重新编辑"
/// - 超过5分钟后原内容自动清理，"重新编辑"不再可用
import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../../../../core/i18n/app_localizations.dart';
import '../../../theme/im_design_tokens.dart';
import '../../../theme/message_styles.dart';

/// 撤回消息气泡
///
/// 显示为居中的系统消息样式（不显示头像和昵称）：
/// - 显示格式："XXX撤回了一条消息"
/// - 自己撤回：可点击"重新编辑"
/// - 对方撤回：仅显示撤回提示
///
/// 支持所有消息类型（TextMessage、ImageMessage 等）
class RetractedMessageBubble extends StatelessWidget {
  const RetractedMessageBubble({
    super.key,
    required this.message,
    required this.isSentByMe,
    this.senderDisplayName,
    this.onReEdit,
  });

  /// 消息对象（支持所有消息类型）
  final chat_core.Message message;

  /// 是否是自己发送的消息
  final bool isSentByMe;

  /// 发送者显示名称（用于显示"XXX撤回了一条消息"）
  final String? senderDisplayName;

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
    final l10n = AppLocalizations.of(context);

    // 构建撤回消息文案
    final String retractText;
    if (isSentByMe) {
      retractText = l10n.youRecalledMessage;
    } else if (senderDisplayName != null && senderDisplayName!.isNotEmpty) {
      retractText = l10n.recalledMessageWithName(senderDisplayName!);
    } else {
      retractText = l10n.otherRecalledMessage;
    }

    // 显示为居中的系统消息样式
    return Container(
      padding: MessageStyles.systemMessagePadding,
      alignment: Alignment.center,
      child: Container(
        padding: MessageStyles.systemMessageInnerPadding,
        decoration: MessageStyles.systemMessage(
          colors.surfaceVariant.withValues(alpha: 0.5),
        ),
        child: isSentByMe && onReEdit != null
            ? _buildWithReEdit(context, colors, retractText)
            : _buildTextOnly(colors, retractText),
      ),
    );
  }

  /// 构建纯文本样式（不可重新编辑）
  Widget _buildTextOnly(ImColorScheme colors, String text) {
    return Text(
      text,
      style: MessageStyles.systemText(colors.textSecondary),
    );
  }

  /// 构建带"重新编辑"的样式
  Widget _buildWithReEdit(BuildContext context, ImColorScheme colors, String text) {
    final l10n = AppLocalizations.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: MessageStyles.systemText(colors.textSecondary),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => onReEdit?.call(message.id),
          child: Text(
            l10n.reedit,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF3A548C),
            ),
          ),
        ),
      ],
    );
  }
}
