# Spec: connection-reliability

## Overview

修复连接可靠性问题，解决"僵尸连接"和多设备消息路由问题，确保消息可靠到达。

## ADDED Requirements

### Requirement: Presence Priority 配置

系统 MUST 在发送 Presence 时设置合理的优先级，确保多设备场景下消息路由正确。

#### Scenario: 发送带优先级的 Presence

```gherkin
Given 用户登录成功
When 发送初始 Presence
Then Presence 包含 priority 属性
And priority 值为 20（或其他正值）
```

#### Scenario: 多设备优先级竞争

```gherkin
Given 用户在 iPhone (priority=20) 和 Web (priority=10) 上都在线
When 对方发送消息
Then 服务器优先将消息路由到 iPhone
```

### Requirement: 消息缓冲区容量

系统 MUST 有足够大的消息缓冲区，避免在初始化期间丢失消息。

#### Scenario: 缓冲区容纳大量消息

```gherkin
Given XmppStreamBridge 尚未初始化
When 连续收到 500 条消息
Then 所有消息都被缓冲
And 初始化完成后全部投递
```

#### Scenario: 缓冲区溢出警告

```gherkin
Given 缓冲区已满 (1000 条)
When 继续收到新消息
Then 记录警告日志
And 丢弃最早的消息以腾出空间
```

### Requirement: Carbons 启用等待

系统 MUST 等待 Carbons 启用完成后再发送 Presence，确保多设备消息同步生效。

#### Scenario: Carbons 启用顺序

```gherkin
Given 用户登录成功
When 开始会话初始化
Then 先执行 await enableCarbons()
And 等待 Carbons 启用成功或超时
Then 再发送初始 Presence
```

#### Scenario: Carbons 启用超时

```gherkin
Given Carbons 启用请求已发送
When 5 秒内无响应
Then 超时并记录警告
And 继续发送 Presence（降级为单设备模式）
```

### Requirement: CSI 状态管理

系统 MUST 在应用生命周期变化时发送 CSI (Client State Indication) 通知服务器。

#### Scenario: 应用进入后台

```gherkin
Given 应用在前台运行
When 应用进入后台
Then 发送 CSI inactive 通知
And 服务器可能延迟发送非紧急消息
```

#### Scenario: 应用返回前台

```gherkin
Given 应用在后台
When 应用返回前台
Then 发送 CSI active 通知
And 服务器立即发送所有待处理消息
```

### Requirement: 连接健康检测

系统 MUST 能够检测"僵尸连接"（看似连接但实际断开）。

#### Scenario: 心跳超时检测

```gherkin
Given XMPP 连接已建立
And 心跳间隔为 60 秒
When 连续 2 次心跳无响应
Then 判定为僵尸连接
And 触发自动重连
```

#### Scenario: 消息发送超时检测

```gherkin
Given 用户发送消息
When 30 秒内未收到服务器确认
Then 判定连接可能异常
And 尝试发送 Ping 验证
And 如果 Ping 失败则触发重连
```

## Technical Notes

### Presence Priority 修复

```dart
// xmpp_connection.dart
void _sendInitialPresence() {
  final presence = Presence()
    ..priority = 20;  // ✅ 设置优先级

  whixp.send(presence);
  imLog('发送 Presence, priority=20', tag: 'XmppConnection');
}
```

### 缓冲区容量增加

```dart
// xmpp_connection.dart
class _BufferedBroadcastController<T> {
  // ❌ 原来: static const int _maxBufferSize = 100;
  static const int _maxBufferSize = 1000;  // ✅ 增加到 1000

  final _buffer = Queue<T>();

  void add(T event) {
    if (!hasListeners) {
      if (_buffer.length >= _maxBufferSize) {
        final dropped = _buffer.removeFirst();
        imLogWarn('缓冲区已满，丢弃消息: $dropped', tag: 'Buffer');
      }
      _buffer.add(event);
    } else {
      _controller.add(event);
    }
  }
}
```

### Carbons 等待启用

