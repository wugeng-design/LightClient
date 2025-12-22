# IM 模块开发指南

> **适用范围**: Phase 11 及后续 IM 模块开发
> **目标**: 确保开发连续性、代码质量、用户掌控力
> **创建时间**: 2025-11-21

---

## 1. 开发流程（每个组件/功能）

### 1.1 标准流程

```
1. 需求确认（5分钟）
   ├─ 明确组件职责（单一职责原则）
   ├─ 确认输入输出接口
   ├─ 列出边界条件（空数据、加载中、错误）
   └─ 用户口头确认 ✓

2. 代码实现（主体时间）
   ├─ 每个组件独立文件
   ├─ 先写接口/类型定义
   ├─ 再写实现逻辑
   ├─ 单文件 < 300 行（强制红线）
   └─ 提供代码给用户

3. 强制理解检查（5分钟）⭐ 关键
   ├─ AI: "这个组件的核心职责是什么？"
   ├─ AI: "为什么这样设计？有什么替代方案？"
   ├─ 用户: 用自己的话回答
   └─ 理解确认后才继续下一个

4. 即时验证（5分钟）
   ├─ 热重载查看效果
   ├─ Light/Dark 主题切换测试
   ├─ 不同数据状态测试（空/加载/错误）
   └─ 用户反馈问题

5. 提交代码（2分钟）
   ├─ 每完成 1-2 个组件提交一次
   ├─ commit message 遵循规范
   └─ 更新 Todo 状态

6. 下一个组件
   └─ 重复 1-5
```

### 1.2 禁止事项

```
❌ 一次性生成多个组件后再验证
❌ 跳过理解检查直接继续
❌ 批量提交（一次提交 5+ 个文件）
❌ 不解释设计决策
❌ 生成超过 300 行的文件
```

---

## 2. 质量保证规则

### 2.1 规模控制红线（强制）

| 指标 | 红线 | 超过时行动 |
|------|------|-----------|
| **单文件行数** | < 300 行 | 立即拆分，不允许继续 |
| **单组件方法数** | < 10 个 | 考虑拆分职责或提取辅助类 |
| **组件嵌套层级** | < 5 层 | 提取子组件 |
| **单函数行数** | < 50 行 | 拆分为多个小函数 |
| **Provider 依赖数** | < 5 个 | 重新设计数据流 |

**检查时机**：
- 实现过程中：文件超过 250 行 → AI 提前警告
- 提交前：必须检查所有文件行数

### 2.2 强制理解检查点（关键）⭐

**每个组件完成后，AI 必须提问：**

```
1. "这个组件的核心职责是什么？"
   → 用户用一句话回答

2. "为什么这样设计？有什么替代方案？"
   → 用户说出设计理由

3. "这个组件的输入输出是什么？"
   → 用户说出接口定义
```

**用户回答正确后才继续，否则 AI 需要重新解释。**

### 2.3 设计一致性规范

#### 命名规范

```dart
// ✅ 正确
class ImAvatar extends StatelessWidget {}
class ImBadge extends StatelessWidget {}
class ImDesignTokens {}

// ❌ 错误
class Avatar extends StatelessWidget {}  // 缺少 Im 前缀
class ChatBadge extends StatelessWidget {}  // 不一致
```

#### 颜色/尺寸使用

```dart
// ✅ 正确：从 DesignTokens 取值
Container(
  width: ImDesignTokens.avatarSizeSmall,
  color: ImDesignTokens.primaryColor,
)

// ❌ 错误：硬编码
Container(
  width: 40.0,
  color: Color(0xFF07C160),
)
```

#### i18n 支持

```dart
// ✅ 正确：即使暂时硬编码也要标注
Text('会话列表')  // TODO: i18n → S.of(context).conversationList

// ✅ 更好：直接使用 i18n（如果已定义）
Text(S.of(context).conversationList)

// ❌ 错误：硬编码且无注释
Text('Conversations')
```

---

## 3. Sprint 执行规范

### 3.1 Sprint 结构（Phase 11）

```
Sprint UI-1: 基础组件 + ConversationList      (~8h)
Sprint UI-2: ChatDetail (消息展示)            (~8h)
Sprint UI-3: ChatDetail (消息输入) + Contact  (~10h)
Sprint UI-4: GroupDetail + Settings + Debug   (~8h)
Sprint UI-5: 响应式适配 + 主题 + i18n          (~6h)
```

