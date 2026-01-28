/// 连接错误分类器
///
/// 将技术性错误信息转换为用户友好的提示
/// 提供操作指导和错误类型区分
library;

import '../../data/infrastructure/xmpp/xmpp_reconnect_manager.dart';

/// 错误类型枚举
///
/// 用于 UI 显示不同样式和图标
enum ConnectionErrorType {
  /// 网络问题（超时、断开等）
  network,

  /// 认证问题（Token 过期、密码错误等）
  authentication,

  /// 服务器问题（维护、过载等）
  server,

  /// 账号冲突（其他设备登录）
  conflict,

  /// 连接不稳定（心跳失败）
  unstable,

  /// 未知错误
  unknown,
}

/// 用户友好的错误信息
class ConnectionErrorInfo {
  /// 错误类型
  final ConnectionErrorType type;

  /// 显示给用户的主要消息
  final String message;

  /// 操作提示（可选）
  final String? hint;

  /// 是否可以点击重试
  final bool canRetry;

  /// 图标名称（用于 UI 显示）
  final String iconName;

  /// 错误码（用于 Debug 模式显示）
  final int? errorCode;

  const ConnectionErrorInfo({
    required this.type,
    required this.message,
    this.hint,
    this.canRetry = true,
    this.iconName = 'wifi_off',
    this.errorCode,
  });
}

/// 连接错误分类器
///
/// 将 DisconnectReason 和错误消息转换为用户友好的提示
class ConnectionErrorClassifier {
  ConnectionErrorClassifier._();

  /// 根据断开原因和错误消息生成用户友好的错误信息
  static ConnectionErrorInfo classify({
    DisconnectReason? reason,
    String? errorMessage,
    int? errorCode,
  }) {
    // 1. 优先根据 DisconnectReason 分类
    if (reason != null) {
      switch (reason) {
        case DisconnectReason.conflict:
          return const ConnectionErrorInfo(
            type: ConnectionErrorType.conflict,
            message: '您的账号在其他设备登录',
            hint: '如需继续使用，请重新登录',
            canRetry: false,
            iconName: 'devices_other',
          );

        case DisconnectReason.authenticationFailed:
          return const ConnectionErrorInfo(
            type: ConnectionErrorType.authentication,
            message: '登录凭证已失效',
            hint: '请重新登录',
            canRetry: false,
            iconName: 'lock_outline',
          );

        case DisconnectReason.serverError:
          return ConnectionErrorInfo(
            type: ConnectionErrorType.server,
            message: '服务器暂时不可用',
            hint: _extractServerHint(errorMessage),
            canRetry: true,
            iconName: 'cloud_off',
          );

        case DisconnectReason.networkError:
          return ConnectionErrorInfo(
            type: ConnectionErrorType.network,
            message: _getNetworkErrorMessage(errorMessage),
            hint: '请检查网络连接',
            canRetry: true,
            iconName: 'wifi_off',
          );

        case DisconnectReason.manual:
          return const ConnectionErrorInfo(
            type: ConnectionErrorType.unknown,
            message: '已断开连接',
            canRetry: true,
            iconName: 'power_settings_new',
          );

        case DisconnectReason.appResumed:
          return const ConnectionErrorInfo(
            type: ConnectionErrorType.network,
            message: '正在恢复连接...',
            canRetry: false,
            iconName: 'sync',
          );

        case DisconnectReason.unknown:
          return ConnectionErrorInfo(
            type: ConnectionErrorType.unknown,
            message: _getUnknownErrorMessage(errorMessage),
            hint: '请点击重试',
            canRetry: true,
            iconName: 'error_outline',
          );
      }
    }

    // 2. 没有 DisconnectReason，根据错误消息推断
    if (errorMessage != null && errorMessage.isNotEmpty) {
      return _classifyFromErrorMessage(errorMessage);
    }

    // 3. 默认：网络连接异常
    return const ConnectionErrorInfo(
      type: ConnectionErrorType.network,
      message: '网络连接异常',
      hint: '点击重试',
      canRetry: true,
      iconName: 'wifi_off',
    );
  }

