/// 消息输入栏组件
///
/// 包含：
/// - 文本输入框
/// - Emoji 按钮
/// - 附件按钮（加号）
///
/// 快捷键（桌面端）：
/// - Enter: 发送消息
/// - Shift+Enter: 换行
library;

import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/im_design_tokens.dart';

/// 消息输入栏
///
/// 底部输入栏，包含文本输入、Emoji 按钮、附件按钮
class MessageInputBar extends StatelessWidget {
  const MessageInputBar({
    super.key,
    required this.textController,
    required this.focusNode,
    required this.colors,
    required this.isPanelVisible,
    required this.isEmojiPanelVisible,
    required this.isAttachmentPanelVisible,
    required this.bottomPadding,
    required this.onSend,
    required this.onTextFieldTap,
    required this.onEmojiButtonPressed,
    required this.onAttachmentButtonPressed,
  });

  final TextEditingController textController;
  final FocusNode focusNode;
  final ImColorScheme colors;
  final bool isPanelVisible;
  final bool isEmojiPanelVisible;
  final bool isAttachmentPanelVisible;
  final double bottomPadding;
  final VoidCallback onSend;
  final VoidCallback onTextFieldTap;
  final VoidCallback onEmojiButtonPressed;
  final VoidCallback onAttachmentButtonPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        left: 8,
        right: 8,
        top: 8,
        bottom: isPanelVisible ? 8 : bottomPadding + 8,
      ),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.divider, width: 0.5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end, // 底部对齐，适配多行
        children: [
          // Emoji 按钮
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _buildEmojiButton(),
          ),
          const SizedBox(width: 8),
          // 输入框
          Expanded(child: _buildTextField()),
          const SizedBox(width: 8),
          // 发送按钮 或 加号按钮
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _buildSendOrAttachmentButton(),
          ),
        ],
      ),
    );
  }

  /// 构建发送按钮或附件按钮（根据输入内容切换）
  Widget _buildSendOrAttachmentButton() {
    return ListenableBuilder(
      listenable: textController,
      builder: (context, _) {
        final hasText = textController.text.trim().isNotEmpty;
        if (hasText) {
          return _buildSendButton();
        }
        return _buildActionButton();
      },
    );
  }

  /// 构建发送按钮
  Widget _buildSendButton() {
    return GestureDetector(
      onTap: onSend,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: colors.primary,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(
          Icons.arrow_upward,
          size: 20,
          color: Colors.white,
        ),
      ),
    );
  }

  /// 是否是桌面平台
  bool get _isDesktop =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  /// 构建文本输入框
  Widget _buildTextField() {
    return Container(
      constraints: const BoxConstraints(
        minHeight: 36,
        maxHeight: 120, // 最多约 5 行
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: colors.divider,
          width: 0.5,
        ),
      ),
      child: _isDesktop ? _buildDesktopTextField() : _buildMobileTextField(),
    );
  }

  /// 桌面端输入框：Enter 发送，Shift+Enter 换行
  Widget _buildDesktopTextField() {
    return KeyboardListener(
      focusNode: FocusNode(), // 独立 FocusNode，不干扰 TextField
      onKeyEvent: (event) {
        // 只处理按下事件
        if (event is! KeyDownEvent) return;

        // Enter 键处理
        if (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter) {
          final isShiftPressed = HardwareKeyboard.instance.isShiftPressed;

          if (isShiftPressed) {
            // Shift+Enter: 插入换行
            _insertNewline();
          } else {
            // Enter: 发送消息
            if (textController.text.trim().isNotEmpty) {
              onSend();
            }
          }
        }
      },
      child: TextField(
        controller: textController,
        focusNode: focusNode,
        minLines: 1,
        maxLines: 5,
        // 桌面端不使用 newline action，由 KeyboardListener 处理
        textInputAction: TextInputAction.none,
        keyboardType: TextInputType.multiline,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 16,
          height: 1.4,
        ),
        decoration: const InputDecoration(
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          isDense: true,
        ),
        onTap: onTextFieldTap,
      ),
    );
  }

  /// 移动端输入框：软键盘换行，按钮发送
  Widget _buildMobileTextField() {
    return TextField(
      controller: textController,
      focusNode: focusNode,
      minLines: 1,
      maxLines: 5,
      textInputAction: TextInputAction.newline,
      keyboardType: TextInputType.multiline,
      style: TextStyle(
        color: colors.textPrimary,
        fontSize: 16,
        height: 1.4,
      ),
      decoration: const InputDecoration(
        border: InputBorder.none,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        isDense: true,
      ),
      onTap: onTextFieldTap,
    );
  }

  /// 在光标位置插入换行符
  void _insertNewline() {
    final text = textController.text;
    final selection = textController.selection;

    // 如果没有有效选择，在末尾插入
    if (!selection.isValid) {
      textController.text = '$text\n';
      textController.selection = TextSelection.collapsed(
        offset: textController.text.length,
      );
      return;
    }

    // 在选择位置插入换行（替换选中内容）
    final newText = text.replaceRange(selection.start, selection.end, '\n');
    textController.text = newText;
    textController.selection = TextSelection.collapsed(
      offset: selection.start + 1,
    );
  }

  /// 构建 Emoji 按钮
  Widget _buildEmojiButton() {
    return GestureDetector(
      onTap: onEmojiButtonPressed,
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(
          isEmojiPanelVisible ? Icons.keyboard_outlined : Icons.emoji_emotions_outlined,
          size: 28,
          color: isEmojiPanelVisible ? colors.primary : colors.textSecondary,
        ),
      ),
    );
  }

  /// 构建加号按钮（打开附件面板）
  Widget _buildActionButton() {
    return GestureDetector(
      onTap: onAttachmentButtonPressed,
      child: SizedBox(
        width: 32,
        height: 32,
        child: Icon(
          isAttachmentPanelVisible ? Icons.close : Icons.add_circle_outline,
          size: 28,
          color: isAttachmentPanelVisible ? colors.primary : colors.textSecondary,
        ),
      ),
    );
  }
}
