/// 滚动模式状态机 Mixin
///
/// Phase 优化: 从 ChatMessageListMixin 拆分 (2025-12-07)
///
/// 职责：
/// - 管理跳转模式/正常模式切换
/// - 滚动到目标消息
/// - 管理滚动相关的定时器
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../core/logging/im_logger.dart';
import 'chat_detail_base.dart';

/// 滚动模式状态
///
/// - [jumpMode]: 跳转模式，使用 FutureProvider 一次性加载目标消息上下文
/// - [normalMode]: 正常模式，使用 StreamProvider 实时监听消息更新
enum ScrollMode {
  /// 跳转模式：加载目标消息上下文，滚动到目标位置
  jumpMode,

  /// 正常模式：Stream 实时更新
  normalMode,
}

/// 滚动模式状态机 Mixin
///
/// 管理跳转/正常模式的切换逻辑：
/// ```
/// jumpMode (FutureProvider) → 滚动完成 → normalMode (StreamProvider)
/// ```
///
/// ## 使用方注意事项
///
/// Page 必须调用以下生命周期方法：
/// - `initState`: 调用 `initScrollMode()`
/// - `didUpdateWidget`: 调用 `checkScrollToMessageIdChanged()`
/// - `dispose`: 调用 `disposeScrollTimers()`
///
/// ## 异步安全
///
/// 所有 Timer 回调中必须：
/// 1. 检查 `mounted`
/// 2. 重新获取可空值并检查 null
mixin ChatScrollModeMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {
  /// 跳转到消息的目标 ID（由子类设置）
  String? get scrollToMessageId;

  /// ChatController（由 ChatMessageListMixin 管理）
  @override
  chat_core.ChatController? get chatController;

  // ===========================================================================
  // 滚动状态
  // ===========================================================================

  /// 当前滚动模式
  ScrollMode _scrollMode = ScrollMode.normalMode;

  /// 获取当前滚动模式
  ScrollMode get scrollMode => _scrollMode;

  /// 上次的 scrollToMessageId（用于检测变化）
  String? _lastScrollToMessageId;

  /// 是否已完成跳转滚动
  bool _hasScrolledToTarget = false;

  /// 滚动定时器（用于延迟滚动，支持取消）
  Timer? _scrollTimer;

  /// 模式切换定时器（滚动完成后延迟切换到正常模式）
  Timer? _modeSwitchTimer;

  /// 聊天列表的 ScrollController
  late final ScrollController chatScrollController = ScrollController();

  // ===========================================================================
  // 生命周期方法
  // ===========================================================================

  /// 初始化滚动模式
  ///
  /// 在 initState 和 scrollToMessageId 变化时调用
  void initScrollMode() {
    // 取消之前的定时器（避免快速切换时的冲突）
    _cancelScrollTimers();

    _lastScrollToMessageId = scrollToMessageId;
    _hasScrolledToTarget = false;

    if (scrollToMessageId != null) {
      _scrollMode = ScrollMode.jumpMode;
      imLog('进入跳转模式: target=$scrollToMessageId', tag: 'ScrollMode');
    } else {
      _scrollMode = ScrollMode.normalMode;
      imLog('进入正常模式', tag: 'ScrollMode');
    }
  }

  /// 检查 scrollToMessageId 是否变化
  ///
  /// 在 didUpdateWidget 中调用
  void checkScrollToMessageIdChanged() {
    if (scrollToMessageId != _lastScrollToMessageId) {
      imLog(
        'scrollToMessageId 变化: $_lastScrollToMessageId → $scrollToMessageId',
        tag: 'ScrollMode',
      );
      initScrollMode();
    }
  }

  /// 释放滚动资源（在 dispose 时调用）
  void disposeScrollTimers() {
    _cancelScrollTimers();
    chatScrollController.dispose();
  }

  // ===========================================================================
  // 内部方法
  // ===========================================================================

  /// 取消所有滚动相关的定时器
  void _cancelScrollTimers() {
    _scrollTimer?.cancel();
    _scrollTimer = null;
    _modeSwitchTimer?.cancel();
    _modeSwitchTimer = null;
  }

  /// 滚动完成后切换到正常模式
  ///
  /// 允许新消息实时更新
  void switchToNormalMode() {
    if (_scrollMode == ScrollMode.jumpMode) {
      imLog('切换到正常模式（实时更新）', tag: 'ScrollMode');
      if (mounted) {
        setState(() {
          _scrollMode = ScrollMode.normalMode;
        });
      }
    }
  }

  /// 标记已滚动到目标，触发滚动动作
  ///
  /// 由 ChatMessageListMixin 在消息列表构建完成后调用
  void triggerScrollToTarget() {
    if (_scrollMode == ScrollMode.jumpMode &&
        scrollToMessageId != null &&
        !_hasScrolledToTarget) {
      _hasScrolledToTarget = true;
      _scrollToTargetMessage();
    }
  }

  /// 滚动到目标消息
  ///
  /// 使用 Timer 支持取消，避免快速切换时的冲突
  void _scrollToTargetMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 取消之前的滚动定时器
      _scrollTimer?.cancel();

      // 延迟 150ms 确保 ChatAnimatedList 完全渲染
      _scrollTimer = Timer(const Duration(milliseconds: 150), () {
        if (!mounted) return;

        // 安全检查：在异步回调中重新获取目标 ID
        final targetId = scrollToMessageId;
        if (targetId == null) {
          imLog('目标消息 ID 已变为 null，跳过滚动', tag: 'ScrollMode');
          switchToNormalMode();
          return;
        }

        final controller = chatController;
        if (controller is chat_core.InMemoryChatController) {
          imLog('滚动到目标消息: $targetId', tag: 'ScrollMode');
          controller.scrollToMessage(
            targetId,
            alignment: 0.3, // 目标消息显示在屏幕 30% 位置
          ).then((_) {
            // 滚动完成后，延迟切换到正常模式
            _modeSwitchTimer?.cancel();
            _modeSwitchTimer = Timer(const Duration(milliseconds: 300), () {
              switchToNormalMode();
            });
          }).catchError((e) {
            imLogError('滚动失败', tag: 'ScrollMode', error: e);
            switchToNormalMode();
          });
        } else {
          switchToNormalMode();
        }
      });
    });
  }

  /// 处理目标消息不存在的情况
  ///
  /// 由 ChatMessageListMixin 在 jumpMode 数据为空时调用
  void handleTargetMessageNotFound() {
    imLog('目标消息不存在，安排回退到正常模式', tag: 'ScrollMode');
    SchedulerBinding.instance.addPostFrameCallback((_) {
      switchToNormalMode();
    });
  }
}
