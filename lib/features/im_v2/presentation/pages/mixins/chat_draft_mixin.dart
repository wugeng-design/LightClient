/// 聊天草稿保存 Mixin
///
/// Phase 12.1.3.5: 草稿保存功能
/// Phase 24: 支持"重新编辑"撤回的消息
///
/// 功能：
/// - 进入聊天时从数据库加载草稿
/// - 离开聊天时保存当前输入内容
/// - 发送消息成功后清除草稿
/// - 草稿显示在会话列表（由 ConversationTile 处理）
/// - 点击"重新编辑"时异步查询原内容
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../../core/logging/im_logger.dart';
import '../../widgets/business/message_input_area.dart';
import '../../providers/conversation/conversation_provider.dart';
import 'chat_detail_base.dart';

/// 草稿保存 Mixin
///
/// 使用方式：
/// ```dart
/// class _ChatDetailPageState extends ChatDetailStateBase<ChatDetailPage>
///     with ChatDraftMixin {
///   // ...
/// }
/// ```
mixin ChatDraftMixin<T extends ConsumerStatefulWidget>
    on ChatDetailStateBase<T> {
  // ===========================================================================
  // 草稿状态
  // ===========================================================================

  /// 输入框 GlobalKey（用于获取当前文本）
  final GlobalKey<MessageInputAreaState> inputKey =
      GlobalKey<MessageInputAreaState>();

  /// 初始草稿文本
  String? _initialDraft;

  /// 是否已加载草稿
  bool _draftLoaded = false;

  /// 草稿操作引用（在 dispose 前缓存，避免 ref after dispose 问题）
  ConversationOperations? _cachedOperations;

  /// 缓存的草稿文本（解决 dispose 时 inputKey.currentState 为 null 的问题）
  ///
  /// 每次用户输入时同步更新，saveDraft 使用此缓存而非 inputKey.currentState
  String _cachedDraftText = '';

  // ===========================================================================
  // 公开属性
  // ===========================================================================

  /// 初始草稿文本（传给 MessageInputArea）
  String? get initialDraft => _initialDraft;

  /// 是否已加载草稿（用于控制 MessageInputArea 渲染时机）
  bool get draftLoaded => _draftLoaded;

  /// 文本变化回调（传给 MessageInputArea.onTextChanged）
  ///
  /// 每次用户输入时调用，同步更新缓存文本
  void onDraftTextChanged(String text) {
    _cachedDraftText = text;
  }

  // ===========================================================================
  // 公开方法
  // ===========================================================================

  /// 加载草稿
  ///
  /// 在 initState 中调用
  Future<void> loadDraft() async {
    // 缓存 operations 引用，供 dispose 时使用（避免 ref after dispose）
    _cachedOperations = ref.read(conversationOperationsProvider);

    final repository = ref.read(conversationRepositoryProvider);
    final draft = await repository.getDraft(conversationId);
    if (mounted && draft != null && draft.isNotEmpty) {
      // 初始化缓存文本（与初始草稿一致）
      _cachedDraftText = draft;
      setState(() {
        _initialDraft = draft;
        _draftLoaded = true;
      });
    } else {
      setState(() => _draftLoaded = true);
    }
  }

  /// 是否已保存过草稿（避免重复保存）
  bool _draftSaved = false;

  /// 保存草稿
  ///
  /// 在 dispose 中调用，也可在页面返回前主动调用
  /// 注意：
  /// 1. 使用缓存的 _cachedOperations 而非 ref.read()，避免 ref after dispose
  /// 2. 使用 _cachedDraftText 而非 inputKey.currentState，避免 State 已销毁
  /// 3. 使用 _draftSaved 标记避免重复保存
  Future<void> saveDraft() async {
    // 避免重复保存
    if (_draftSaved) {
      imLog('saveDraft skipped: already saved', tag: 'Draft');
      return;
    }

    final operations = _cachedOperations;
    if (operations == null) {
      // loadDraft 未调用或 operations 不可用，跳过保存
      imLogWarn('saveDraft skipped: operations is null', tag: 'Draft');
      return;
    }

    // 使用缓存的文本，避免 inputKey.currentState 为 null
    final currentText = _cachedDraftText;
    imLog('saveDraft 开始: conversationId=$conversationId, text="${currentText.length > 20 ? '${currentText.substring(0, 20)}...' : currentText}"', tag: 'Draft');

    try {
      if (currentText.isNotEmpty) {
        await operations.saveDraft(conversationId, currentText);
        imLog('saveDraft 完成: 已保存草稿', tag: 'Draft');
      } else {
        // 如果输入框为空，清除草稿
        await operations.clearDraft(conversationId);
        imLog('saveDraft 完成: 已清除草稿', tag: 'Draft');
      }
      _draftSaved = true;
    } catch (e) {
      imLogError('saveDraft 失败', tag: 'Draft', error: e);
      rethrow;
    }
  }

  /// 重置草稿保存状态（用于重新进入同一会话时）
  void resetDraftSavedFlag() {
    _draftSaved = false;
  }

  /// 清除草稿
  ///
  /// 在发送消息成功后调用
  Future<void> clearDraft() async {
    final operations = _cachedOperations ?? ref.read(conversationOperationsProvider);
    if (operations == null) return;
    await operations.clearDraft(conversationId);
    // 同步清空缓存，避免 saveDraft 重新保存已清除的草稿
    _cachedDraftText = '';
    // 重置保存标记，允许后续保存
    _draftSaved = false;
  }

  // ===========================================================================
  // Phase 24: 重新编辑撤回的消息
  // ===========================================================================

  /// 重新编辑的时间限制（5分钟）
  static const _reEditTimeLimit = Duration(minutes: 5);

  /// 处理"重新编辑"点击
  ///
  /// 异步查询 RetractedOriginals 表获取原内容，检查时限后填入输入框
  ///
  /// 流程：
  /// 1. 用 messageId 查询 RetractedOriginals 表
  /// 2. 检查撤回时间是否在5分钟内
  /// 3. 如果有效，将原内容填入输入框
  /// 4. 如果过期或不存在，显示提示
  Future<void> handleReEdit(String messageId) async {
    final retractedOriginalsDao = ref.read(retractedOriginalsDaoProvider);

    // 1. 查询原内容
    final originalBody = await retractedOriginalsDao.getOriginal(messageId);
    if (originalBody == null) {
      // 原内容不存在（可能已过期清理）
      if (mounted) {
        AppToast.warning(context, '消息已超时，无法重新编辑');
      }
      return;
    }

    // 2. 检查时限
    final retractedAt = await retractedOriginalsDao.getRetractedAt(messageId);
    if (retractedAt != null) {
      final elapsed = DateTime.now().difference(retractedAt);
      if (elapsed > _reEditTimeLimit) {
        // 超过5分钟时限
        if (mounted) {
          AppToast.warning(context, '消息已超时，无法重新编辑');
        }
        // 清理过期记录
        await retractedOriginalsDao.deleteOriginal(messageId);
        return;
      }
    }

    // 3. 填入输入框
    final inputState = inputKey.currentState;
    if (inputState != null) {
      inputState.setText(originalBody);
    }
  }
}
