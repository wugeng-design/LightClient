import 'package:flutter/material.dart';

import '../../../core/config/dist_config.dart';
import '../../../core/i18n/app_localizations.dart';

/// 空状态类型枚举
enum EmptyStateType {
  /// 系统异常
  systemError,

  /// 页面加载失败
  pageLoadFailure,

  /// 服务器异常
  serverError,

  /// 网络错误
  networkError,

  /// 内容访问错误
  contentAccessError,

  /// 无访问权限
  noPermission,

  /// 消息通知为空
  emptyNotifications,

  /// 学习记录为空
  emptyLearningRecords,

  /// 课程列表为空
  emptyCourseList,

  /// 通用空状态
  empty,
}

/// 空状态图片资源路径
class EmptyStateAssets {
  static const String _basePath = 'assets/workspace_icons';

  static const String systemError = '$_basePath/empty_system_error.png';
  static const String pageLoadFailure = '$_basePath/empty_page_load_failure.png';
  static const String serverError = '$_basePath/empty_server_error.png';
  static const String networkError = 'assets/images/empty_network_error.png';
  static const String contentAccessError = '$_basePath/empty_content_access.png';
  static const String noPermission = '$_basePath/empty_no_permission.png';
  static const String emptyNotifications = '$_basePath/empty_notifications.png';
  static const String emptyLearningRecords = '$_basePath/empty_learning_records.png';
  static const String emptyCourseList = '$_basePath/empty_course_list.png';

  /// 根据类型获取对应的图片路径
  static String? getAssetPath(EmptyStateType type) {
    switch (type) {
      case EmptyStateType.systemError:
        return systemError;
      case EmptyStateType.pageLoadFailure:
        return pageLoadFailure;
      case EmptyStateType.serverError:
        return serverError;
      case EmptyStateType.networkError:
        return networkError;
      case EmptyStateType.contentAccessError:
        return contentAccessError;
      case EmptyStateType.noPermission:
        return noPermission;
      case EmptyStateType.emptyNotifications:
        return emptyNotifications;
      case EmptyStateType.emptyLearningRecords:
        return emptyLearningRecords;
      case EmptyStateType.emptyCourseList:
        return emptyCourseList;
      case EmptyStateType.empty:
        return null;
    }
  }
}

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
///
/// Debug 模式下会额外显示原始错误信息区域，便于开发者：
/// - 确认用户看到的是友好消息
/// - 查看详细错误便于调试
/// - 识别未经 ErrorUtils 处理的错误
class AppErrorWidget extends StatefulWidget {
  /// 用户友好的错误消息（Release 和 Debug 都显示）
  final String message;

  /// 重试回调
  final VoidCallback? onRetry;

  /// 自定义图标（与 imageAsset 互斥，优先使用 imageAsset）
  final IconData? icon;

  /// 自定义图片资源路径（优先于 icon）
  final String? imageAsset;

  /// 空状态类型（如果指定，会自动使用对应的图片）
  final EmptyStateType? stateType;

  /// 自定义重试按钮文字
  final String? retryText;

  /// 原始错误对象（Debug 模式显示详情）
  final Object? rawError;

  /// 图片尺寸
  final double imageSize;

  const AppErrorWidget({
    super.key,
    required this.message,
    this.onRetry,
    this.icon,
    this.imageAsset,
    this.stateType,
    this.retryText,
    this.rawError,
    this.imageSize = 160,
  });

  @override
  State<AppErrorWidget> createState() => _AppErrorWidgetState();
}

class _AppErrorWidgetState extends State<AppErrorWidget> {
  bool _isDebugExpanded = false;

  /// 获取要显示的图片路径
  String? get _effectiveImageAsset {
    if (widget.imageAsset != null) return widget.imageAsset;
    if (widget.stateType != null) {
      return EmptyStateAssets.getAssetPath(widget.stateType!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final imagePath = _effectiveImageAsset;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 优先显示图片，否则显示图标
            if (imagePath != null)
              Image.asset(
                imagePath,
                width: widget.imageSize,
                height: widget.imageSize,
                fit: BoxFit.contain,
              )
            else
              Icon(
                widget.icon ?? Icons.error_outline,
                size: 64,
                color: theme.colorScheme.error.withValues(alpha: 0.7),
              ),
            const SizedBox(height: 16),
            Text(
              widget.message,
              style: TextStyle(
                color: theme.textTheme.bodyMedium?.color,
                fontSize: 16,
              ),
              textAlign: TextAlign.center,
            ),
            if (widget.onRetry != null) ...[
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: widget.onRetry,
                icon: const Icon(Icons.refresh, size: 18),
                label: Text(widget.retryText ?? l10n.retry),
              ),
            ],
            // 内部测试模式显示原始错误详情
            if (DistConfig.isInternalDist && widget.rawError != null) ...[
              const SizedBox(height: 24),
              _buildDebugSection(theme),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDebugSection(ThemeData theme) {
    final errorText = widget.rawError.toString();

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题栏（可点击展开/收起）
          InkWell(
            onTap: () => setState(() => _isDebugExpanded = !_isDebugExpanded),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.bug_report,
                    size: 16,
                    color: Colors.orange.shade700,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'DEBUG ONLY',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade700,
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _isDebugExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: Colors.orange.shade700,
                  ),
                ],
              ),
            ),
          ),
          // 错误详情（可展开）
          if (_isDebugExpanded) ...[
            Divider(height: 1, color: Colors.orange.withValues(alpha: 0.3)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                errorText,
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: theme.textTheme.bodySmall?.color,
                ),
              ),
            ),
          ],
        ],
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

  /// 自定义图标（与 imageAsset 互斥，优先使用 imageAsset）
  final IconData? icon;

  /// 自定义图片资源路径（优先于 icon）
  final String? imageAsset;

  /// 空状态类型（如果指定，会自动使用对应的图片）
  final EmptyStateType? stateType;

  /// 图片尺寸
  final double imageSize;

  final Widget? action;

  const EmptyWidget({
    super.key,
    required this.message,
    this.icon,
    this.imageAsset,
    this.stateType,
    this.imageSize = 160,
    this.action,
  });

  /// 获取要显示的图片路径
  String? get _effectiveImageAsset {
    if (imageAsset != null) return imageAsset;
    if (stateType != null) {
      return EmptyStateAssets.getAssetPath(stateType!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imagePath = _effectiveImageAsset;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 优先显示图片，否则显示图标
            if (imagePath != null)
              Image.asset(
                imagePath,
                width: imageSize,
                height: imageSize,
                fit: BoxFit.contain,
              )
            else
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
