# XMPP 库选型决策：whixp vs Strophe.js

> **创建时间**: 2025-01-03
> **决策状态**: ✅ 已确定
> **决策结果**: 继续使用 whixp，Strophe.js 作为验证工具

---

## 1. 背景

在开发 AriseEdx IM 模块时，需要选择 XMPP 客户端库。主要候选方案：

| 库 | 语言 | 成熟度 |
|---|------|--------|
| **whixp** | Dart | 较新 (2022+) |
| **Strophe.js** | JavaScript | 非常成熟 (2008+) |

---

## 2. 候选方案对比

### 2.1 基本信息

| 属性 | Strophe.js | whixp |
|------|-----------|-------|
| **语言** | JavaScript | Dart |
| **运行环境** | 浏览器 / Node.js | Flutter / Dart VM |
| **传输支持** | BOSH + WebSocket | TCP + WebSocket (开发中) |
| **成熟度** | 非常成熟 (15+ 年) | 较新 (2-3 年) |
| **社区规模** | 大型活跃社区 | 小型社区 |
| **协议覆盖** | 完整核心 + 主要 XEP | 30+ XEP，部分有 bug |
| **GitHub Stars** | 3.8k+ | 50+ |

### 2.2 Strophe.js 优势

```
┌─────────────────────────────────────────────────────────────┐
│  Strophe.js 优点                                             │
│                                                              │
│  ✅ 经过 15+ 年生产验证                                       │
│  ✅ 协议实现几乎无 bug                                        │
│  ✅ 丰富的插件生态 (MUC, MAM, Roster, etc.)                  │
│  ✅ 文档完善，社区活跃                                        │
│  ✅ 被 Converse.js, Candy 等主流项目使用                     │
└─────────────────────────────────────────────────────────────┘
```

### 2.3 whixp 优势

```
┌─────────────────────────────────────────────────────────────┐
│  whixp 优点                                                  │
│                                                              │
│  ✅ 原生 Dart，无桥接开销                                     │
│  ✅ 与 Flutter 生态无缝集成                                   │
│  ✅ 可完全后台运行（移动端关键）                              │
│  ✅ 直接访问系统 Socket                                       │
│  ✅ 完整的 Dart stack trace，调试方便                        │
│  ✅ 可以自己修复 bug（有源码）                                │
└─────────────────────────────────────────────────────────────┘
```

---

## 3. 在 Mobile 上使用 Strophe.js 的可行性分析

### 方案 A: WebView 嵌入

```dart
// 通过 WebView 运行 Strophe.js
WebView(
  initialUrl: 'assets/xmpp_bridge.html',
  javascriptChannels: {
    JavascriptChannel(
      name: 'XmppBridge',
      onMessageReceived: (message) { /* 处理消息 */ },
    ),
  },
)
```

**问题**:

| 问题 | 严重程度 | 说明 |
|------|---------|------|
| 性能开销 | 🔴 严重 | WebView 是重量级组件，内存占用 50-100MB+ |
| 后台限制 | 🔴 严重 | iOS/Android 限制后台 WebView，IM 连接会断 |
| 桥接延迟 | 🟡 中等 | Dart ↔ JS 通信需序列化，每次调用增加 5-10ms |
| 调试困难 | 🟡 中等 | 问题发生在 WebView 内部，难以追踪 |
| 包体积 | 🟡 中等 | 需打包 WebView 引擎，增加 10-20MB |

**结论**: ❌ 不可行

### 方案 B: dart:js_interop (仅 Web)

```dart
@JS('Strophe.Connection')
class StropheConnection {
  external StropheConnection(String service);
  external void connect(String jid, String pass, Function callback);
}
```

**限制**: 仅 Flutter Web 可用，iOS/Android 不支持

**结论**: ⚠️ 仅适用于 Web 平台

### 方案 C: 继续使用 whixp

维持现有架构，修复遇到的 bug。

**结论**: ✅ 推荐方案

---

## 4. 决策理由

### 4.1 选择 whixp 的核心原因

