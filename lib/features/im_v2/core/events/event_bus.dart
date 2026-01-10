/// 统一事件总线
///
/// 职责：
/// - 将领域事件分发给所有订阅者
/// - 提供类型过滤的订阅方式
/// - 解耦事件生产者和消费者
///
/// 设计决策：
/// - EventBus 不持久化事件，只负责分发
/// - 持久化由 PersistenceQueue 在上游处理
/// - 瞬态事件（ChatState、Presence）仅通过 EventBus 分发
///
/// 使用示例：
/// ```dart
/// final eventBus = EventBus();
///
/// // 订阅所有事件
/// eventBus.stream.listen((event) => print(event));
///
/// // 订阅特定类型
/// eventBus.on<MessageReceived>().listen((event) {
///   print('新消息: ${event.message.body}');
/// });
///
/// // 发送事件
/// eventBus.emit(MessageReceived(message));
/// ```
library;

import 'dart:async';

import 'package:arise_edx/features/im_v2/core/events/im_event_base.dart';

/// 统一事件总线
///
/// 使用 broadcast StreamController 支持多订阅者
class EventBus {
  /// 事件流控制器
  final _controller = StreamController<IMEventBase>.broadcast();

  /// 已注册的订阅，按 key 追踪
  ///
  /// 用于防止内存泄漏，dispose 时自动取消所有订阅
  final Map<String, StreamSubscription<IMEventBase>> _subscriptions = {};

  /// 原始事件流
  ///
  /// 包含所有类型的事件，订阅者可自行过滤
  Stream<IMEventBase> get stream => _controller.stream;

  /// 按类型过滤的事件流
  ///
  /// 使用泛型约束，只返回指定类型的事件
  ///
  /// 示例：
  /// ```dart
  /// eventBus.on<MessageReceived>().listen((event) {
  ///   // event 已经是 MessageReceived 类型
  /// });
  /// ```
  Stream<T> on<T extends IMEventBase>() =>
      stream.where((event) => event is T).cast<T>();

  /// 订阅特定类型的事件（带追踪）
  ///
  /// [key] 订阅标识符，用于后续取消订阅
  /// [handler] 事件处理函数
  ///
  /// 示例：
  /// ```dart
  /// eventBus.subscribe<MessageReceived>('chat_page', (event) {
  ///   print('新消息: ${event.message.body}');
  /// });
  ///
  /// // 取消订阅
  /// eventBus.unsubscribe('chat_page');
  /// ```
  void subscribe<T extends IMEventBase>(String key, void Function(T event) handler) {
    // 先取消旧订阅（如果存在）
    unsubscribe(key);

    final subscription = on<T>().listen(handler);
    _subscriptions[key] = subscription as StreamSubscription<IMEventBase>;
  }

  /// 取消订阅
  ///
  /// [key] 订阅标识符
  void unsubscribe(String key) {
    final subscription = _subscriptions.remove(key);
    subscription?.cancel();
  }

  /// 发送事件
  ///
  /// 事件会被分发给所有订阅者
  void emit(IMEventBase event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  /// 批量发送事件
  ///
  /// 按顺序发送多个事件
  void emitAll(List<IMEventBase> events) {
    for (final event in events) {
      emit(event);
    }
  }

  /// 是否已关闭
  bool get isClosed => _controller.isClosed;

  /// 获取当前订阅数量
  int get subscriptionCount => _subscriptions.length;

  /// 获取所有订阅 key
  List<String> get subscriptionKeys => _subscriptions.keys.toList();

  /// 关闭事件总线
  ///
  /// 取消所有订阅并释放资源
  void dispose() {
    // 先取消所有订阅
    for (final subscription in _subscriptions.values) {
      subscription.cancel();
    }
    _subscriptions.clear();

    // 关闭控制器
    _controller.close();
  }
}
