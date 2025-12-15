/// 键盘管理器
///
/// Phase 12.1.3.6: Emoji 面板集成 - 键盘管理
///
/// 职责：
/// - 管理软键盘和 Emoji 面板的互斥显示
/// - 处理键盘/面板切换动画
/// - 记录键盘高度用于面板高度适配
///
/// 设计原则：
/// - 状态管理：使用 ChangeNotifier 通知状态变化
/// - 平滑切换：键盘收起时显示面板，反之亦然
import 'package:flutter/material.dart';

/// 输入面板类型
enum InputPanelType {
  /// 无面板（仅软键盘或都不显示）
  none,

  /// Emoji 面板
  emoji,

  /// 附件选择面板（图片、视频、文件等）
  attachment,
}

/// 键盘管理器
///
/// 管理软键盘和扩展面板的互斥显示
///
/// 使用示例：
/// ```dart
/// class _InputWidgetState extends State<InputWidget> {
///   late final KeyboardManager _keyboardManager;
///   late final FocusNode _focusNode;
///
///   @override
///   void initState() {
///     super.initState();
///     _keyboardManager = KeyboardManager();
///     _focusNode = FocusNode();
///     _keyboardManager.setFocusNode(_focusNode);
///   }
///
///   @override
///   Widget build(BuildContext context) {
///     return ListenableBuilder(
///       listenable: _keyboardManager,
///       builder: (context, _) {
///         return Column(
///           children: [
///             TextField(focusNode: _focusNode, ...),
///             IconButton(
///               icon: Icon(Icons.emoji_emotions),
///               onPressed: () => _keyboardManager.togglePanel(InputPanelType.emoji),
///             ),
///             if (_keyboardManager.currentPanel == InputPanelType.emoji)
///               EmojiPanel(...),
///           ],
///         );
///       },
///     );
///   }
/// }
/// ```
class KeyboardManager extends ChangeNotifier {
  /// 创建键盘管理器
  KeyboardManager();

  /// 当前显示的面板类型
  InputPanelType _currentPanel = InputPanelType.none;

  /// 输入框的 FocusNode
  FocusNode? _focusNode;

  /// 记录的键盘高度（用于面板高度适配）
  double _keyboardHeight = 0;

  /// 默认面板高度（当无法获取键盘高度时使用）
  static const double defaultPanelHeight = 250;

  /// 是否正在切换面板（防止重复操作）
  bool _isSwitching = false;

  // ===========================================================================
  // 公开属性
  // ===========================================================================

  /// 当前显示的面板类型
  InputPanelType get currentPanel => _currentPanel;

  /// 是否显示 Emoji 面板
  bool get isEmojiPanelVisible => _currentPanel == InputPanelType.emoji;

  /// 是否显示附件面板
  bool get isAttachmentPanelVisible => _currentPanel == InputPanelType.attachment;

  /// 是否有面板显示
  bool get isPanelVisible => _currentPanel != InputPanelType.none;

  /// 获取面板高度
  ///
  /// 优先使用记录的键盘高度，否则使用默认高度
  double get panelHeight =>
      _keyboardHeight > 0 ? _keyboardHeight : defaultPanelHeight;

  /// 是否正在切换
  bool get isSwitching => _isSwitching;

  // ===========================================================================
  // 配置方法
  // ===========================================================================

  /// 设置 FocusNode
  ///
  /// 必须在使用前调用，用于控制键盘的显示/隐藏
  void setFocusNode(FocusNode focusNode) {
    _focusNode = focusNode;
  }

  /// 更新键盘高度
  ///
  /// 应在 build 方法中调用，用于记录键盘高度
  ///
  /// ```dart
  /// @override
  /// Widget build(BuildContext context) {
  ///   final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
  ///   _keyboardManager.updateKeyboardHeight(keyboardHeight);
  ///   ...
  /// }
  /// ```
  void updateKeyboardHeight(double height) {
    if (height > 0 && height != _keyboardHeight) {
      _keyboardHeight = height;
      // 不需要 notifyListeners，因为这只是记录高度
    }
  }

  // ===========================================================================
  // 面板控制
  // ===========================================================================

  /// 切换面板
  ///
  /// [panelType] 要显示的面板类型
  ///
  /// 逻辑：
  /// - 如果当前显示的是该面板 → 关闭面板，显示键盘
  /// - 如果当前显示的是其他面板 → 切换到该面板
  /// - 如果当前无面板（键盘显示中）→ 收起键盘，显示面板
  Future<void> togglePanel(InputPanelType panelType) async {
    if (_isSwitching) return;
    _isSwitching = true;

    try {
      if (_currentPanel == panelType) {
        // 当前显示的是该面板 → 关闭面板，显示键盘
        await _showKeyboard();
      } else if (_currentPanel != InputPanelType.none) {
        // 当前显示的是其他面板 → 直接切换
        _currentPanel = panelType;
        notifyListeners();
      } else {
        // 当前无面板（键盘显示中）→ 收起键盘，显示面板
        await _hideKeyboardAndShowPanel(panelType);
      }
    } finally {
      _isSwitching = false;
    }
  }

  /// 显示键盘，隐藏面板
  Future<void> showKeyboard() async {
    if (_isSwitching) return;
    _isSwitching = true;

    try {
      await _showKeyboard();
    } finally {
      _isSwitching = false;
    }
  }

  /// 隐藏所有（键盘和面板）
  Future<void> hideAll() async {
    if (_isSwitching) return;
    _isSwitching = true;

    try {
      _currentPanel = InputPanelType.none;
      _focusNode?.unfocus();
      notifyListeners();
    } finally {
      _isSwitching = false;
    }
  }

  // ===========================================================================
  // 私有方法
  // ===========================================================================

  /// 显示键盘
  Future<void> _showKeyboard() async {
    _currentPanel = InputPanelType.none;
    notifyListeners();

    // 延迟一帧后请求焦点，确保面板已隐藏
    await Future.delayed(const Duration(milliseconds: 50));
    _focusNode?.requestFocus();
  }

  /// 隐藏键盘并显示面板
  Future<void> _hideKeyboardAndShowPanel(InputPanelType panelType) async {
    // 先取消焦点（收起键盘）
    _focusNode?.unfocus();

    // 等待键盘收起动画
    await Future.delayed(const Duration(milliseconds: 100));

    // 显示面板
    _currentPanel = panelType;
    notifyListeners();
  }

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  @override
  void dispose() {
    // 不需要 dispose _focusNode，因为它是外部传入的
    super.dispose();
  }
}