### 3.2 每个 Sprint 的执行流程

```
Sprint 开始
├─ 1. 创建 Todo List（基于 PHASE_11_DUAL_TRACK_PLAN.md）
├─ 2. 逐个完成任务（遵循第1节流程）
├─ 3. 实时更新 Todo 状态
│     ├─ 开始任务 → in_progress
│     ├─ 完成任务 → completed（不批量）
│     └─ 遇到问题 → 新增 todo
├─ 4. Sprint 验收（所有验收标准通过）
└─ 5. 更新 DEVLOG.md

Sprint 验收标准示例（UI-1）:
- [ ] 会话列表展示10条假数据
- [ ] 置顶/删除滑动操作可用
- [ ] 未读角标正确显示
- [ ] 支持Light/Dark主题切换
```

### 3.3 提交规范

#### Commit Message 格式

```bash
<type>(im): <subject>

<body>

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Co-Authored-By: Claude <noreply@anthropic.com>
```

**Type 类型：**
- `feat`: 新功能
- `fix`: Bug 修复
- `refactor`: 重构
- `style`: UI/样式调整
- `docs`: 文档更新
- `test`: 测试相关
- `chore`: 构建/工具链

**示例：**

```bash
git commit -m "feat(im): add Avatar and Badge components

- ImAvatar: support placeholder and online status
- ImBadge: support count badge and red dot
- Add ImDesignTokens for color/size definitions

Estimated: 1h, Actual: 1.2h

🤖 Generated with [Claude Code](https://claude.com/claude-code)

Co-Authored-By: Claude <noreply@anthropic.com>"
```

#### 提交频率

```
✅ 好：小步提交
git commit  # Avatar 组件
git commit  # Badge 组件
git commit  # TimeLabel 组件

❌ 坏：批量提交
git commit  # Avatar + Badge + TimeLabel + ConversationTile
```

---

## 4. 技术栈约束

### 4.1 flutter_chat_ui 使用规范

**必须阅读**: `../flutter_chat_ui/docs/FLUTTER_CHAT_UI_GUIDE.md`

#### 关键规则

```dart
// ✅ 正确：消息 ID 使用 UUID
import 'package:uuid/uuid.dart';

final msg = TextMessage(
  id: const Uuid().v4(),  // 唯一 ID
  authorId: 'user_123',
  text: 'Hello',
  createdAt: DateTime.now().toUtc(),
);

// ❌ 错误：可能重复的 ID
final msg = TextMessage(
  id: '${Random().nextInt(1000)}',  // 可能冲突！
  // ...
);
```

```dart
// ✅ 正确：历史消息不动画
await controller.insertAllMessages(
  olderMessages,
  index: 0,
  animated: false,  // 性能优化
);

// ❌ 错误：不必要的动画
await controller.insertAllMessages(olderMessages, animated: true);
```

#### Builders 自定义

```dart
// 自定义消息渲染
Chat(
  builders: Builders(
    textMessageBuilder: (context, message, index, {
      required isSentByMe,
      groupStatus,
    }) {
      return ImTextMessageWidget(
        message: message,
        isSentByMe: isSentByMe,
      );
    },

    // 其他 16+ Builders...
  ),
)
```

### 4.2 Riverpod 状态管理规范

#### Provider 命名规范

```dart
// ✅ 正确
final conversationListProvider = StateNotifierProvider<...>(...);
final currentConversationProvider = StateProvider<Conversation?>(...)
final messageListProvider = FutureProvider.family<...>(...);

// ❌ 错误
final conversationProvider = ...;  // 太泛化
final provider1 = ...;  // 无意义命名
```

#### Provider 放置位置

```
presentation/providers/
├── conversation/
│   ├── conversation_list_provider.dart
│   ├── conversation_detail_provider.dart
│   └── conversation_state.dart (Freezed)
├── message/
│   ├── message_list_provider.dart
│   └── message_state.dart
└── mock/  ← Phase 11 假数据
    ├── mock_conversation_provider.dart
    └── mock_message_provider.dart
```

