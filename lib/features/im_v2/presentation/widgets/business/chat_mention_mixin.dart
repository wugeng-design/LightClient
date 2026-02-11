/// @提及功能 Mixin
///
/// Phase 13: 群聊 @提及功能
///
/// 职责：
/// - @提及检测状态管理
/// - 键盘事件拦截（上下箭头、Enter、Esc）
/// - 成员选择后的文本替换
///
/// 使用方式：
/// ```dart
/// class MessageInputAreaState extends State<MessageInputArea>
///     with ChatMentionMixin {
///   // ...
/// }
/// ```
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../input/input.dart';
import 'message_input_models.dart';

/// @提及功能 Mixin
///
/// 需要宿主提供：
/// - `inputController`: InputController 实例
/// - `isGroupChat`: 是否群聊模式
mixin ChatMentionMixin<T extends StatefulWidget> on State<T> {
  // ===========================================================================
  // 需要子类提供的属性
  // ===========================================================================

  /// 输入控制器（子类必须提供）
  InputController get inputController;

  /// 是否群聊模式（子类必须提供）
  bool get isGroupChat;

  // ===========================================================================
  // @提及状态
  // ===========================================================================

  /// 当前 @提及检测结果
  MentionDetectionResult _mentionResult = MentionDetectionResult.empty;

  /// 获取当前 @提及状态（供 UI 使用）
  MentionDetectionResult get mentionResult => _mentionResult;

  /// @提及面板的 GlobalKey（用于键盘控制）
  final GlobalKey<MentionOverlayState> mentionOverlayKey = GlobalKey();

  /// 已提及的成员列表（用于发送时转换格式）
  ///
  /// key: nickname, value: MentionableMember
  final Map<String, MentionableMember> _mentionedMembers = {};

  /// 获取已提及的成员列表
  Map<String, MentionableMember> get mentionedMembers => _mentionedMembers;

  /// 清空已提及的成员列表（发送消息后调用）
  void clearMentionedMembers() {
    _mentionedMembers.clear();
  }

  // ===========================================================================
  // @提及检测
  // ===========================================================================

  /// 检测 @提及
  ///
  /// 在文本变化时调用，更新 _mentionResult 状态
  void detectMentionInText() {
    if (!isGroupChat) return;

    final text = inputController.text;
    final cursor = inputController.cursorPosition;
    final newResult = detectMention(text, cursor);

    if (newResult.isActive != _mentionResult.isActive ||
        newResult.query != _mentionResult.query) {
      // 🔧 检测面板是否刚被激活（从不活跃变为活跃）
      final justActivated = newResult.isActive && !_mentionResult.isActive;

      setState(() {
        _mentionResult = newResult;
      });

      // 面板刚激活时触发钩子
      if (justActivated) {
        onMentionPanelActivated();
      }
    }
  }

  /// @提及面板激活时的钩子
  ///
  /// 子类可重写此方法，在 @ 面板首次显示时执行额外逻辑
  /// 例如：检查成员昵称是否为空并显示提示
  void onMentionPanelActivated() {
    // 默认空实现，子类可重写
  }

  // ===========================================================================
  // 键盘事件处理
  // ===========================================================================

  /// @面板键盘事件处理
  ///
  /// 当 @面板显示时，拦截上下箭头和 Enter 键
  /// 返回 KeyEventResult.handled 阻止事件继续传播
  ///
  /// 在 build 中使用：
  /// ```dart
  /// Focus(
  ///   onKeyEvent: (node, event) {
  ///     if (!mentionResult.isActive) return KeyEventResult.ignored;
  ///     return handleMentionKeyEvent(event);
  ///   },
  ///   child: ...
  /// )
  /// ```
  KeyEventResult handleMentionKeyEvent(KeyEvent event) {
    // 只处理按下事件
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }

    final overlayState = mentionOverlayKey.currentState;
    if (overlayState == null) {
      return KeyEventResult.ignored;
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        overlayState.moveSelectionUp();
        return KeyEventResult.handled; // 阻止光标移动
      case LogicalKeyboardKey.arrowDown:
        overlayState.moveSelectionDown();
        return KeyEventResult.handled; // 阻止光标移动
      case LogicalKeyboardKey.enter:
        // Enter 键确认选择（不换行）
        overlayState.confirmSelection();
        return KeyEventResult.handled; // 阻止换行
      case LogicalKeyboardKey.escape:
        // Esc 键关闭面板
        closeMentionPanel();
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
  }

  // ===========================================================================
  // 成员选择
  // ===========================================================================

  /// @提及成员选中回调
  ///
  /// 在输入框中只显示 @nickname（用户友好），发送时转换为完整格式
  void onMentionMemberSelected(MentionableMember member) {
    final text = inputController.text;
    final startIndex = _mentionResult.startIndex;
    final cursorPos = inputController.cursorPosition;

    // 只插入 @nickname 格式（用户友好显示）
    final before = text.substring(0, startIndex);
    final after = text.substring(cursorPos);
    final displayMention = '@${member.nickname} ';
    final newText = '$before$displayMention$after';

    // 记录被 @ 的成员（发送时用于转换）
    _mentionedMembers[member.nickname] = member;

    // 更新文本
    inputController.text = newText;

    // 移动光标到插入文本之后
    final newCursorPos = startIndex + displayMention.length;
    inputController.setCursorPosition(newCursorPos);

    // 关闭 @提及面板
    closeMentionPanel();
  }

  /// 关闭 @提及面板
  void closeMentionPanel() {
    setState(() {
      _mentionResult = MentionDetectionResult.empty;
    });
  }
}
