# whixp 架构评审与技术反思

> **创建时间**: 2025-11-27
> **背景**: IM v2 开发完成后，发现 whixp 已有完整插件系统，arise_edx 重复实现了 ~350 行代码
> **结论**: 保持现有架构，记录经验教训

---

## 1. 问题发现

### 1.1 重复实现的代码

| 模块 | arise_edx 实现 | whixp 已有 | 重复行数 |
|------|---------------|-----------|---------|
| MAM 查询/解析 | message_serializer + iq_parser | MAM 插件 | ~150 行 |
| MUC 序列化 | message_serializer | Muc 插件 | ~100 行 |
| Roster 解析 | iq_parser | Roster 插件 | ~50 行 |
| RSM 分页 | 自己实现 | RSMSet | ~50 行 |
| **总计** | | | **~350 行** |

### 1.2 为什么最初没发现？

| 原因 | 说明 |
|------|------|
| **文档不足** | whixp 是个人维护的库，缺乏完整文档 |
| **调研不深** | 只看了基础 API（connect, send），没深入 plugins 目录 |
| **假设先行** | 假设"XMPP 库只提供连接"，没验证 |
| **时间压力** | 急于开工，跳过了深入调研 |

### 1.3 应该做但没做的事

```
✗ 没有完整阅读 whixp/lib/src/plugins/ 目录
✗ 没有查看 whixp 的 example 代码
✗ 没有对比 whixp 和其他 XMPP 库的架构
✗ 没有画出 whixp 内部架构图
```

---

## 2. whixp 插件架构分析

### 2.1 插件列表

whixp 提供 17 个插件：

```
whixp/lib/src/plugins/
├── bind/       # 资源绑定
├── csi/        # 客户端状态指示
├── delay/      # 延迟投递
├── disco/      # 服务发现
├── form/       # 数据表单
├── last/       # 最后活动
├── mam/        # 消息存档 ⭐
├── mechanisms/ # SASL 机制
├── muc/        # 多用户聊天 ⭐
├── ping/       # Ping
├── pubsub/     # 发布订阅
├── register/   # 注册
├── roster/     # 联系人列表 ⭐
├── rsm/        # 结果集管理 ⭐
├── sm/         # 流管理
├── starttls/   # TLS
└── version/    # 版本查询
```

### 2.2 插件设计模式

```dart
// Pattern 1: 静态方法 API
class CSI {
  static void sendInactive() => Transport.instance().send(const CSIInactive());
  static void sendActive() => Transport.instance().send(const CSIActive());
}

// Pattern 2: IQ 请求/响应
class MAM {
  static Future<IQ> queryArchive({
    Form? filter,
    RSMSet? pagination,
  }) async {
    final iq = IQ(generateID: true)
      ..type = iqTypeSet
      ..payload = MAMQuery(form: filter, rsm: pagination);
    return iq.send();
  }
}

// Pattern 3: Handler 注册
class PubSub {
  static void initialize() => Transport.instance().registerHandler(
    Handler('PubSub Event', (packet) => _handleEventItems(packet as Message))
      ..descendant('message/event/items'),
  );
}
```

### 2.3 数据流

```
应用层
  │
  ├─ 发送: MAM.queryArchive() → IQ.send() → Transport.send()
  │
  └─ 接收: Transport → Router → Handler → 回调
```

---

## 3. 架构对比

### 3.1 当前架构 (arise_edx 重复实现)

```
┌─────────────────────────────────────────────────────────┐
│                 Presentation Layer                       │
│         Riverpod Providers + flutter_chat_ui            │
└─────────────────────────────────────────────────────────┘
                          │
┌─────────────────────────────────────────────────────────┐
│                   Data Layer (arise_edx)                 │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │
│  │ SendCoord    │  │ RecvCoord    │  │ Parsers      │  │
│  │ Serializer   │  │ Processors   │  │ iq/msg/pres  │  │ ← 重复!
│  └──────────────┘  └──────────────┘  └──────────────┘  │
└─────────────────────────────────────────────────────────┘
                          │
┌─────────────────────────────────────────────────────────┐
│                     whixp (仅连接)                        │
│              Transport + Connection only                 │
└─────────────────────────────────────────────────────────┘
```

### 3.2 理想架构 (利用 whixp 插件)

```
┌─────────────────────────────────────────────────────────┐
│                 Presentation Layer                       │
│         Riverpod Providers + flutter_chat_ui            │
└─────────────────────────────────────────────────────────┘
                          │
┌─────────────────────────────────────────────────────────┐
│              Data Layer (薄封装)                          │
│  ┌────────────────────────────────────────────────────┐ │
│  │  WhixpAdapter (适配器模式)                          │ │
│  │  - 转换 whixp Stanza ↔ Domain Entity               │ │
│  │  - 注册事件监听 → 分发到 Repository                 │ │
│  └────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────┘
                          │
┌─────────────────────────────────────────────────────────┐
│                 whixp (完整使用)                          │
│  ┌─────────┐ ┌─────────┐ ┌─────────┐ ┌─────────┐       │
│  │   MAM   │ │   MUC   │ │ Roster  │ │ PubSub  │       │
│  └─────────┘ └─────────┘ └─────────┘ └─────────┘       │
│                    Transport + Handlers                  │
└─────────────────────────────────────────────────────────┘
```

