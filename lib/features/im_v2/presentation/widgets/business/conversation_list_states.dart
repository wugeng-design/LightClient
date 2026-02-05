/// 会话列表状态视图
///
/// Phase 11: 会话列表空状态、错误状态、未连接状态
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../core/utils/error_utils.dart';
import '../../../../../shared/widgets/common/loading_widget.dart';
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
    final l10n = AppLocalizations.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            EmptyStateAssets.emptyNotifications,
            width: 114,
            height: 114,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.imNoConversations,
            style: TextStyle(
              fontSize: 18,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.imStartNewChat,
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
    final l10n = AppLocalizations.of(context);

    // 数据库未初始化（IM 未连接）时显示未连接状态
    if (error is StateError && error.toString().contains('数据库未初始化')) {
      return ConversationListNotConnectedState(colors: colors);
    }

    // 使用 ErrorUtils 提取用户友好的错误消息
    // Release 模式会隐藏技术细节
    final errorMessage = ErrorUtils.extractMessage(
      error,
      fallback: l10n.imLoadFailed,
    );

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            EmptyStateAssets.pageLoadFailure,
            width: 114,
            height: 114,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.imLoadFailed,
            style: TextStyle(
              fontSize: 18,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              errorMessage,
              style: TextStyle(
                fontSize: 14,
                color: colors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.imReload),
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
    final l10n = AppLocalizations.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            EmptyStateAssets.emptyNotifications,
            width: 114,
            height: 114,
            fit: BoxFit.contain,
          ),
          const SizedBox(height: 16),
          Text(
            l10n.imPleaseConnectFirst,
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

/// 会话列表同步中状态视图
///
/// 🔧 优化：新装 App 时，同步过程中显示此状态
/// 而不是显示"暂无会话"，避免用户困惑
class ConversationListSyncingState extends StatelessWidget {
  const ConversationListSyncingState({
    super.key,
    required this.colors,
  });

  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            l10n.syncingMessages,
            style: TextStyle(
              fontSize: 16,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.firstLoginSyncHint,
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

/// 会话列表骨架屏
///
/// 数据加载中时显示占位内容，避免白屏
class ConversationListSkeleton extends StatelessWidget {
  const ConversationListSkeleton({
    super.key,
    required this.colors,
    this.itemCount = 10,
  });

  final ImColorScheme colors;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      separatorBuilder: (context, index) => Divider(
        height: 1,
        thickness: 1,
        color: colors.divider,
      ),
      itemBuilder: (context, index) => _ConversationSkeletonTile(colors: colors),
    );
  }
}

/// 单个会话骨架项
class _ConversationSkeletonTile extends StatelessWidget {
  const _ConversationSkeletonTile({required this.colors});

  final ImColorScheme colors;

  @override
  Widget build(BuildContext context) {
    // 使用 surfaceVariant 作为骨架颜色
    final shimmerColor = colors.surfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          // 头像占位
          _SkeletonBox(
            width: 48,
            height: 48,
            borderRadius: 24,
            color: shimmerColor,
          ),
          const SizedBox(width: 12),
          // 文本占位
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // 名称
                    Expanded(
                      child: _SkeletonBox(
                        width: 120,
                        height: 16,
                        borderRadius: 4,
                        color: shimmerColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // 时间
                    _SkeletonBox(
                      width: 40,
                      height: 12,
                      borderRadius: 4,
                      color: shimmerColor,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // 最后消息
                _SkeletonBox(
                  width: double.infinity,
                  height: 14,
                  borderRadius: 4,
                  color: shimmerColor,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 骨架占位框
class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    required this.width,
    required this.height,
    required this.borderRadius,
    required this.color,
  });

  final double width;
  final double height;
  final double borderRadius;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}
