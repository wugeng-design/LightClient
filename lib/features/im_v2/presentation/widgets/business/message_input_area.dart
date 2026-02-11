/// 消息输入区域组件
///
/// Phase 12.2: 基础输入框 + 发送按钮
/// Phase 12.3: 完整输入组件（表情、附件等）
/// Phase 12.1.3.4: 输入状态同步（composing/paused）
/// Phase 12.1.3.5: 草稿保存支持（通过 controller 暴露当前文本）
/// Phase 12.1.3.6: Emoji 面板集成
/// Phase 13: @提及功能（群聊）
/// Phase 14: 消息编辑模式
/// Phase 14.3: 消息回复模式
/// Phase 19: 附件选择（图片发送）
///
/// 功能:
/// - 多行文本输入
/// - 发送按钮状态（有内容时高亮）
/// - 发送消息回调
/// - 输入状态同步（正在输入/暂停）
/// - 草稿保存（暴露 currentText getter）
/// - Emoji 面板（键盘/面板互斥切换）
/// - @提及成员（群聊模式）
/// - 消息编辑模式（显示编辑预览条）
/// - 消息回复模式（显示回复预览条）
/// - 附件选择面板（图片、拍照等）
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/widgets/overlay/app_toast.dart';
import '../../../core/config/im_config.dart';
import '../../theme/im_design_tokens.dart';
import '../input/input.dart';
import 'chat_mention_mixin.dart';
import 'typing_state_mixin.dart';
import 'message_input_models.dart';
import 'input_preview_bar.dart';
import 'message_input_bar.dart';

/// 消息输入区域
class MessageInputArea extends StatefulWidget {
  const MessageInputArea({
    super.key,
    required this.onSend,
    this.isSending = false,
    this.onTypingStateChanged,
    this.onTextChanged,
    this.initialText,
    this.inputKey,
    this.isGroupChat = false,
    this.mentionableMembers = const [],
    this.hasMembersWithEmptyNickname = false,
    // Phase 14: 编辑模式
    this.editingMessage,
    this.onCancelEdit,
    // Phase 14.3: 回复模式
    this.replyingMessage,
    this.onCancelReply,
    // Phase 19: 附件选择
    this.onImageSelected,
    this.onMultipleImagesSelected,
    this.onVideoSelected,
    this.onFileSelected,
  });

  /// 发送消息回调
  final Future<void> Function(String text) onSend;

  /// 是否正在发送
  final bool isSending;

  /// Phase 12.1.3.4: 输入状态变化回调
  ///
  /// 参数 isTyping: true=正在输入(composing), false=暂停(paused)
  final void Function(bool isTyping)? onTypingStateChanged;

  /// 文本变化回调（用于草稿缓存）
  ///
  /// 每次用户输入时触发，传递当前完整文本
  final void Function(String text)? onTextChanged;

  /// Phase 12.1.3.5: 初始文本（用于草稿恢复）
  final String? initialText;

  /// Phase 12.1.3.5: GlobalKey 用于外部访问当前文本
  final GlobalKey<MessageInputAreaState>? inputKey;

  /// Phase 13: 是否群聊模式（启用 @提及）
  final bool isGroupChat;

  /// Phase 13: 可提及的成员列表（群聊时提供）
  final List<MentionableMember> mentionableMembers;

  /// 是否有成员因昵称为空被过滤（用于显示 toast 提示）
  final bool hasMembersWithEmptyNickname;

  /// Phase 14: 正在编辑的消息（非 null 表示编辑模式）
  final EditingMessageInfo? editingMessage;

  /// Phase 14: 取消编辑回调
  final VoidCallback? onCancelEdit;

  /// Phase 14.3: 正在回复的消息（非 null 表示回复模式）
  final ReplyingMessageInfo? replyingMessage;

  /// Phase 14.3: 取消回复回调
  final VoidCallback? onCancelReply;

  /// Phase 19: 图片选择回调（单张，拍照时使用）
  ///
  /// 当用户拍照后调用
  final void Function(File imageFile)? onImageSelected;

  /// Phase 19: 多图选择回调（相册多选，最多9张）
  ///
  /// 当用户从相册选择多张图片后调用
  final void Function(List<File> imageFiles)? onMultipleImagesSelected;

  /// Phase 19: 视频选择回调
  ///
  /// 当用户从相册选择或录制视频后调用
  final void Function(File videoFile)? onVideoSelected;

  /// Phase 19: 文件选择回调
  ///
  /// 当用户选择文件后调用
  final void Function(File file)? onFileSelected;

