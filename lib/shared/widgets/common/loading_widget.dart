import 'package:flutter/material.dart';

import '../../../core/i18n/app_localizations.dart';

/// 通用加载组件
class LoadingWidget extends StatelessWidget {
  final String? message;
  final double size;
  final Color? color;

  const LoadingWidget({super.key, this.message, this.size = 24.0, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              strokeWidth: 2.0,
              valueColor: AlwaysStoppedAnimation<Color>(color ?? theme.primaryColor),
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(message!, style: TextStyle(color: theme.textTheme.bodyMedium?.color, fontSize: 14)),
          ],
        ],
      ),
    );
  }
}

/// 通用错误组件
///
/// 用于显示加载失败等错误状态，支持重试按钮
/// 注意：命名为 AppErrorWidget 避免与 Flutter 内置 ErrorWidget 冲突
class AppErrorWidget extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  final IconData? icon;
  final String? retryText;

  const AppErrorWidget({
    super.key,
    required this.message,
    this.onRetry,
    this.icon,
    this.retryText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon ?? Icons.error_outline, size: 64, color: theme.colorScheme.error.withValues(alpha: 0.7)),
            const SizedBox(height: 16),
            Text(
              message,
              style: TextStyle(color: theme.textTheme.bodyMedium?.color, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(retryText ?? l10n.retry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 保留旧名称的别名，标记为废弃
@Deprecated('使用 AppErrorWidget 代替，避免与 Flutter 内置 ErrorWidget 冲突')
typedef ErrorWidget = AppErrorWidget;

/// 通用空状态组件
class EmptyWidget extends StatelessWidget {
  final String message;
  final IconData? icon;
  final Widget? action;

  const EmptyWidget({super.key, required this.message, this.icon, this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon ?? Icons.inbox_outlined, size: 64, color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(
              message,
              style: TextStyle(color: theme.textTheme.bodyMedium?.color, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}