  /// 根据错误消息推断错误类型
  static ConnectionErrorInfo _classifyFromErrorMessage(String errorMessage) {
    final lower = errorMessage.toLowerCase();

    // Token 过期
    if (lower.contains('token') &&
        (lower.contains('expired') || lower.contains('invalid') || lower.contains('过期'))) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.authentication,
        message: '登录凭证已过期',
        hint: '请重新登录',
        canRetry: false,
        iconName: 'lock_outline',
      );
    }

    // 认证失败
    if (lower.contains('auth') ||
        lower.contains('password') ||
        lower.contains('credential') ||
        lower.contains('not-authorized') ||
        lower.contains('forbidden')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.authentication,
        message: '认证失败',
        hint: '请检查账号密码',
        canRetry: false,
        iconName: 'lock_outline',
      );
    }

    // 连接超时
    if (lower.contains('timeout') || lower.contains('超时')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.network,
        message: '连接超时',
        hint: '网络响应慢，请稍后重试',
        canRetry: true,
        iconName: 'timer_off',
      );
    }

    // 连接被拒绝
    if (lower.contains('refused') || lower.contains('拒绝')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.server,
        message: '连接被拒绝',
        hint: '服务器可能正在维护',
        canRetry: true,
        iconName: 'block',
      );
    }

    // DNS 解析失败
    if (lower.contains('dns') ||
        lower.contains('resolve') ||
        lower.contains('host') && lower.contains('not found')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.network,
        message: '无法解析服务器地址',
        hint: '请检查网络设置',
        canRetry: true,
        iconName: 'dns',
      );
    }

    // TLS/SSL 错误
    if (lower.contains('ssl') ||
        lower.contains('tls') ||
        lower.contains('certificate')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.network,
        message: '安全连接失败',
        hint: '请检查系统时间是否正确',
        canRetry: true,
        iconName: 'security',
      );
    }

    // 服务器维护
    if (lower.contains('503') ||
        lower.contains('maintenance') ||
        lower.contains('维护')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.server,
        message: '服务器维护中',
        hint: '请稍后再试',
        canRetry: true,
        iconName: 'engineering',
      );
    }

    // 服务器过载
    if (lower.contains('overload') || lower.contains('过载')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.server,
        message: '服务器繁忙',
        hint: '请稍后重试',
        canRetry: true,
        iconName: 'speed',
      );
    }

    // 网络不可达
    if (lower.contains('unreachable') ||
        lower.contains('不可达') ||
        lower.contains('no route')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.network,
        message: '网络不可达',
        hint: '请检查网络连接',
        canRetry: true,
        iconName: 'signal_cellular_off',
      );
    }

    // 连接重置
    if (lower.contains('reset') || lower.contains('重置')) {
      return const ConnectionErrorInfo(
        type: ConnectionErrorType.network,
        message: '连接被重置',
        hint: '网络波动，请重试',
        canRetry: true,
        iconName: 'sync_problem',
      );
    }

    // 默认：网络连接异常
    return const ConnectionErrorInfo(
      type: ConnectionErrorType.network,
      message: '网络连接异常',
      hint: '点击重试',
      canRetry: true,
      iconName: 'wifi_off',
    );
  }

  /// 根据网络错误细化消息
  static String _getNetworkErrorMessage(String? errorMessage) {
    if (errorMessage == null || errorMessage.isEmpty) {
      return '网络连接异常';
    }

    final lower = errorMessage.toLowerCase();

    if (lower.contains('timeout')) return '连接超时';
    if (lower.contains('refused')) return '连接被拒绝';
    if (lower.contains('reset')) return '连接被重置';
    if (lower.contains('closed')) return '连接已关闭';
    if (lower.contains('unreachable')) return '网络不可达';

    return '网络连接异常';
  }

  /// 提取服务器错误的提示信息
  static String? _extractServerHint(String? errorMessage) {
    if (errorMessage == null) return '请稍后重试';

    final lower = errorMessage.toLowerCase();

    if (lower.contains('maintenance')) return '服务器正在维护';
    if (lower.contains('overload')) return '服务器繁忙，请稍后';
    if (lower.contains('503')) return '服务暂时不可用';

    return '请稍后重试';
  }

  /// 处理未知错误
  static String _getUnknownErrorMessage(String? errorMessage) {
    if (errorMessage == null || errorMessage.isEmpty) {
      return '连接异常';
    }

    // 如果错误消息太长，截取显示
    if (errorMessage.length > 30) {
      return '连接异常';
    }

    return errorMessage;
  }
}

/// 重连进度信息
class ReconnectProgress {
  /// 当前重连尝试次数
  final int currentAttempt;

  /// 最大重连次数
  final int maxAttempts;

  /// 下次重连等待时间（秒）
  final int? nextRetryInSeconds;

  /// 是否正在重连中
  final bool isReconnecting;

  /// 是否已达到最大重连次数
  bool get hasReachedMax => currentAttempt >= maxAttempts;

  /// 剩余重连次数
  int get remainingAttempts => maxAttempts - currentAttempt;

  const ReconnectProgress({
    this.currentAttempt = 0,
    this.maxAttempts = 5,
    this.nextRetryInSeconds,
    this.isReconnecting = false,
  });

  ReconnectProgress copyWith({
    int? currentAttempt,
    int? maxAttempts,
    int? nextRetryInSeconds,
    bool? isReconnecting,
    bool clearNextRetry = false,
  }) {
    return ReconnectProgress(
      currentAttempt: currentAttempt ?? this.currentAttempt,
      maxAttempts: maxAttempts ?? this.maxAttempts,
      nextRetryInSeconds: clearNextRetry ? null : (nextRetryInSeconds ?? this.nextRetryInSeconds),
      isReconnecting: isReconnecting ?? this.isReconnecting,
    );
  }

  /// 格式化显示文本
  String toDisplayText() {
    if (isReconnecting) {
      return '正在重新连接 ($currentAttempt/$maxAttempts)';
    }
    if (nextRetryInSeconds != null && nextRetryInSeconds! > 0) {
      return '${nextRetryInSeconds}秒后重试 ($currentAttempt/$maxAttempts)';
    }
    if (hasReachedMax) {
      return '自动重连已停止';
    }
    return '';
  }
}
