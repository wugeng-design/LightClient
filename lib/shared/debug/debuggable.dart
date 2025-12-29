/// Debuggable Mixin - 可调试对象接口
///
/// 为领域对象提供统一的调试信息接口，
/// 便于在 Debug 工具中展示对象状态。
///
/// 使用示例：
/// ```dart
/// class Conversation with Debuggable {
///   @override
///   String get debugTitle => 'Conversation: $name';
///
///   @override
///   Map<String, dynamic> get debugInfo => {
///     'id': id,
///     'name': name,
///     'unreadCount': unreadCount,
///     'lastMessageTime': lastMessageTime?.toIso8601String(),
///   };
/// }
/// ```
///
/// 在 Debug 面板中使用：
/// ```dart
/// if (object is Debuggable) {
///   print(object.debugTitle);
///   print(object.debugInfo);
/// }
/// ```
library;

/// 可调试对象 Mixin
///
/// 实现此接口的对象可以在 Debug 工具中展示其状态信息
mixin Debuggable {
  /// 调试标题
  ///
  /// 用于在 Debug 面板中显示的简短标识
  /// 例如: "Conversation: 张三", "Message: msg_123"
  String get debugTitle;

  /// 调试信息
  ///
  /// 返回对象的关键状态信息，用于调试展示
  /// 应该只包含可序列化的基本类型
  Map<String, dynamic> get debugInfo;

  /// 格式化的调试输出
  ///
  /// 返回可读的多行文本表示
  String get debugDescription {
    final buffer = StringBuffer();
    buffer.writeln('━━━ $debugTitle ━━━');
    for (final entry in debugInfo.entries) {
      buffer.writeln('  ${entry.key}: ${entry.value}');
    }
    return buffer.toString();
  }
}

/// Debuggable 扩展：便捷方法
extension DebuggableExtension on Debuggable {
  /// 打印调试信息到控制台
  void printDebug() {
    // ignore: avoid_print
    print(debugDescription);
  }

  /// 获取 JSON 格式的调试信息
  Map<String, dynamic> toDebugJson() {
    return {
      'title': debugTitle,
      'info': debugInfo,
    };
  }
}
