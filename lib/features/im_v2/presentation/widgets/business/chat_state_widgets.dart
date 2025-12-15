/// 聊天状态 Widget（空状态、错误状态）
///
/// Phase 12: 聊天核心功能
///
/// 提取自 ChatDetailPage，保持单文件 < 300 行
import 'package:flutter/material.dart';
import '../../theme/im_design_tokens.dart';

/// 空消息状态
class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({super.key, required this.colors});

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
            '暂无消息',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '发送一条消息开始聊天吧',
            style: TextStyle(
              color: colors.textTertiary,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

/// 错误状态
class ChatErrorState extends StatelessWidget {
  const ChatErrorState({
    super.key,
    required this.error,
    required this.colors,
  });

  final Object error;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: 64,
            color: colors.error,
          ),
          const SizedBox(height: 16),
          Text(
            '加载失败',
            style: TextStyle(
              color: colors.textPrimary,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error.toString(),
            style: TextStyle(
              color: colors.textTertiary,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// 滚动到底部按钮
class ScrollToBottomButton extends StatelessWidget {
  const ScrollToBottomButton({
    super.key,
    required this.animation,
    required this.onPressed,
    required this.colors,
  });

  final Animation<double> animation;
  final VoidCallback onPressed;
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      bottom: 16,
      right: 16,
      child: FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: animation,
          child: FloatingActionButton.small(
            onPressed: onPressed,
            backgroundColor: colors.surface,
            elevation: 4,
            child: Icon(
              Icons.keyboard_arrow_down,
              color: colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
