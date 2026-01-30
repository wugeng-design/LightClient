/// 聊天状态 Widget（空状态、错误状态）
///
/// Phase 12: 聊天核心功能
///
/// 提取自 ChatDetailPage，保持单文件 < 300 行
import 'package:flutter/material.dart';
import '../../../../../shared/widgets/common/loading_widget.dart';
import '../../theme/im_design_tokens.dart';

/// 空消息状态
class ChatEmptyState extends StatelessWidget {
  const ChatEmptyState({
    super.key,
    required this.colors,
    this.showSubtitle = true,
  });

  final ImColorScheme colors;

  /// 是否显示副标题（"发送一条消息开始聊天吧"）
  ///
  /// 公告群等不允许普通用户发送消息的会话应设为 false
  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            EmptyStateAssets.emptyNotifications,
            width: 160,
            height: 160,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 16),
          Text(
            '暂无消息',
            style: TextStyle(
              color: colors.textSecondary,
              fontSize: 16,
            ),
          ),
          if (showSubtitle) ...[
            const SizedBox(height: 8),
            Text(
              '发送一条消息开始聊天吧',
              style: TextStyle(
                color: colors.textTertiary,
                fontSize: 14,
              ),
            ),
          ],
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
          Image.asset(
            EmptyStateAssets.pageLoadFailure,
            width: 160,
            height: 160,
            fit: BoxFit.contain,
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

/// 渲染错误状态（带返回按钮）
///
/// 当消息列表渲染失败时显示，提供返回按钮让用户退出聊天页面
class ChatRenderErrorState extends StatelessWidget {
  const ChatRenderErrorState({
    super.key,
    required this.colors,
    required this.onBack,
    this.error,
  });

  final ImColorScheme colors;
  final VoidCallback onBack;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              EmptyStateAssets.systemError,
              width: 160,
              height: 160,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 16),
            Text(
              '消息加载异常',
              style: TextStyle(
                color: colors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '页面渲染出现问题，请返回重试',
              style: TextStyle(
                color: colors.textSecondary,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
              label: const Text('返回'),
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
            ),
          ],
        ),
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

// ===========================================================================
// Phase 3: 服务器历史消息加载
// ===========================================================================

/// 加载更多服务器历史消息按钮
///
/// Phase 3 MAM Catchup 增强：
/// 当本地消息耗尽但服务器还有更多历史消息时显示
///
/// 显示在消息列表顶部，点击后触发 MAM 同步加载更多历史
///
/// 使用示例：
/// ```dart
/// if (shouldShowLoadMoreFromServer) {
///   LoadMoreFromServerButton(
///     isLoading: isLoadingFromServer,
///     onPressed: loadMoreFromServer,
///     colors: ImDesignTokens.colorSchemeOf(context),
///   );
/// }
/// ```
class LoadMoreFromServerButton extends StatelessWidget {
  const LoadMoreFromServerButton({
    super.key,
    required this.isLoading,
    required this.onPressed,
    required this.colors,
  });

  /// 是否正在加载
  final bool isLoading;

  /// 点击回调
  final VoidCallback? onPressed;

  /// 颜色方案
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      child: Center(
        child: isLoading
            ? _buildLoadingState()
            : _buildIdleState(),
      ),
    );
  }

  Widget _buildLoadingState() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '正在加载历史消息...',
          style: TextStyle(
            color: colors.textSecondary,
            fontSize: 13,
          ),
        ),
      ],
    );
  }

  Widget _buildIdleState() {
    return TextButton.icon(
      onPressed: onPressed,
      icon: Icon(
        Icons.history,
        size: 18,
        color: colors.primary,
      ),
      label: Text(
        '加载更多历史消息',
        style: TextStyle(
          color: colors.primary,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: colors.primary.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        backgroundColor: colors.primary.withValues(alpha: 0.05),
      ),
    );
  }
}

/// 服务器历史消息提示横幅
///
/// Phase 3 MAM Catchup 增强：
/// 显示在消息列表顶部的横幅提示，告知用户服务器还有更多历史
///
/// 相比按钮更醒目，适合首次提示场景
class LoadMoreFromServerBanner extends StatelessWidget {
  const LoadMoreFromServerBanner({
    super.key,
    required this.isLoading,
    required this.onPressed,
    required this.onDismiss,
    required this.colors,
  });

  /// 是否正在加载
  final bool isLoading;

  /// 点击加载回调
  final VoidCallback? onPressed;

  /// 点击关闭回调（可为 null 表示不显示关闭按钮）
  final VoidCallback? onDismiss;

  /// 颜色方案
  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_download_outlined,
            size: 20,
            color: colors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '服务器还有更多历史消息',
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '点击加载更早的聊天记录',
                  style: TextStyle(
                    color: colors.textTertiary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (isLoading)
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
              ),
            )
          else ...[
            TextButton(
              onPressed: onPressed,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                '加载',
                style: TextStyle(
                  color: colors.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onDismiss != null)
              IconButton(
                onPressed: onDismiss,
                icon: Icon(
                  Icons.close,
                  size: 18,
                  color: colors.textTertiary,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(
                  minWidth: 24,
                  minHeight: 24,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