```
┌─────────────────────────────────────────────────────────────┐
│  决策依据                                                    │
│                                                              │
│  1. 移动端后台运行是刚需                                     │
│     └── Strophe.js 在 WebView 中无法可靠后台运行              │
│                                                              │
│  2. 已有大量代码投入                                         │
│     ├── Riverpod 状态管理已集成                              │
│     ├── Drift 数据库已集成                                   │
│     ├── 30+ 个 IM UseCase 已实现                             │
│     └── 切换成本极高                                         │
│                                                              │
│  3. Bug 可以自己修复                                         │
│     ├── 我们有 whixp 源码访问权                              │
│     ├── 已修复 MAM FORM_TYPE bug                             │
│     └── 可以贡献回上游                                       │
│                                                              │
│  4. 代码统一性                                               │
│     └── 一套代码跑 iOS/Android/Web                           │
└─────────────────────────────────────────────────────────────┘
```

### 4.2 Strophe.js 的价值定位

```
┌─────────────────────────────────────────────────────────────┐
│  Strophe.js 在项目中的角色：验证工具 + 参考实现               │
│                                                              │
│  用途 1: 协议验证基准                                        │
│  ├── 对比 whixp 实现是否正确                                 │
│  └── 快速验证服务器行为                                      │
│                                                              │
│  用途 2: 调试工具                                            │
│  ├── tool/whixp/ws_debug.html                               │
│  ├── tool/whixp/ws_benchmark_standalone.html                │
│  └── 用于排查连接/协议问题                                   │
│                                                              │
│  用途 3: 学习参考                                            │
│  ├── 理解 XMPP 协议细节                                      │
│  └── 参考插件实现思路                                        │
└─────────────────────────────────────────────────────────────┘
```

---

## 5. 风险与缓解

| 风险 | 概率 | 影响 | 缓解措施 |
|------|------|------|----------|
| whixp 有未发现的 bug | 高 | 中 | 建立协议验证测试套件，用 Strophe.js 对比 |
| whixp 作者停止维护 | 中 | 低 | 我们可以 fork 并自行维护 |
| 性能不如 native 库 | 低 | 低 | Dart 性能足够，必要时可 FFI 调用 |

---

## 6. 行动计划

### 6.1 短期 (已完成/进行中)

- [x] 修复 MAM FORM_TYPE bug
- [x] 建立 Strophe.js 调试工具
- [ ] 完成 WebSocket 传输支持

### 6.2 中期

- [ ] 建立协议一致性测试套件
- [ ] 对比 whixp vs Strophe.js 所有关键操作
- [ ] 向 whixp 上游贡献修复

### 6.3 长期

- [ ] 评估是否需要 fork whixp
- [ ] 考虑贡献成为 whixp 维护者

---

## 7. 替代方案触发条件

如果出现以下情况，需重新评估：

1. **whixp 发现重大安全漏洞且无法修复**
2. **whixp 协议实现与服务器严重不兼容**
3. **出现成熟的 Dart XMPP 替代库**

---

## 8. 项目中的工具文件

```
arise_edx/tool/whixp/
├── ws_debug.html              # Strophe.js WebSocket 调试
├── ws_benchmark_standalone.html  # 连接性能测试
├── websocket_benchmark.html   # 基准测试
└── ws_connect_only.html       # 纯连接测试

使用方法:
1. 在浏览器中打开 HTML 文件
2. 输入服务器地址和凭证
3. 观察 Strophe.js 的协议交互
4. 与 whixp 行为对比
```

---

## 9. 总结

| 平台 | 推荐方案 | 备选 |
|------|---------|------|
| **iOS/Android** | whixp | 无可行替代 |
| **Flutter Web** | whixp | Strophe.js (如需要) |
| **调试/验证** | Strophe.js | - |

**最终决策**:
- 生产代码使用 **whixp**
- 测试验证使用 **Strophe.js**
- 两者互补，不是竞争关系

---

## 参考资料

- [whixp GitHub](https://github.com/vsevex/whixp)
- [Strophe.js 官网](https://strophe.im/strophejs/)
- [项目内 Strophe 工具](../../../../../../tool/whixp/)
- [XMPP 传输层对比](./XMPP_TRANSPORT_COMPARISON.md)

---

**决策人**: 项目团队
**最后更新**: 2025-01-03