```dart
// xmpp_connection.dart
Future<void> _startSession() async {
  // 1. 先启用 Carbons 并等待
  final carbonsResult = await Carbons.enableSafe()
      .timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          imLogWarn('Carbons 启用超时', tag: 'XmppConnection');
          return CarbonsResult.fail('timeout');
        },
      );

  if (!carbonsResult.success) {
    imLogWarn('Carbons 启用失败，多设备同步可能不可用', tag: 'XmppConnection');
  }

  // 2. 然后发送 Presence
  _sendInitialPresence();

  // 3. 启动心跳
  _heartbeatManager.start();
}
```

### CSI 集成

```dart
// lib/features/im_v2/data/xmpp/csi_manager.dart
class CsiManager {
  final Whixp _whixp;
  bool _isActive = true;

  CsiManager(this._whixp);

  /// 应用进入前台
  void setActive() {
    if (_isActive) return;
    _isActive = true;

    // 发送 CSI active
    final active = CSIActive();
    _whixp.send(active);
    imLog('CSI: active', tag: 'CsiManager');
  }

  /// 应用进入后台
  void setInactive() {
    if (!_isActive) return;
    _isActive = false;

    // 发送 CSI inactive
    final inactive = CSIInactive();
    _whixp.send(inactive);
    imLog('CSI: inactive', tag: 'CsiManager');
  }
}

// 集成到 AppLifecycle
class ImLifecycleCoordinator {
  late final CsiManager _csiManager;

  void _setupAppLifecycleListener() {
    WidgetsBinding.instance.addObserver(_AppLifecycleObserver(
      onResumed: () => _csiManager.setActive(),
      onPaused: () => _csiManager.setInactive(),
    ));
  }
}
```

### 僵尸连接检测

```dart
// lib/features/im_v2/data/xmpp/connection_health_monitor.dart
class ConnectionHealthMonitor {
  final Whixp _whixp;
  int _missedHeartbeats = 0;
  static const int _maxMissedHeartbeats = 2;

  void onHeartbeatTimeout() {
    _missedHeartbeats++;
    imLogWarn('心跳超时 ($_missedHeartbeats/$_maxMissedHeartbeats)',
              tag: 'HealthMonitor');

    if (_missedHeartbeats >= _maxMissedHeartbeats) {
      _triggerReconnect();
    }
  }

  void onHeartbeatSuccess() {
    _missedHeartbeats = 0;
  }

  /// 检测消息发送是否正常
  Future<bool> verifyConnection() async {
    try {
      await _whixp.ping().timeout(const Duration(seconds: 10));
      return true;
    } catch (e) {
      imLogWarn('连接验证失败: $e', tag: 'HealthMonitor');
      return false;
    }
  }

  void _triggerReconnect() {
    imLogWarn('检测到僵尸连接，触发重连', tag: 'HealthMonitor');
    _whixp.disconnect();
    // 重连由 ConnectionProvider 自动处理
  }
}
```

### 诊断日志增强

```dart
// 添加关键路径日志，便于排查问题
class DiagnosticLogger {
  static void logMessageFlow(String stage, Message message) {
    imLog(
      '消息流转 [$stage]: '
      'id=${message.id}, '
      'from=${message.from}, '
      'type=${message.type}, '
      'time=${DateTime.now().toIso8601String()}',
      tag: 'MessageDiag',
    );
  }

  static void logConnectionState(String event, Map<String, dynamic> details) {
    imLog(
      '连接状态 [$event]: ${details.entries.map((e) => '${e.key}=${e.value}').join(', ')}',
      tag: 'ConnectionDiag',
    );
  }
}

// 使用示例
// xmpp_connection.dart
void _handleMessage(Message message) {
  DiagnosticLogger.logMessageFlow('whixp_received', message);
  _messageController.add(message);
}

// receive_coordinator.dart
void ingestMessage(Message message) {
  DiagnosticLogger.logMessageFlow('coordinator_ingested', message);
  // ...
}
```
