/// IM 事件基类（Core 层）
///
/// 此类定义在 Core 层，供 EventBus 使用。
/// Domain 层的 [IMEvent] 继承此类，保持分层正确。
///
/// 设计决策：
/// - Core 层定义基础接口
/// - Domain 层定义具体事件类型
/// - 避免 Core → Domain 的依赖违反
library;

/// IM 事件基类
///
/// 所有 IM 事件必须继承此类
abstract class IMEventBase {
  /// 事件发生时间
  DateTime get timestamp;

  /// 事件类型名称（用于日志/调试）
  String get eventType => runtimeType.toString();
}
