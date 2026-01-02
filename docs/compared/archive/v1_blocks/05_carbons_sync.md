# Block 05: Carbons 多设备同步 (XEP-0280)

> 对比 Conversations、whixp、arise_edx 的 Message Carbons 实现

---

## 1. 功能概述

**XEP-0280 Message Carbons** 允许用户在所有在线客户端之间保持消息同步。核心功能：

1. **发送 Carbon**: 用户从设备 A 发送消息时，设备 B 也会收到这条消息的副本
2. **接收 Carbon**: 用户从设备 A 收到消息时，设备 B 也会收到通知
3. **私密消息**: 支持 `<private/>` 元素排除某些消息不被转发

---

## 2. 三方实现对比

### 2.1 Conversations - 简洁实现

**文件**: `xmpp/manager/CarbonsManager.java` (62 行)

```java
public class CarbonsManager extends AbstractManager {
    private boolean enabled = false;

    // 绑定时设置初始状态（Resume 场景）
    public void setEnabledOnBind(final boolean enabledOnBind) {
        this.enabled = enabledOnBind;
    }

    // 启用 Carbons
    public void enable() {
        final var request = new Iq(Iq.Type.SET);
        request.addExtension(new Enable());
        final var future = this.connection.sendIqPacket(request);

        Futures.addCallback(future, new FutureCallback<>() {
            @Override
            public void onSuccess(final Iq result) {
                CarbonsManager.this.enabled = true;
                Log.d(Config.LOGTAG, "successfully enabled carbons");
            }

            @Override
            public void onFailure(@NonNull final Throwable throwable) {
                Log.d(Config.LOGTAG, "could not enable carbons", throwable);
            }
        });
    }

    // 检查服务器是否支持
    public boolean hasFeature() {
        return getManager(DiscoManager.class).hasServerFeature(Namespace.CARBONS);
    }
}
```

**接收处理**: 在 `MessageParser` 中检测 `<sent>` 和 `<received>` 元素，提取 forwarded 消息。

### 2.2 whixp - 完整 API 支持

**文件**: `lib/src/plugins/carbons/carbons.dart` (201 行)

```dart
class Carbons {
  static const String namespace = 'urn:xmpp:carbons:2';

  // 启用 Carbons（带错误处理）
  static Future<CarbonsResult> enableSafe() async {
    try {
      final iq = IQ(generateID: true)
        ..type = 'set'
        ..payload = const CarbonsEnable();

      final result = await iq.send();

      if (result.type == 'error') {
        return CarbonsResult.fail('Server returned error');
      }
      return CarbonsResult.ok;
    } catch (e) {
      return CarbonsResult.fail('Failed to enable carbons: $e');
    }
  }

  // 禁用 Carbons
  static Future<CarbonsResult> disableSafe() async { ... }

  // 检测是否是 Carbon 消息
  static bool hasCarbonCopy(XmlElement element);

  // 获取 Carbon 类型 ('sent' | 'received')
  static String? getCarbonType(XmlElement element);

  // 提取 forwarded 内的原始消息
  static XmlElement? extractForwardedMessage(XmlElement element);
}
```

**Stanza 定义** (`stanza.dart`):

```dart
// 启用/禁用请求
class CarbonsEnable extends Stanza { ... }
class CarbonsDisable extends Stanza { ... }

// Carbon 包装器
class CarbonsSent extends Stanza {
  final Forwarded? forwarded;
  factory CarbonsSent.fromXML(XmlElement node) { ... }
}

class CarbonsReceived extends Stanza {
  final Forwarded? forwarded;
  factory CarbonsReceived.fromXML(XmlElement node) { ... }
}
```

### 2.3 arise_edx - 业务层集成

**启用 Carbons** (`xmpp_connection.dart:1017-1026`):

```dart
/// 启用 Message Carbons (XEP-0280)
Future<void> _enableCarbons() async {
  final result = await Carbons.enableSafe();

  if (result.success) {
    imLogSuccess('Carbons 已启用', tag: 'XMPP');
  } else {
    imLogWarn('启用 Carbons 失败: ${result.error}', tag: 'XMPP');
  }
}
```

**触发时机** (`xmpp_connection.dart:755`):
```dart
// 在 session_start 后启用
imLog('   → 启用 Carbons...', tag: 'XMPP');
_enableCarbons();
```

**接收处理** (`message_parser.dart:74-87`):

```dart
// 检查是否是 Carbons 转发消息 (XEP-0280)
// Carbons <sent> - 自己在其他设备发送的消息
final carbonsSent = message.get<CarbonsSent>().firstOrNull;
if (carbonsSent != null) {
  imLog('检测到 Carbons <sent> 转发消息', tag: 'MessageParser');
  return _parseCarbonsForwardedMessage(carbonsSent.forwarded, isSent: true);
}

// Carbons <received> - 自己在其他设备收到的消息
final carbonsReceived = message.get<CarbonsReceived>().firstOrNull;
if (carbonsReceived != null) {
  imLog('检测到 Carbons <received> 转发消息', tag: 'MessageParser');
  return _parseCarbonsForwardedMessage(carbonsReceived.forwarded, isSent: false);
}
```

