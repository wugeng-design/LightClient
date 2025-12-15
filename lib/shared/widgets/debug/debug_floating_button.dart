/// Debug 浮动按钮
///
/// 功能职责:
/// - Debug 模式下显示浮动按钮
/// - 点击打开 Talker 日志界面
/// - Release 模式自动隐藏
///
/// 使用场景:
/// - 桌面开发 (Chrome/macOS 无法摇一摇)
/// - 快速查看日志
/// - 调试网络请求

import 'package:flutter/material.dart';
import 'package:talker_flutter/talker_flutter.dart';

import '../../../core/config/app_config.dart';

import '../../../app/router/app_router.dart';
import '../../../core/logging/log_config.dart';
import '../../../core/logging/talker_logger_adapter.dart';

/// Debug 浮动按钮组件
class DebugFloatingButton extends StatelessWidget {
  const DebugFloatingButton({super.key});

  @override
  Widget build(BuildContext context) {
    // 🔒 只在配置允许时显示 (Debug 模式)
    if (!LogConfig.enableFloatingButton) {
      return const SizedBox.shrink();
    }

    // 🔒 只在 Talker 初始化后显示
    if (!TalkerLoggerAdapter.isInitialized) {
      return const SizedBox.shrink();
    }

    return Positioned(
      right: 16,
      bottom: 100,
      child: GestureDetector(
        onTap: _openTalkerScreen,
        child: Material(
          color: Colors.red.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(20),
          elevation: 6,
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Center(
              child: Icon(
                Icons.bug_report,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 打开 Talker 日志界面
  void _openTalkerScreen() {
    final navigator = AppRouter.navigatorKey.currentState;
    if (navigator == null) return;

    navigator.push(
      MaterialPageRoute(
        builder: (context) => TalkerScreen(
          talker: TalkerLoggerAdapter.instance,
          appBarTitle: '${AppConfig.appName} Debug Logs',
        ),
      ),
    );
  }
}
