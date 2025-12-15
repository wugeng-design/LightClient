/// 页面生命周期日志 Mixin
///
/// 用途: 方便调试时追踪页面进入、离开、加载状态
///
/// 使用方法:
/// ```dart
/// class _MyPageState extends ConsumerState<MyPage> with PageLifecycleLogger {
///   @override
///   String get pageName => 'MyPage';
///
///   @override
///   void initState() {
///     super.initState();
///     logPageEnter();
///     _loadData();
///   }
///
///   @override
///   void dispose() {
///     logPageLeave();
///     super.dispose();
///   }
///
///   Future<void> _loadData() async {
///     logLoadStart();
///     try {
///       // load data...
///       logLoadComplete();
///     } catch (e) {
///       logLoadError(e);
///     }
///   }
/// }
/// ```

import 'package:flutter/foundation.dart';

import '../../../core/logging/talker_logger_adapter.dart';

/// 页面生命周期日志 Mixin
mixin PageLifecycleLogger {
  /// 页面名称 - 子类必须实现
  String get pageName;

  /// 日志前缀
  String get _logPrefix => '📱 [$pageName]';

  /// 记录页面进入
  void logPageEnter({Map<String, dynamic>? params}) {
    final paramsStr = params != null ? ' params=$params' : '';
    _log('$_logPrefix ENTER$paramsStr');
  }

  /// 记录页面离开
  void logPageLeave() {
    _log('$_logPrefix LEAVE');
  }

  /// 记录开始加载
  void logLoadStart([String? what]) {
    final whatStr = what != null ? ' ($what)' : '';
    _log('$_logPrefix LOADING$whatStr...');
  }

  /// 记录加载完成
  void logLoadComplete([String? what, int? count]) {
    final whatStr = what != null ? ' ($what)' : '';
    final countStr = count != null ? ' count=$count' : '';
    _log('$_logPrefix LOADED$whatStr$countStr');
  }

  /// 记录加载错误
  void logLoadError(Object error, [String? what]) {
    final whatStr = what != null ? ' ($what)' : '';
    _log('$_logPrefix ERROR$whatStr: $error', isError: true);
  }

  /// 记录用户操作
  void logAction(String action, [Map<String, dynamic>? data]) {
    final dataStr = data != null ? ' data=$data' : '';
    _log('$_logPrefix ACTION: $action$dataStr');
  }

  /// 记录状态变化
  void logStateChange(String description) {
    _log('$_logPrefix STATE: $description');
  }

  /// 内部日志方法
  void _log(String message, {bool isError = false}) {
    if (kDebugMode) {
      try {
        if (TalkerLoggerAdapter.isInitialized) {
          if (isError) {
            TalkerLoggerAdapter.instance.error(message);
          } else {
            TalkerLoggerAdapter.instance.debug(message);
          }
        } else {
          // fallback to print
          debugPrint(message);
        }
      } catch (_) {
        debugPrint(message);
      }
    }
  }
}
