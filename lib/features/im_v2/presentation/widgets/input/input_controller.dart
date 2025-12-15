/// 输入控制器
///
/// Phase 12.1.3.6: Emoji 面板集成 - 输入控制器
///
/// 职责：
/// - 管理 TextEditingController 生命周期
/// - 处理光标位置
/// - 在光标位置插入文本/Emoji
/// - 提供可观察的文本状态
///
/// 设计原则：
/// - 单一职责：只处理文本编辑逻辑
/// - 可测试：纯 Dart 类，不依赖 Flutter Widget
/// - 可复用：可被 MessageInputArea、EmojiPanel 等组件共享
import 'package:flutter/material.dart';

/// 输入控制器
///
/// 封装 [TextEditingController]，提供更高级的文本编辑功能
///
/// 使用示例：
/// ```dart
/// final inputController = InputController();
///
/// // 插入 Emoji
/// inputController.insertText('😀');
///
/// // 获取当前文本
/// final text = inputController.text;
///
/// // 监听文本变化
/// inputController.addListener(() {
///   print('Text changed: ${inputController.text}');
/// });
///
/// // 释放资源
/// inputController.dispose();
/// ```
class InputController extends ChangeNotifier {
  /// 创建输入控制器
  ///
  /// [initialText] 初始文本（用于草稿恢复）
  InputController({String? initialText})
      : _textController = TextEditingController(text: initialText) {
    // 监听内部 TextEditingController 变化，转发通知
    _textController.addListener(_onTextControllerChanged);
  }

  /// 内部文本变化回调
  void _onTextControllerChanged() {
    notifyListeners();
  }

  /// 内部 TextEditingController
  final TextEditingController _textController;

  /// 是否已释放
  bool _isDisposed = false;

  // ===========================================================================
  // 公开属性
  // ===========================================================================

  /// 获取底层 TextEditingController
  ///
  /// 用于传递给 TextField
  TextEditingController get textController => _textController;

  /// 当前文本
  String get text => _textController.text;

  /// 设置文本
  set text(String value) {
    _textController.text = value;
    notifyListeners();
  }

  /// 当前文本是否为空
  bool get isEmpty => _textController.text.isEmpty;

  /// 当前文本是否非空
  bool get isNotEmpty => _textController.text.isNotEmpty;

  /// 当前文本是否有实际内容（去除空白后）
  bool get hasContent => _textController.text.trim().isNotEmpty;

  /// 当前光标位置
  int get cursorPosition {
    final selection = _textController.selection;
    // 如果有选中范围，返回选中结束位置
    if (selection.isValid) {
      return selection.baseOffset;
    }
    // 默认返回文本末尾
    return _textController.text.length;
  }

  /// 当前是否有选中的文本
  bool get hasSelection {
    final selection = _textController.selection;
    return selection.isValid && selection.start != selection.end;
  }

  /// 选中的文本
  String get selectedText {
    final selection = _textController.selection;
    if (!selection.isValid || selection.start == selection.end) {
      return '';
    }
    return _textController.text.substring(selection.start, selection.end);
  }

  // ===========================================================================
  // 公开方法
  // ===========================================================================

  /// 在光标位置插入文本
  ///
  /// 如果有选中的文本，会替换选中的文本
  ///
  /// [text] 要插入的文本（可以是 Emoji、普通文本等）
  void insertText(String text) {
    if (_isDisposed) return;

    final currentText = _textController.text;
    final selection = _textController.selection;

    // 计算插入位置
    int insertPosition;
    int deleteStart;
    int deleteEnd;

    if (selection.isValid && selection.start >= 0) {
      // 有效选区：在选区位置插入（替换选中内容）
      insertPosition = selection.start;
      deleteStart = selection.start;
      deleteEnd = selection.end;
    } else {
      // 无效选区：在末尾插入
      insertPosition = currentText.length;
      deleteStart = insertPosition;
      deleteEnd = insertPosition;
    }

    // 构建新文本
    final newText = currentText.substring(0, deleteStart) +
        text +
        currentText.substring(deleteEnd);

    // 计算新光标位置（在插入文本之后）
    final newCursorPosition = insertPosition + text.length;

    // 更新文本和光标
    _textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursorPosition),
    );

    notifyListeners();
  }

  /// 插入 Emoji
  ///
  /// 与 [insertText] 相同，但语义更明确
  void insertEmoji(String emoji) => insertText(emoji);

  /// 清空文本
  void clear() {
    if (_isDisposed) return;
    _textController.clear();
    notifyListeners();
  }

  /// 获取并清空文本
  ///
  /// 用于发送消息场景：获取文本后立即清空
  String getAndClear() {
    final currentText = text;
    clear();
    return currentText;
  }

  /// 设置光标位置
  void setCursorPosition(int position) {
    if (_isDisposed) return;
    final safePosition = position.clamp(0, _textController.text.length);
    _textController.selection = TextSelection.collapsed(offset: safePosition);
  }

  /// 选中指定范围的文本
  void setSelection(int start, int end) {
    if (_isDisposed) return;
    final textLength = _textController.text.length;
    final safeStart = start.clamp(0, textLength);
    final safeEnd = end.clamp(0, textLength);
    _textController.selection = TextSelection(
      baseOffset: safeStart,
      extentOffset: safeEnd,
    );
  }

  /// 选中全部文本
  void selectAll() {
    if (_isDisposed) return;
    setSelection(0, _textController.text.length);
  }

  /// 删除选中的文本
  void deleteSelection() {
    if (_isDisposed) return;
    final selection = _textController.selection;
    if (!selection.isValid || selection.start == selection.end) {
      return;
    }

    final currentText = _textController.text;
    final newText = currentText.substring(0, selection.start) +
        currentText.substring(selection.end);

    _textController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: selection.start),
    );

    notifyListeners();
  }

  /// 添加文本变化监听器
  ///
  /// 当文本变化时会调用 [listener]
  void addTextListener(VoidCallback listener) {
    _textController.addListener(listener);
  }

  /// 移除文本变化监听器
  void removeTextListener(VoidCallback listener) {
    _textController.removeListener(listener);
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    _isDisposed = true;
    _textController.removeListener(_onTextControllerChanged);
    _textController.dispose();
    super.dispose();
  }
}