#### 假数据 Provider（Phase 11）

```dart
// Mock Provider 必须标注
@Deprecated('仅用于 UI 开发，集成时替换为真实 Provider')
final mockConversationProvider = Provider<List<Conversation>>((ref) {
  return [
    Conversation(id: '1', name: '张三', ...),
    Conversation(id: '2', name: '李四', ...),
    // ... 10条假数据，覆盖所有UI状态
  ];
});
```

### 4.3 时区处理规范 ⭐ 重要

**全局约定：统一使用 UTC 时间戳**

```dart
// ✅ 正确：全流程使用 UTC
// 1. 存储：UTC
final message = Message(
  createdAt: DateTime.now().toUtc(),  // 存储 UTC
);

// 2. 网络传输：UTC
final json = {'created_at': message.createdAt.toIso8601String()};  // UTC ISO8601

// 3. 内部流转：UTC
await repository.saveMessage(message);  // 传递 UTC

// 4. UI 显示：组件内部自动转本地时区
ImTimeLabel(utcTime: message.createdAt);  // 传入 UTC，组件内转换

// ❌ 错误：混用本地时间
final message = Message(
  createdAt: DateTime.now(),  // 错！应该用 .toUtc()
);
```

**检查清单**：
- [ ] 所有 `DateTime` 字段存储为 UTC
- [ ] 网络请求/响应使用 UTC ISO8601 格式
- [ ] UI 组件（ImTimeLabel）接收 UTC，内部转本地
- [ ] 避免使用 `DateTime.now()`，改用 `DateTime.now().toUtc()`

**常见错误**：
```dart
// ❌ 错误 1：存储本地时间
createdAt: DateTime.now()

// ✅ 正确
createdAt: DateTime.now().toUtc()

// ❌ 错误 2：手动转时区
final local = utcTime.toLocal();
Text(formatTime(local));

// ✅ 正确：让组件处理
ImTimeLabel(utcTime: utcTime)
```

### 4.4 目录结构规范

```
lib/features/im_v2/
├── core/
│   ├── config/
│   │   └── im_config.dart
│   └── metrics/
│       └── im_metrics.dart
├── domain/
│   ├── entities/
│   │   ├── conversation.dart
│   │   └── message.dart
│   └── events/
│       └── im_event.dart
├── data/
│   ├── database/
│   ├── pipeline/
│   └── parsers/
└── presentation/  ← Phase 11 重点
    ├── providers/
    │   ├── mock/  ← 假数据
    │   ├── conversation/
    │   └── message/
    ├── pages/
    │   ├── conversation_list_page.dart
    │   ├── chat_detail_page.dart
    │   └── ...
    ├── widgets/
    │   ├── base/  ← 基础组件
    │   │   ├── im_avatar.dart
    │   │   ├── im_badge.dart
    │   │   └── im_time_label.dart
    │   └── business/  ← 业务组件
    │       ├── conversation_tile.dart
    │       └── message_bubble.dart
    └── theme/
        └── im_design_tokens.dart
```

---

## 5. 验证与测试

### 5.1 即时验证清单

每个组件完成后必须验证：

```
UI 组件验证:
├─ [ ] 热重载查看效果
├─ [ ] Light/Dark 主题切换
├─ [ ] 不同数据状态
│   ├─ 空数据
│   ├─ 加载中
│   ├─ 错误状态
│   └─ 正常数据
├─ [ ] 不同屏幕尺寸（Mobile/Tablet）
└─ [ ] 交互反馈（点击/滑动）
```

### 5.2 测试编写（Phase 12+）

Phase 11 暂不强制要求测试，但需要：

```dart
// 组件设计时考虑可测试性
class ImAvatar extends StatelessWidget {
  final String userId;
  final double size;
  final String? avatarUrl;

  const ImAvatar({
    required this.userId,
    this.size = 40.0,
    this.avatarUrl,
  });

  // 明确的输入输出，易于测试
}
```

---

## 6. 会话连续性保障

### 6.1 会话开始时

AI 应检查：
```
1. 读取 DEVLOG.md 最后一条
   → "上次做到哪里了？"

2. 检查当前 Git 分支和未提交改动
   → "有未提交的代码吗？"

3. 恢复 Todo List（如果有进行中的 Sprint）
   → "继续 Sprint UI-X？"
```

