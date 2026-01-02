# Block 01: Stream Resume 消息重发机制

> 对比 Conversations、whixp、arise_edx 的 Stream Resume 实现差异

---

## 1. 功能概述

**XEP-0198 Stream Management Resume** 允许客户端在网络断开后恢复之前的会话，无需重新进行完整的 SASL 认证流程。关键功能：

1. **会话恢复**: 使用 `previd` 恢复之前的 stream
2. **消息确认**: 通过 `h` 值同步双方已收到的消息数
3. **未确认消息重发**: Resume 成功后，重发那些发送了但未被服务器确认的消息

---

## 2. 三方实现对比

### 2.1 Conversations (参考实现) - 完整实现

**文件**: `xmpp/XmppConnection.java:1143`

```java
private void processResumed(final Resumed resumed) {
    // 1. 验证 previd
    final var prevId = resumed.getPrevId();
    if (!prevId.equals(pendingResumeId)) {
        throw new StateChangingException("server tried resume with unknown id");
    }

    // 2. 处理服务器确认的消息数 - 移除已确认的
    final int serverCount = resumed.getHandled().get();
    acknowledgeStanzaUpTo(serverCount);

    // 3. ⭐ 收集未确认的消息
    final ArrayList<Stanza> failedStanzas = new ArrayList<>();
    for (int i = 0; i < this.mStanzaQueue.size(); ++i) {
        failedStanzas.add(mStanzaQueue.valueAt(i));
    }
    mStanzaQueue.clear();

    // 4. ⭐ 重发未确认的消息
    for (final Stanza packet : failedStanzas) {
        if (packet instanceof Message message) {
            // 标记消息为待发送状态
            mXmppConnectionService.markMessage(
                account, message.getTo().asBareJid(),
                message.getId(), Message.STATUS_UNSEND);
        }
        sendPacket(packet);  // 重发！
    }

    // 5. 更新状态
    this.smState = SMState.ENABLED;
}
```

**关键点**:
- 收集 `mStanzaQueue` 中所有未确认的 stanza
- 逐个重发
- 消息状态标记为 `STATUS_UNSEND` 触发 UI 更新

### 2.2 whixp (当前实现) - 缺失重发逻辑

**文件**: `whixp/lib/src/session.dart:45-108`

```dart
Future<bool> resume(
  String? fullJID, {
  required void Function() onResumeDone,
  required Future<bool> Function() onResumeFailed,
}) async {
  // ... 省略前置检查 ...

  final result = await Transport.instance().sendAwait<SMResumed, SMFailed>(
    'SM Resume Handler',
    resume,
    'sm:resumed',
    failurePacket: 'sm:failed',
  );

  if (result != null) {
    if (result is SMFailed) {
      // 失败处理...
    } else if (result is SMResumed) {
      Log.instance.info('[SM] ✅✅✅ Resume 成功!');
      Log.instance.info('[SM]   服务器 h=${(result).h}');

      // ❌ 问题: 没有处理服务器返回的 h 值
      // ❌ 问题: 没有收集未确认消息
      // ❌ 问题: 没有重发未确认消息

      onResumeDone.call();
      Transport.instance().emit('startSession');
    }
    return false;
  }
  // ...
}
```

**缺失的逻辑**:
1. 没有调用 `acknowledgeStanzaUpTo(h)` 处理服务器确认的消息
2. 没有获取 unacked 队列中的剩余消息
3. 没有重发这些消息

### 2.3 arise_edx - 依赖 whixp，无额外处理

**文件**: `lib/features/im_v2/data/datasources/xmpp_connection.dart`

arise_edx 的 `XmppConnection` 监听 whixp 的 `startSession` 事件，但没有对 Resume 后的消息重发做任何处理。

---

## 3. 数据存储对比

### 3.1 Conversations - 内存队列

```java
// XmppConnection.java
private final SparseArray<Stanza> mStanzaQueue = new SparseArray<>();

// 发送时加入队列
private synchronized void sendPacket(final Stanza packet) {
    if (inSmacksSession) {
        synchronized (mStanzaQueue) {
            mStanzaQueue.put(stanzasSent, packet);
            stanzasSent++;
        }
    }
    tagWriter.writeStanzaAsync(packet);
}

// 确认时移除
private boolean acknowledgeStanzaUpTo(final int h) {
    synchronized (mStanzaQueue) {
        for (int i = 0; i < mStanzaQueue.size(); i++) {
            if (mStanzaQueue.keyAt(i) < h) {
                mStanzaQueue.removeAt(i);
                i--;
            }
        }
    }
}
```

### 3.2 whixp - Hive 持久化

**文件**: `whixp/lib/src/database/controller.dart`

```dart
class HiveController {
  // unacked 消息存储
  static Box<String>? _unackeds;

  static Future<void> saveUnacked(int sequence, Stanza stanza) async {
    await _unackeds?.put(sequence, stanza.toXMLString());
  }

  static String? popUnacked() {
    if (_unackeds?.isEmpty ?? true) return null;
    final key = _unackeds!.keys.first;
    final value = _unackeds!.get(key);
    _unackeds!.delete(key);
    return value;
  }

  static List<String>? get unackeds {
    return _unackeds?.values.toList();
  }

  static int get unackedCount => _unackeds?.length ?? 0;
}
```

