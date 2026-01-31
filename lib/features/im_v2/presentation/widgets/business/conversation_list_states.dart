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
            '正在同步消息...',
            style: TextStyle(
              fontSize: 16,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '首次登录需要同步历史数据',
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
