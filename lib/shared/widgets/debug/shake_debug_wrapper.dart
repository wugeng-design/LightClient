/// Shake Debug Wrapper
///
/// 功能职责:
/// - 监听摇一摇手势
/// - 打开 Talker 日志界面
/// - IPA/Release 模式专用
///
/// 使用场景:
/// - 真机调试
/// - IPA 打包版本
/// - Release 版本的调试通道

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shake/shake.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../../../app/router/app_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/logging/log_config.dart';
import '../../../core/logging/talker_logger_adapter.dart';

/// Shake Debug Wrapper 组件
///
/// 包装子 widget，添加摇一摇调试功能
class ShakeDebugWrapper extends StatefulWidget {
  final Widget child;

  const ShakeDebugWrapper({
    required this.child,
    super.key,
  });

  @override
  State<ShakeDebugWrapper> createState() => _ShakeDebugWrapperState();
}

class _ShakeDebugWrapperState extends State<ShakeDebugWrapper> {
  ShakeDetector? _shakeDetector;

  /// 检查是否支持摇一摇（仅移动端）
  bool get _isShakeSupported {
    if (kIsWeb) return false;
    return Platform.isIOS || Platform.isAndroid;
  }

  @override
  void initState() {
    super.initState();

    // 🔥 启用摇一摇手势 (仅移动端 IPA/Release 模式)
    // macOS/Windows/Linux 不支持加速度传感器
    if (_isShakeSupported &&
        LogConfig.enableShakeGesture &&
        TalkerLoggerAdapter.isInitialized) {
      _shakeDetector = ShakeDetector.autoStart(
        onPhoneShake: _onShake,
        minimumShakeCount: 3,
        shakeSlopTimeMS: 500,
        shakeCountResetTime: 3000,
      );
    }
  }

  @override
  void dispose() {
    _shakeDetector?.stopListening();
    super.dispose();
  }

  /// 摇一摇回调
  void _onShake() {
    final navigator = AppRouter.navigatorKey.currentState;
    if (navigator != null) {
      navigator.push(
        MaterialPageRoute(
          builder: (context) => TalkerScreen(
            talker: TalkerLoggerAdapter.instance,
            appBarTitle: '${AppConfig.appName} Debug Logs (Shake)',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // 直接返回子组件，摇一摇在后台监听
    return widget.child;
  }
}