### 6.2 会话结束前

AI 必须执行：
```
1. 更新 DEVLOG.md
   ├─ 今天完成了什么
   ├─ 正在进行什么
   ├─ 下一步计划什么
   └─ 重要决策记录

2. 确保代码已提交
   └─ git status 检查

3. 总结提醒
   └─ "今天完成了 X 个组件，下次从 Y 开始"
```

### 6.3 DEVLOG.md 更新格式

```markdown
## 2025-11-22

### 完成 - Sprint UI-1 (2/8)
- [x] ImDesignTokens 定义 (1h)
- [x] ImAvatar 组件 (0.5h)

### 进行中
- [ ] ImBadge 组件 (进行到 50%)

### 下一步
- ImTimeLabel 组件
- MockConversationProvider
- ConversationTile 组件

### 重要决策
- 颜色系统：使用微信绿 #07C160 作为 primary
- Avatar 占位符：使用用户名首字母 + 随机背景色
```

---

## 7. 常见问题处理

### 7.1 文件超过 300 行

```
触发时机: 文件达到 250 行时 AI 提前警告

处理方式:
1. 提取常量/配置到单独文件
2. 提取辅助函数到 utils
3. 拆分大组件为多个小组件
4. 提取 State 到单独文件（Freezed）

示例:
conversation_tile.dart (350 行)
↓ 拆分
├─ conversation_tile.dart (150 行)
├─ conversation_tile_avatar.dart (50 行)
├─ conversation_tile_content.dart (100 行)
└─ conversation_tile_actions.dart (50 行)
```

### 7.2 需求不明确

```
立即停止编码，调用 skill: "product-analyst"

示例：
用户: "添加消息撤回功能"
AI: "需求不够明确，建议先调用 product-analyst"
     [调用 skill]
     明确：时间限制？权限？UI反馈？
```

### 7.3 遇到技术难题

```
先尝试:
1. 查阅 flutter_chat_ui/docs/FLUTTER_CHAT_UI_GUIDE.md
2. 查阅 im_v1 参考实现
3. 搜索官方文档

仍未解决:
调用 skill: "tech-expert"
```

---

## 8. 检查清单模板

### Sprint 开始前

```
- [ ] 已阅读 PHASE_11_DUAL_TRACK_PLAN.md 对应 Sprint
- [ ] 已创建 Todo List
- [ ] 已明确验收标准
- [ ] Git 分支正确 (feature/im-v2)
```

### 每个组件完成后

```
- [ ] 代码实现完成
- [ ] 用户通过理解检查
- [ ] 热重载验证通过
- [ ] 提交代码 (git commit)
- [ ] 更新 Todo 状态 (completed)
```

### Sprint 完成后

```
- [ ] 所有验收标准通过
- [ ] 所有代码已提交
- [ ] DEVLOG.md 已更新
- [ ] 用户确认可以进入下一 Sprint
```

---

## 9. AI 职责清单

作为 AI 助手，我承诺：

1. **提前警告**
   - 文件超过 250 行 → 提醒拆分
   - 发现架构问题 → 立即指出
   - 违反规范 → 拒绝继续

2. **强制理解**
   - 每个组件完成后必须提问
   - 不理解不继续
   - 提供多种解释方式

3. **即时验证**
   - 提供测试代码/数据
   - 指导如何验证
   - 检查验收标准

4. **决策透明**
   - 解释为什么这样做
   - 提供替代方案
   - 记录重要决策

5. **流程遵守**
   - 严格按照本指南执行
   - 不跳过任何步骤
   - 会话结束前更新文档

---

## 10. 用户职责清单

作为开发者，你需要：

1. **确认需求**
   - 不清楚立即问
   - 不假设需求
   - 明确验收标准

2. **理解代码**
   - 用自己的话解释
   - 问不懂的地方
   - 记录关键知识点

3. **验证效果**
   - 每个组件完成后热重载
   - 测试不同状态
   - 反馈问题

4. **反馈质量**
   - 发现不对立即指出
   - 建议改进方案
   - 记录技术债务

---

**最后更新**: 2025-11-21
**下次 Review**: Sprint UI-1 完成后
