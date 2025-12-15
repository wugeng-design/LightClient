/// 会话列表状态视图
///
/// Phase 11: 会话列表空状态、错误状态、未连接状态
import 'package:flutter/material.dart';

import '../../theme/im_design_tokens.dart';

/// 会话列表空状态视图
class ConversationListEmptyState extends StatelessWidget {
  const ConversationListEmptyState({
    super.key,
    required this.colors,
  });

  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            '暂无会话',
            style: TextStyle(
              fontSize: 18,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '发起新对话开始聊天',
            style: TextStyle(
              fontSize: 14,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// 会话列表错误状态视图
class ConversationListErrorState extends StatelessWidget {
  const ConversationListErrorState({
    super.key,
    required this.error,
    required this.colors,
    this.onRetry,
  });

  final Object error;
  final ImColorScheme colors;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    // 数据库未初始化（IM 未连接）时显示未连接状态
    if (error is StateError && error.toString().contains('数据库未初始化')) {
      return ConversationListNotConnectedState(colors: colors);
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            '加载失败',
            style: TextStyle(
              fontSize: 18,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error.toString(),
            style: TextStyle(
              fontSize: 14,
              color: colors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重新加载'),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 会话列表未连接状态视图
class ConversationListNotConnectedState extends StatelessWidget {
  const ConversationListNotConnectedState({
    super.key,
    required this.colors,
  });

  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.chat_bubble_outline,
            size: 64,
            color: colors.textTertiary,
          ),
          const SizedBox(height: 16),
          Text(
            '请先连接 IM',
            style: TextStyle(
              fontSize: 16,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
