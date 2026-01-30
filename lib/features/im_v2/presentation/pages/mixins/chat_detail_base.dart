/// ChatDetailPage State 基类
///
/// Phase 12 架构设计：使用 Mixin 模式分离功能
///
/// 继承关系：
/// ```
/// ChatDetailStateBase (抽象基类)
///   └─ _ChatDetailPageState with
///       ├─ ChatPaginationMixin (历史分页)
///       ├─ ChatTypingStateMixin (输入状态)
///       └─ ChatDraftMixin (草稿保存)
/// ```
///
/// 设计原则：
/// - 每个 Mixin 职责单一
/// - 主页面文件保持简洁 (<300行)
/// - Mixin 可以访问 ref, widget, context 等
///
/// 注意：此文件不导入 chat_detail_page.dart，避免循环依赖
/// 使用泛型 + 接口方式访问 widget 属性
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../../core/logging/im_logger.dart';
import 'chat_session_cache.dart';

/// ChatDetailPage widget 需要实现的接口
///
/// 用于让 Mixin 访问 widget 属性（避免循环导入）
abstract class ChatDetailWidgetInterface {
  /// 会话 JID
  String get conversationId;

  /// 是否群聊
  bool get isGroupChat;
}

/// ChatDetailPage State 的抽象基类
///
/// 提供便捷的属性访问和通用状态
///
/// 泛型 T 需要实现 ChatDetailWidgetInterface
abstract class ChatDetailStateBase<T extends ConsumerStatefulWidget>
    extends ConsumerState<T> {
  // ===========================================================================
  // 便捷访问属性（由子类实现）
  // ===========================================================================

  /// 会话 JID
  String get conversationId;

  /// 是否群聊
  bool get isGroupChat;

  /// 是否公告群
  bool get isAnnouncementGroup;

  // ===========================================================================
  // 共享状态（子类可访问）
  // ===========================================================================

  /// ChatController 用于管理消息列表
  chat_core.ChatController? chatController;

  /// 是否正在发送消息
  bool isSending = false;

  // ===========================================================================
  // Phase 14: 编辑状态
  // ===========================================================================

  /// 正在编辑的消息 ID
  String? editingMessageId;

  /// 正在编辑的消息原始内容
  String? editingMessageOriginalText;

  // ===========================================================================
  // Phase 14.3: 回复状态
  // ===========================================================================

  /// 正在回复的消息 ID
  String? replyingToMessageId;

  /// 正在回复的消息内容（用于预览）
  String? replyingToMessageBody;

  /// 正在回复的消息发送者名称
  String? replyingToSenderName;

  // ===========================================================================
  // Phase 21: 多选模式状态
  // ===========================================================================

  /// 是否处于多选模式
  bool isSelectionMode = false;

  /// 已选中的消息 ID 集合
  Set<String> selectedMessageIds = {};

  // ===========================================================================
  // 🔧 性能优化：会话级缓存
  // ===========================================================================

  /// 会话级缓存管理器
  ///
  /// 统一管理：
  /// - 消息 ID -> ImMessage 映射（O(1) 查找）
  /// - 消息列表缓存 key（避免重复计算）
  /// - 图片尺寸缓存
  /// - 操作防重入保护
  ///
  /// 在 dispose 时自动清理
  final ChatSessionCache sessionCache = ChatSessionCache();

  // ===========================================================================
  // 生命周期钩子（供 Mixin 覆盖）
  // ===========================================================================

  /// 初始化时调用（子类覆盖后需调用 super）
  @protected
  void onInit() {}

  /// 销毁前调用（子类覆盖后需调用 super）
  @protected
  void onDispose() {}

  // ===========================================================================
  // 共享辅助方法
  // ===========================================================================

  /// 滚动到底部（最新消息）
  ///
  /// **注意**: 通常不需要手动调用此方法，flutter_chat_ui 会自动处理：
  /// - 发送消息后自动滚动（shouldScrollToEndWhenSendingMessage）
  /// - 已在底部时收到新消息自动滚动（shouldScrollToEndWhenAtBottom）
  ///
  /// 仅在特殊场景（如跳转到最新消息）时使用
  @protected
  void scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      final controller = chatController;
      if (controller is chat_core.InMemoryChatController) {
        final messages = controller.messages;
        if (messages.isEmpty) return;

        // 非反向列表：index = messages.length - 1 是最新消息（底部）
        // 使用 alignment: 1.0 确保消息在视口底部对齐
        final lastIndex = messages.length - 1;
        controller.scrollToIndex(
          lastIndex,
          alignment: 1.0, // 底部对齐
        ).then((_) {
          imLog('📜 滚动到底部完成 (index=$lastIndex)', tag: 'UI');
        }).catchError((e) {
          imLogWarn('📜 滚动到底部失败', tag: 'UI', error: e);
        });
      }
    });
  }
}
