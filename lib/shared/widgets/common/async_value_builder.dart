import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_localizations.dart';
import '../../../core/utils/error_utils.dart';
import 'loading_widget.dart';

/// 通用 AsyncValue 构建器
///
/// 封装 Riverpod AsyncValue 的 loading/error/data 三态处理，
/// 提供统一的加载、错误、重试体验。
///
/// 使用示例:
/// ```dart
/// AsyncValueBuilder<List<Message>>(
///   value: ref.watch(messagesProvider),
///   onRetry: () => ref.invalidate(messagesProvider),
///   builder: (messages) => MessageList(messages: messages),
/// )
/// ```
class AsyncValueBuilder<T> extends StatelessWidget {
  /// AsyncValue 数据源
  final AsyncValue<T> value;

  /// 数据加载成功时的构建器
  final Widget Function(T data) builder;

  /// 自定义加载中组件（默认居中小转轮）
  final Widget? loading;

  /// 自定义错误构建器（默认使用 AppErrorWidget）
  final Widget Function(Object error, StackTrace? stackTrace)? errorBuilder;

  /// 重试回调（传入则显示重试按钮）
  final VoidCallback? onRetry;

  /// 加载中提示文字
  final String? loadingMessage;

  /// 错误标题（默认使用 l10n.loadFailed）
  final String? errorTitle;

  /// 是否在刷新时保留旧数据显示（skipLoadingOnRefresh）
  ///
  /// 默认 true：刷新时继续显示旧数据，避免闪烁
  final bool skipLoadingOnRefresh;

  const AsyncValueBuilder({
    super.key,
    required this.value,
    required this.builder,
    this.loading,
    this.errorBuilder,
    this.onRetry,
    this.loadingMessage,
    this.errorTitle,
    this.skipLoadingOnRefresh = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return value.when(
      skipLoadingOnRefresh: skipLoadingOnRefresh,
      data: builder,
      loading: () => loading ?? LoadingWidget(message: loadingMessage),
      error: (error, stackTrace) {
        if (errorBuilder != null) {
          return errorBuilder!(error, stackTrace);
        }
        return _buildDefaultError(context, error, l10n);
      },
    );
  }

  Widget _buildDefaultError(
    BuildContext context,
    Object error,
    AppLocalizations l10n,
  ) {
    final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);

    return AppErrorWidget(
      message: errorTitle != null ? '$errorTitle\n$message' : message,
      onRetry: onRetry,
      rawError: error, // Debug 模式显示原始错误
    );
  }
}

/// AsyncValueBuilder 的 Sliver 版本
///
/// 用于 CustomScrollView 中的 AsyncValue 处理
class SliverAsyncValueBuilder<T> extends StatelessWidget {
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final Widget? loading;
  final Widget Function(Object error, StackTrace? stackTrace)? errorBuilder;
  final VoidCallback? onRetry;
  final String? loadingMessage;
  final String? errorTitle;
  final bool skipLoadingOnRefresh;

  const SliverAsyncValueBuilder({
    super.key,
    required this.value,
    required this.builder,
    this.loading,
    this.errorBuilder,
    this.onRetry,
    this.loadingMessage,
    this.errorTitle,
    this.skipLoadingOnRefresh = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return value.when(
      skipLoadingOnRefresh: skipLoadingOnRefresh,
      data: builder,
      loading: () => SliverFillRemaining(
        hasScrollBody: false,
        child: loading ?? LoadingWidget(message: loadingMessage),
      ),
      error: (error, stackTrace) {
        if (errorBuilder != null) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: errorBuilder!(error, stackTrace),
          );
        }
        return SliverFillRemaining(
          hasScrollBody: false,
          child: _buildDefaultError(context, error, l10n),
        );
      },
    );
  }

  Widget _buildDefaultError(
    BuildContext context,
    Object error,
    AppLocalizations l10n,
  ) {
    final message = ErrorUtils.extractMessage(error, fallback: l10n.networkError);

    return AppErrorWidget(
      message: errorTitle != null ? '$errorTitle\n$message' : message,
      onRetry: onRetry,
      rawError: error, // Debug 模式显示原始错误
    );
  }
}
