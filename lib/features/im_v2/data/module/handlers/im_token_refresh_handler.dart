/// IM Token 刷新处理器
///
/// Phase 2.3.4: Token 过期处理
///
/// 职责：
/// - 监听 ImTokenExpiredEvent 事件
/// - 调用 getImToken() 获取新 Token
/// - 使用新 Token 重新连接 XMPP
///
/// 使用示例：
/// ```dart
/// // 在 XmppStreamBridge 初始化时启动
/// ref.read(imTokenRefreshHandlerProvider);
/// ```
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// Token 获取回调类型
typedef GetImTokenCallback = Future<String> Function();

/// 连接回调类型
typedef ConnectCallback = Future<bool> Function({
  required String userBareJid,
  required String password,
});

/// IM Token 刷新处理器
///
/// 监听 ImTokenExpiredEvent 事件，自动刷新 Token 并重连
///
/// 安全特性：
/// - 构造时绑定 userBareJid，只处理匹配的用户事件
/// - 防止用户切换后处理旧用户的 Token 刷新请求
class ImTokenRefreshHandler {
  final EventBus _eventBus;
  final GetImTokenCallback _getImToken;
  final ConnectCallback _connect;

  /// 当前绑定的用户 bare JID（用于验证事件）
  final String _boundUserBareJid;

  StreamSubscription<ImTokenExpiredEvent>? _subscription;

  /// 防止短时间内重复刷新
  DateTime? _lastRefreshAttempt;
  static const _minRefreshInterval = Duration(seconds: 10);

  /// 最大重试次数
  static const _maxRetries = 2;
  int _retryCount = 0;

  ImTokenRefreshHandler({
    required EventBus eventBus,
    required GetImTokenCallback getImToken,
    required ConnectCallback connect,
    required String userBareJid,
  })  : _eventBus = eventBus,
        _getImToken = getImToken,
        _connect = connect,
        _boundUserBareJid = userBareJid;

  /// 启动 Token 刷新处理
  void start() {
    if (_subscription != null) {
      imLogWarn('已经在运行', tag: 'TokenRefresh');
      return;
    }

    _subscription = _eventBus.on<ImTokenExpiredEvent>().listen(_handleTokenExpired);
    imLogSuccess('已启动', tag: 'TokenRefresh');
  }

  /// 处理 Token 过期事件
  Future<void> _handleTokenExpired(ImTokenExpiredEvent event) async {
    imLog('收到 Token 过期事件: ${event.reason}', tag: 'TokenRefresh');

    // 安全检查：验证事件是否属于当前用户
    // 使用 JidHelper.equalsBareJid 比较，处理 fullJid/bareJid 和大小写差异
    if (!JidHelper.equalsBareJid(event.userBareJid, _boundUserBareJid)) {
      imLogWarn(
        'Token 过期事件用户不匹配，忽略: '
        'event=${event.userBareJid}, bound=$_boundUserBareJid',
        tag: 'TokenRefresh',
      );
      return;
    }

    // 防抖：短时间内不重复刷新
    final now = DateTime.now();
    if (_lastRefreshAttempt != null &&
        now.difference(_lastRefreshAttempt!) < _minRefreshInterval) {
      imLog('距离上次刷新不足 ${_minRefreshInterval.inSeconds}s，跳过', tag: 'TokenRefresh');
      return;
    }

    // 检查重试次数
    if (_retryCount >= _maxRetries) {
      imLogError('已达最大重试次数 $_maxRetries，停止刷新', tag: 'TokenRefresh');
      imLog('用户需要手动重新登录', tag: 'TokenRefresh');
      _retryCount = 0; // 重置，等待下次事件
      return;
    }

    _lastRefreshAttempt = now;
    _retryCount++;

    try {
      imLog('正在获取新 IM Token (尝试 $_retryCount/$_maxRetries)...', tag: 'TokenRefresh');

      // 1. 获取新 Token
      final newToken = await _getImToken();

      if (newToken.isEmpty) {
        imLogError('获取 Token 失败：返回空 Token', tag: 'TokenRefresh');
        return;
      }

      imLogSuccess('新 Token 获取成功', tag: 'TokenRefresh');

      // 2. 使用新 Token 重连
      imLog('正在使用新 Token 重连...', tag: 'TokenRefresh');
      final success = await _connect(
        userBareJid: event.userBareJid,
        password: newToken,
      );

      if (success) {
        imLogSuccess('Token 刷新重连成功', tag: 'TokenRefresh');
        _retryCount = 0; // 成功后重置重试计数
      } else {
        imLogError('Token 刷新后重连失败', tag: 'TokenRefresh');
      }
    } catch (e, stack) {
      imLogError('Token 刷新过程出错', tag: 'TokenRefresh', error: e, stackTrace: stack);
    }
  }

  /// 重置重试计数（连接成功时调用）
  void resetRetryCount() {
    _retryCount = 0;
  }

  /// 停止处理
  void dispose() {
    _subscription?.cancel();
    _subscription = null;
    imLog('已停止', tag: 'TokenRefresh');
  }
}