**问题**: 数据存在 Hive 中，但 `resume()` 成功后没有读取和重发。

---

## 4. 问题分析

### 4.1 当前问题

| 问题 | 严重度 | 影响 |
|------|--------|------|
| Resume 后不重发消息 | P0 | 用户发送的消息可能丢失 |
| 不处理服务器 h 值 | P1 | 无法正确确认哪些消息需要重发 |
| 无消息状态回调 | P2 | UI 无法显示"重发中"状态 |

### 4.2 用户感知的问题

1. **消息丢失**: 网络切换时发送的消息可能消失
2. **状态不一致**: 本地显示"已发送"但服务器未收到
3. **无感知**: 用户不知道消息需要重发

---

## 5. 修复方案

### 5.1 whixp 层修复 (推荐)

**修改文件**: `whixp/lib/src/session.dart`

```dart
Future<bool> resume(
  String? fullJID, {
  required void Function() onResumeDone,
  required Future<bool> Function() onResumeFailed,
  required void Function(List<Stanza> unackedStanzas) onResendRequired, // 新增
}) async {
  // ... 现有代码 ...

  if (result is SMResumed) {
    Log.instance.info('[SM] ✅✅✅ Resume 成功!');

    // 1. 处理服务器确认的消息
    final serverH = result.h ?? 0;
    final lastAck = state?.lastAck ?? 0;
    final numAcked = (serverH - lastAck) % _seq;

    // 2. 移除已确认的消息
    for (int i = 0; i < numAcked; i++) {
      StreamManagement.popFromUnackeds();
    }

    // 3. 收集剩余未确认消息
    final unackedRaws = StreamManagement.unackeds ?? [];
    final unackedStanzas = <Stanza>[];
    for (final raw in unackedRaws) {
      try {
        if (raw.startsWith('<message')) {
          unackedStanzas.add(Message.fromString(raw));
        } else if (raw.startsWith('<iq')) {
          unackedStanzas.add(IQ.fromString(raw));
        } else if (raw.startsWith('<presence')) {
          unackedStanzas.add(Presence.fromString(raw));
        }
      } catch (e) {
        Log.instance.warning('[SM] 解析 unacked stanza 失败: $e');
      }
    }

    // 4. 清空本地队列
    StreamManagement.clearUnackeds();

    // 5. 通知上层重发
    if (unackedStanzas.isNotEmpty) {
      Log.instance.info('[SM] 需要重发 ${unackedStanzas.length} 条消息');
      onResendRequired.call(unackedStanzas);
    }

    // 6. 重发这些消息（会自动重新加入 unacked 队列）
    for (final stanza in unackedStanzas) {
      Transport.instance().send(stanza);
    }

    onResumeDone.call();
    Transport.instance().emit('startSession');
  }
}
```

### 5.2 arise_edx 层修复 (配合方案)

**修改文件**: `lib/features/im_v2/data/datasources/xmpp_connection.dart`

```dart
// 监听消息确认事件
_whixp.on('ackedStanza', (stanza) {
  if (stanza is Message) {
    final messageId = stanza.id;
    // 更新本地消息状态为"已确认"
    _updateMessageStatus(messageId, MessageStatus.delivered);
  }
});

// 监听重发事件
_whixp.on('resendingStanza', (stanza) {
  if (stanza is Message) {
    final messageId = stanza.id;
    // 更新本地消息状态为"重发中"
    _updateMessageStatus(messageId, MessageStatus.sending);
  }
});
```

---

## 6. 验证方法

### 6.1 测试场景

1. **正常 Resume**:
   - 发送消息 → 立即断网 → 恢复网络
   - 期望: 消息被重发并最终送达

2. **部分确认**:
   - 发送 5 条消息 → 服务器确认 3 条 → 断网 → Resume
   - 期望: 只重发后 2 条

3. **全部未确认**:
   - 发送消息后立即断网（服务器未确认任何消息）
   - 期望: 所有消息被重发

### 6.2 日志验证

```
[SM] ✅✅✅ Resume 成功!
[SM]   服务器 h=15
[SM]   本地 lastAck=12
[SM]   需要确认 3 条消息
[SM]   剩余 unacked: 2 条
[SM]   开始重发...
[SM]   重发消息 id=msg_001
[SM]   重发消息 id=msg_002
```

---

## 7. 相关文件索引

| 项目 | 文件 | 作用 |
|------|------|------|
| Conversations | `xmpp/XmppConnection.java:1143` | `processResumed()` 参考实现 |
| whixp | `lib/src/session.dart:45-108` | `resume()` 需要修改 |
| whixp | `lib/src/database/controller.dart` | unacked 存储 |
| whixp | `lib/src/plugins/sm/feature.dart` | SM stanza 定义 |
| arise_edx | `im_v2/data/datasources/xmpp_connection.dart` | 上层连接管理 |

---

## 8. 优先级和工作量

| 任务 | 优先级 | 预估 |
|------|--------|------|
| whixp resume() 添加重发逻辑 | P0 | 2h |
| whixp 添加事件通知机制 | P1 | 1h |
| arise_edx 监听确认/重发事件 | P1 | 1h |
| 添加单元测试 | P2 | 2h |
| 添加集成测试 | P2 | 2h |

**总计**: ~8h

---

**最后更新**: 2026-01-01