**Carbons 消息解析** (`message_parser.dart:287-360`):

```dart
/// 解析 Carbons 转发的消息 (XEP-0280)
ParsedMessage _parseCarbonsForwardedMessage(Forwarded? forwarded, {required bool isSent}) {
  if (forwarded == null) {
    throw FormatException('Carbons forwarded is null');
  }

  final innerMessage = forwarded.actual;
  if (innerMessage == null) {
    throw FormatException('Carbons forwarded missing inner message');
  }

  // 提取 delay timestamp
  DateTime? timestamp;
  final delay = forwarded.delay;
  if (delay?.stamp != null) {
    timestamp = DateTime.tryParse(delay!.stamp!);
  }

  // 解析内部消息的 XEP 扩展
  return _parseXepExtensionsFromMessage(innerMessage, ...);
}
```

---

## 3. 功能对比矩阵

| 功能 | Conversations | whixp | arise_edx | 状态 |
|------|---------------|-------|-----------|------|
| **启用 Carbons** | ✅ | ✅ | ✅ | 完整 |
| **禁用 Carbons** | ❌ 不支持 | ✅ | ❌ 未使用 | 无需求 |
| **错误处理** | ✅ callback | ✅ CarbonsResult | ✅ | 完整 |
| **服务器特性检测** | ✅ hasFeature() | ❌ | ❌ | 可改进 |
| **Resume 状态保持** | ✅ setEnabledOnBind | ❌ | ❌ | 需验证 |
| **解析 <sent>** | ✅ | ✅ | ✅ | 完整 |
| **解析 <received>** | ✅ | ✅ | ✅ | 完整 |
| **提取 forwarded** | ✅ | ✅ | ✅ | 完整 |
| **私密消息 <private/>** | ✅ | ❌ | ❌ | 低优先级 |

---

## 4. 消息流程

### 4.1 发送 Carbon 流程

```
设备 A 发送消息给 User B
    ↓
服务器收到消息
    ↓
服务器转发给 User B
    ↓
服务器检查设备 A 的其他在线资源
    ↓
向其他资源发送 <message><sent><forwarded>...</forwarded></sent></message>
    ↓
设备 B (同一用户) 收到 Carbons <sent>
    ↓
arise_edx MessageParser 检测到 CarbonsSent
    ↓
提取 forwarded 内的原始消息
    ↓
标记为 "自己发送" (isSent: true)
    ↓
存入本地数据库 (避免重复)
```

### 4.2 接收 Carbon 流程

```
User B 发送消息给 设备 A
    ↓
服务器收到消息
    ↓
服务器转发给设备 A 的所有在线资源
    ↓
设备 B (同一用户，不同资源) 收到 Carbons <received>
    ↓
arise_edx MessageParser 检测到 CarbonsReceived
    ↓
提取 forwarded 内的原始消息
    ↓
标记为 "对方发送" (isSent: false)
    ↓
存入本地数据库
```

---

## 5. 问题与改进点

### 5.1 当前问题

| 问题 | 严重度 | 说明 |
|------|--------|------|
| 无服务器特性检测 | P3 | 直接启用，不检查服务器是否支持 |
| Resume 后重复启用 | P3 | Session Resume 后可能不需要重新启用 |
| 无私密消息支持 | P4 | 某些消息（如 OTR）应该排除 |

### 5.2 改进建议

**1. 添加服务器特性检测**:
```dart
// 在启用前检查
if (await _discoManager.hasServerFeature('urn:xmpp:carbons:2')) {
  await _enableCarbons();
}
```

**2. Resume 状态保持**:
```dart
// 在 Session 类中记录 carbons 状态
class XmppSession {
  bool carbonsEnabled = false;

  // Resume 成功后不需要重新启用
  if (isResumed && carbonsEnabled) {
    return; // 跳过启用
  }
}
```

---

## 6. 文件索引

| 项目 | 文件 | 职责 |
|------|------|------|
| Conversations | `xmpp/manager/CarbonsManager.java` | Carbons 管理 |
| Conversations | `parser/MessageParser.java` | Carbon 消息解析 |
| whixp | `lib/src/plugins/carbons/carbons.dart` | Carbons API |
| whixp | `lib/src/plugins/carbons/stanza.dart` | Carbons stanza |
| arise_edx | `data/datasources/xmpp_connection.dart` | 启用 Carbons |
| arise_edx | `data/parsers/message_parser.dart` | Carbon 消息解析 |

---

## 7. 总结

| 维度 | 评估 |
|------|------|
| **功能完整性** | ✅ 核心功能完整（启用 + 接收处理） |
| **错误处理** | ✅ 使用 CarbonsResult 封装结果 |
| **与 MAM 配合** | ✅ Carbons 处理实时消息，MAM 处理离线消息 |
| **待改进** | 服务器特性检测、Resume 状态保持 |

**arise_edx 的 Carbons 实现满足基本需求，多设备同步功能正常。**

---

**最后更新**: 2026-01-01
