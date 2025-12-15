/// 输入预览条组件
///
/// 包含：
/// - EditingPreviewBar: 编辑模式预览条
/// - ReplyPreviewBar: 回复模式预览条
library;

import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../theme/im_design_tokens.dart';
import 'message_input_models.dart';

/// 编辑预览条
///
/// 显示正在编辑的消息预览
class EditingPreviewBar extends StatelessWidget {
  const EditingPreviewBar({
    super.key,
    required this.editingMessage,
    required this.onCancel,
  });

  final EditingMessageInfo editingMessage;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        border: Border(
          bottom: BorderSide(color: colors.divider, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          // 编辑指示条
          Container(
            width: 4,
            height: 32,
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          // 编辑信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppLocalizations.of(context).editMessage,
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  editingMessage.originalText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          // 关闭按钮
          _CloseButton(onTap: onCancel, colors: colors),
        ],
      ),
    );
  }
}

/// 回复预览条
///
/// 显示正在回复的消息预览
class ReplyPreviewBar extends StatelessWidget {
  const ReplyPreviewBar({
    super.key,
    required this.replyingMessage,
    required this.onCancel,
  });

  final ReplyingMessageInfo replyingMessage;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceVariant,
        border: Border(
          bottom: BorderSide(color: colors.divider, width: 0.5),
        ),
      ),
      child: Row(
        children: [
          // 回复指示条
          Container(
            width: 4,
            height: 32,
            decoration: BoxDecoration(
              color: colors.textSecondary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          // 回复信息
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  AppLocalizations.of(context).replyTo(replyingMessage.senderName),
                  style: TextStyle(
                    color: colors.primary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  replyingMessage.messageBody,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.textSecondary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          // 关闭按钮
          _CloseButton(onTap: onCancel, colors: colors),
        ],
      ),
    );
  }
}

/// 关闭按钮（内部组件）
class _CloseButton extends StatelessWidget {
  const _CloseButton({
    required this.onTap,
    required this.colors,
  });

  final VoidCallback onTap;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(
          Icons.close,
          size: 20,
          color: colors.textSecondary,
        ),
      ),
    );
  }
}
