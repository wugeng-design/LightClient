/// 输入状态同步 Mixin
///
/// Phase 12.1.3.4: 输入状态同步（composing/paused）
///
/// 职责：
/// - 追踪用户输入状态（正在输入/暂停）
/// - 3秒无输入后发送 paused 状态
/// - 发送消息后重置状态
///
/// XMPP Chat State:
/// - composing: 用户正在输入
/// - paused: 用户暂停输入（3秒无操作）
///
/// 使用方式：
/// ```dart
/// class MessageInputAreaState extends State<MessageInputArea>
///     with TypingStateMixin {
///   @override
///   void Function(bool isTyping)? get onTypingStateChanged =>
///       widget.onTypingStateChanged;
/// }
/// ```
import 'dart:async';

import 'package:flutter/material.dart';

/// 输入状态同步 Mixin
///
/// 需要宿主提供：
/// - `onTypingStateChanged`: 状态变化回调
mixin TypingStateMixin<T extends StatefulWidget> on State<T> {
  // ===========================================================================
  // 需要子类提供的属性
  // ===========================================================================

  /// 状态变化回调（子类必须提供）
  ///
  /// 参数 isTyping: true=正在输入(composing), false=暂停(paused)
  void Function(bool isTyping)? get onTypingStateChanged;

  // ===========================================================================
  // 输入状态
  // ===========================================================================

  /// 暂停输入的超时时间（秒）
  static const int _pausedTimeoutSeconds = 3;

  /// 当前是否处于"正在输入"状态
  bool _isTyping = false;

  /// 暂停输入的计时器
  Timer? _pausedTimer;

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  /// 清理资源
  ///
  /// 子类 dispose 中必须调用：
  /// ```dart
  /// @override
  /// void dispose() {
  ///   disposeTypingState();
  ///   super.dispose();
  /// }
  /// ```
  @protected
  void disposeTypingState() {
    _pausedTimer?.cancel();

    // 离开时发送 paused 状态
    if (_isTyping) {
      onTypingStateChanged?.call(false);
    }
  }

  // ===========================================================================
  // 状态处理
  // ===========================================================================

  /// 处理文本变化（追踪输入状态）
  ///
  /// 在文本变化时调用：
  /// ```dart
  /// void _onInputChanged() {
  ///   handleTypingStateChange(text);
  ///   // 其他处理...
  /// }
  /// ```
  @protected
  void handleTypingStateChange(String text) {
    if (text.isNotEmpty) {
      // 如果还没有标记为"正在输入"，现在标记
      if (!_isTyping) {
        _isTyping = true;
        onTypingStateChanged?.call(true); // composing
      }

      // 重置暂停计时器
      _pausedTimer?.cancel();
      _pausedTimer = Timer(
        const Duration(seconds: _pausedTimeoutSeconds),
        _onPausedTimeout,
      );
    } else {
      // 内容清空，停止输入状态
      _pausedTimer?.cancel();
      if (_isTyping) {
        _isTyping = false;
        onTypingStateChanged?.call(false); // paused
      }
    }
  }

  /// 重置输入状态（发送消息后调用）
  ///
  /// ```dart
  /// Future<void> _onSend() async {
  ///   resetTypingState();
  ///   await widget.onSend(text);
  /// }
  /// ```
  @protected
  void resetTypingState() {
    _pausedTimer?.cancel();
    if (_isTyping) {
      _isTyping = false;
      onTypingStateChanged?.call(false);
    }
  }

  /// 暂停输入超时回调
  void _onPausedTimeout() {
    if (_isTyping) {
      _isTyping = false;
      onTypingStateChanged?.call(false); // paused
    }
  }
}