### 3.3 代码量对比

| 层 | 当前 | 理想 | 节省 |
|---|------|------|------|
| 协议处理 | ~500 行 | ~65 行 | 87% |

---

## 4. 迁移评估

### 4.1 迁移难度

| 模块 | 难度 | 说明 |
|------|------|------|
| Roster | 低 | 可直接替换 |
| Version/CSI | 低 | 静态调用即可 |
| MAM | 中 | 需改造接收流程 |
| MUC | 中 | presence 处理需调整 |
| SendCoordinator | 高 | 架构变更 |
| ReceiveCoordinator | 高 | 被 Handler 替代 |

### 4.2 迁移成本

| 方案 | 工作量 | 风险 | 收益 |
|------|--------|------|------|
| 渐进迁移 | 2-3 天 | 低 | 减少 ~300 行 |
| 全面重构 | 1-2 周 | 高 | 架构更清晰 |
| **保持现状** | 0 | 0 | 已可正常工作 |

### 4.3 当前决策

**决策**: 保持现有架构

**原因**:
1. 功能已完整可用
2. 迁移风险大于收益
3. 架构统一性已建立
4. 代码量差异（~350 行）可接受

**状态**: 待定，后续根据需要再决定是否迁移

---

## 5. 功能边界设计

如果未来迁移，应遵循以下边界：

### 5.1 whixp 层（协议处理）

```
✅ 应该由 whixp 处理:
- XMPP 连接管理
- Stanza 序列化/反序列化
- XEP 协议实现 (MAM, MUC, Roster, RSM)
- IQ 请求/响应匹配
- 流特性协商 (SASL, TLS, SM)
- 心跳/Ping
- 重连逻辑
```

### 5.2 arise_edx 层（业务逻辑）

```
✅ 必须在 arise_edx:
- UI 组件 (flutter_chat_ui)
- Riverpod 状态管理
- 本地数据库 (Drift)
- 业务逻辑 (UseCase)
- 消息状态机 (sending → sent → delivered → read)
- 草稿管理
- 联系人缓存策略
- 离线队列
- 应用层事件 (EventBus)
```

### 5.3 适配层

```
WhixpAdapter 职责:
- Stanza ↔ Entity 转换
- 事件分发 (whixp → EventBus)
- 错误处理映射
```

---

## 6. 经验教训

### 6.1 技术选型清单

未来项目的第三方库调研清单：

```markdown
## 第三方库调研清单

### 1. 基础信息
- [ ] 库名称、版本、最后更新时间
- [ ] Star 数、Issue 活跃度
- [ ] 维护者背景

### 2. 架构分析 ⭐ 重点
- [ ] 完整阅读源码目录结构
- [ ] 识别所有模块/插件
- [ ] 画出内部架构图
- [ ] 理解数据流向

### 3. API 覆盖度
- [ ] 列出库提供的所有 API
- [ ] 对比项目需求，标注覆盖情况
- [ ] 识别需要自己实现的部分

### 4. 集成方案
- [ ] 设计适配层
- [ ] 明确边界（哪些用库，哪些自己写）
- [ ] 评估迁移成本

### 5. 风险评估
- [ ] 库的局限性
- [ ] 版本升级影响
- [ ] 备选方案
```

### 6.2 核心教训

1. **源码阅读是必须的** - 不能只看 README 和基础示例
2. **先调研后设计** - 不要假设库的能力边界
3. **架构图先行** - 画出库的内部结构再决定如何使用
4. **边界要清晰** - 明确哪些由库处理，哪些自己实现

---

## 7. 相关文件

- `arise_edx/lib/features/im_v2/data/outbound/message_serializer.dart` - 当前序列化实现
- `arise_edx/lib/features/im_v2/data/parsers/iq_parser.dart` - 当前解析实现
- `whixp/lib/src/plugins/` - whixp 插件目录
- `openspec/changes/add-im-v3/tasks.md` - 技术债务评估记录

---

## 8. 修复记录

2025-11-27 已完成的小修复（借鉴 whixp 完善 arise_edx）：

| 修复 | Commit | 说明 |
|------|--------|------|
| MAM RSM after 分页 | bf56967 | 添加 afterId 支持向前翻页 |
| RSM firstIndex | bf56967 | 解析 `<first index="X">` |
| MUC history/password | bf56967 | 加入房间时支持历史消息和密码 |

---

**最后更新**: 2025-11-27
