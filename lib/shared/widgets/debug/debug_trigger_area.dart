/// Debug 隐藏触发区
///
/// 功能职责:
/// - 包装任意 Widget，添加隐藏触发功能
/// - 连续 N 次点击打开 Debug 界面
/// - 3 秒内未达到次数自动重置
///
/// 使用场景:
/// - Profile 页面标题区域
/// - IPA 打包版本的隐藏入口
/// - Release 版本的调试通道

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/logging/log_config.dart';
import '../overlay/overlay.dart';
import '../../../core/logging/talker_logger_adapter.dart';
import 'log_export_bottom_sheet.dart';

/// Debug 隐藏触发区组件
class DebugTriggerArea extends StatefulWidget {
  /// 包装的子组件
  final Widget child;

  /// 是否启用触发功能 (默认根据配置)
  final bool enabled;

  /// 所需点击次数 (默认根据配置)
  final int requiredTaps;

  /// 重置时间 (秒)
  final int resetSeconds;

  const DebugTriggerArea({
    required this.child,
    this.enabled = LogConfig.enableHiddenTrigger,
    this.requiredTaps = LogConfig.hiddenTriggerTapCount,
    this.resetSeconds = LogConfig.hiddenTriggerResetSeconds,
    super.key,
  });

  @override
  State<DebugTriggerArea> createState() => _DebugTriggerAreaState();
}

class _DebugTriggerAreaState extends State<DebugTriggerArea> {
  int _tapCount = 0;
  Timer? _resetTimer;

  @override
  Widget build(BuildContext context) {
    // 未启用或 Talker 未初始化，直接返回子组件
    if (!widget.enabled || !TalkerLoggerAdapter.isInitialized) {
      return widget.child;
    }

    return GestureDetector(
      onTap: _handleTap,
      behavior: HitTestBehavior.translucent,
      child: widget.child,
    );
  }

  /// 处理点击事件
  void _handleTap() {
    setState(() {
      _tapCount++;
    });

    // 重置计时器
    _resetTimer?.cancel();
    _resetTimer = Timer(
      Duration(seconds: widget.resetSeconds),
      _resetTapCount,
    );

    // 达到所需次数，打开 Debug 界面
    if (_tapCount >= widget.requiredTaps) {
      _openDebugScreen();
      _resetTapCount();
    } else {
      // 未达到次数，给予提示 (仅在接近目标时)
      if (_tapCount >= widget.requiredTaps - 2) {
        _showHint();
      }
    }
  }

  /// 重置点击计数
  void _resetTapCount() {
    setState(() {
      _tapCount = 0;
    });
    _resetTimer?.cancel();
  }

  /// 显示提示
  void _showHint() {
    final remaining = widget.requiredTaps - _tapCount;
    AppToast.info(context, '再点击 $remaining 次打开调试面板');
  }

  /// 打开日志导出弹窗
  void _openDebugScreen() {
    // 隐藏触发区：所有环境都只显示导出弹窗
    LogExportBottomSheet.show(context);
  }

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }
}