  @override
  State<MessageInputArea> createState() => MessageInputAreaState();
}

/// MessageInputArea 的 State
///
/// Phase 12.1.3.5: 公开 State 类以支持外部访问 currentText
class MessageInputAreaState extends State<MessageInputArea>
    with ChatMentionMixin, TypingStateMixin {
  // ===========================================================================
  // Phase 12.1.3.6: 输入组件
  // ===========================================================================

  /// 输入控制器
  late final InputController _inputController;

  /// 键盘管理器
  late final KeyboardManager _keyboardManager;

  /// 输入框焦点
  late final FocusNode _focusNode;

  // ===========================================================================
  // Phase 12.1.3.5: 草稿支持
  // ===========================================================================

  /// 获取当前输入框文本（用于草稿保存）
  String get currentText => _inputController.text;

  /// Phase 24: 设置输入框文本（用于"重新编辑"功能）
  ///
  /// 设置文本后会自动聚焦输入框，并将光标移到末尾
  void setText(String text) {
    _inputController.text = text;
    // 聚焦输入框
    _focusNode.requestFocus();
    // 将光标移到末尾
    _inputController.setCursorPosition(text.length);
  }

  // ===========================================================================
  // Mixin 需要的属性
  // ===========================================================================

  // ChatMentionMixin
  @override
  InputController get inputController => _inputController;

  @override
  bool get isGroupChat => widget.isGroupChat;

  // TypingStateMixin
  @override
  void Function(bool isTyping)? get onTypingStateChanged =>
      widget.onTypingStateChanged;

  // ===========================================================================
  // ChatMentionMixin 钩子
  // ===========================================================================

  /// @提及面板激活时检查成员昵称
  ///
  /// 如果有成员因昵称为空被过滤，显示 Toast 提示用户
  /// 这通常是因为后端 API 返回的 userName 为空导致
  @override
  void onMentionPanelActivated() {
    if (widget.hasMembersWithEmptyNickname) {
      final l10n = AppLocalizations.of(context);
      AppToast.warning(context, l10n.memberNicknameIncomplete);
    }
  }

  @override
  void initState() {
    super.initState();

    // 初始化输入控制器
    _inputController = InputController(initialText: widget.initialText);
    _inputController.addListener(_onInputChanged);

    // 初始化键盘管理器
    _keyboardManager = KeyboardManager();
    _focusNode = FocusNode();
    _keyboardManager.setFocusNode(_focusNode);
  }

  @override
  void dispose() {
    // TypingStateMixin 清理
    disposeTypingState();

    _inputController.removeListener(_onInputChanged);
    _inputController.dispose();
    _keyboardManager.dispose();
    _focusNode.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);

    // 记录键盘高度
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    _keyboardManager.updateKeyboardHeight(keyboardHeight);

    return Focus(
      onKeyEvent: (node, event) {
        // 只在 @面板显示时拦截
        if (!mentionResult.isActive) {
          return KeyEventResult.ignored;
        }
        return handleMentionKeyEvent(event);
      },
      child: ListenableBuilder(
        listenable: _keyboardManager,
        builder: (context, _) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Phase 13: @提及面板（群聊时显示）
              if (widget.isGroupChat && mentionResult.isActive)
                MentionOverlay(
                  key: mentionOverlayKey,
                  members: widget.mentionableMembers,
                  query: mentionResult.query,
                  onMemberSelected: onMentionMemberSelected,
                ),
            // Phase 14: 编辑预览条
            if (widget.editingMessage != null)
              EditingPreviewBar(
                editingMessage: widget.editingMessage!,
                onCancel: widget.onCancelEdit!,
              ),
            // Phase 14.3: 回复预览条
            if (widget.replyingMessage != null && widget.editingMessage == null)
              ReplyPreviewBar(
                replyingMessage: widget.replyingMessage!,
                onCancel: widget.onCancelReply!,
              ),
            // 输入栏
            MessageInputBar(
              textController: _inputController.textController,
              focusNode: _focusNode,
              colors: colors,
              isPanelVisible: _keyboardManager.isPanelVisible,
              isEmojiPanelVisible: _keyboardManager.isEmojiPanelVisible,
              isAttachmentPanelVisible: _keyboardManager.isAttachmentPanelVisible,
              bottomPadding: MediaQuery.of(context).padding.bottom,
              onSend: _onSend,
              onTextFieldTap: _onTextFieldTap,
              onEmojiButtonPressed: _onEmojiButtonPressed,
              onAttachmentButtonPressed: _onAttachmentButtonPressed,
            ),
            // Emoji 面板
            if (_keyboardManager.isEmojiPanelVisible)
              EmojiPanel(
                height: _keyboardManager.panelHeight,
                onEmojiSelected: _onEmojiSelected,
              ),
              // Phase 19: 附件选择面板
              if (_keyboardManager.isAttachmentPanelVisible)
                AttachmentPanel(
                  onAttachmentSelected: _onAttachmentSelected,
                  onMultipleImagesSelected: widget.onMultipleImagesSelected != null
                      ? _onMultipleImagesSelected
                      : null,
                ),
            ],
          );
        },
      ),
    );
  }

  // ===========================================================================
  // 事件处理
  // ===========================================================================

  /// Phase 19: 附件按钮点击
  void _onAttachmentButtonPressed() {
    _keyboardManager.togglePanel(InputPanelType.attachment);
  }

  /// Phase 19: 附件选择回调（单文件）
  void _onAttachmentSelected(AttachmentType type, File? file) {
    // 关闭附件面板
    _keyboardManager.hideAll();

    if (file == null) return;

    switch (type) {
      case AttachmentType.image:
      case AttachmentType.camera:
        widget.onImageSelected?.call(file);
      case AttachmentType.video:
      case AttachmentType.videoCamera:
        widget.onVideoSelected?.call(file);
      case AttachmentType.file:
        widget.onFileSelected?.call(file);
    }
  }

  /// Phase 19: 多图选择回调
  void _onMultipleImagesSelected(AttachmentType type, List<File> files) {
    // 关闭附件面板
    _keyboardManager.hideAll();

    if (files.isEmpty) return;

    widget.onMultipleImagesSelected?.call(files);
  }

  /// Emoji 按钮点击
  void _onEmojiButtonPressed() {
    _keyboardManager.togglePanel(InputPanelType.emoji);
  }

  /// 输入框点击（显示键盘，隐藏面板）
  void _onTextFieldTap() {
    if (_keyboardManager.isPanelVisible) {
      _keyboardManager.showKeyboard();
    }
  }

  /// Emoji 选中
  void _onEmojiSelected(String emoji) {
    _inputController.insertEmoji(emoji);
  }

  /// 发送消息
  Future<void> _onSend() async {
    var text = _inputController.text.trim();
    if (text.isEmpty) return;

    // 字数限制检查
    final maxLength = ImConfig.forCurrentEnvironment().messageMaxLength;
    if (text.length > maxLength) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('消息内容过长，最多支持 $maxLength 字符（当前 ${text.length} 字符）'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    // Phase 13: 将 @nickname 转换为 @[nickname](userBareJid) 格式
    if (mentionedMembers.isNotEmpty) {
      text = _convertMentionsToFullFormat(text);
    }

    // Phase 12.1.3.4: 发送后重置输入状态（来自 TypingStateMixin）
    resetTypingState();

    await widget.onSend(text);
    _inputController.clear();

    // 清空已提及成员列表
    clearMentionedMembers();
  }

  /// 将 @nickname 格式转换为 @[nickname](userBareJid) 格式
  String _convertMentionsToFullFormat(String text) {
    var result = text;
    for (final entry in mentionedMembers.entries) {
      final nickname = entry.key;
      final member = entry.value;
      // 将 @nickname 替换为 @[nickname](userBareJid)
      result = result.replaceAll(
        '@$nickname',
        '@[$nickname](${member.userBareJid})',
      );
    }
    return result;
  }

  // ===========================================================================
  // 输入变化处理
  // ===========================================================================

  /// 输入变化处理（来自 InputController）
  void _onInputChanged() {
    final text = _inputController.text;

    // Phase 12.1.3.4: 输入状态同步（来自 TypingStateMixin）
    handleTypingStateChange(text);

    // 通知外部文本变化（用于草稿缓存）
    widget.onTextChanged?.call(text);

    // Phase 13: 检测 @提及（来自 ChatMentionMixin）
    detectMentionInText();
  }

  // ===========================================================================
  // Phase 14: 编辑模式支持
  // ===========================================================================

  /// 设置编辑模式的文本
  void setEditingText(String text) {
    _inputController.text = text;
    // 移动光标到末尾
    _inputController.setCursorPosition(text.length);
    // 聚焦输入框
    _focusNode.requestFocus();
  }

  /// Phase 14.3: 请求输入框焦点（用于回复模式）
  void requestFocus() {
    _focusNode.requestFocus();
  }
}
