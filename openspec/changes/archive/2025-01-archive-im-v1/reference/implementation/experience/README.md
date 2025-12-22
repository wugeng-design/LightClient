# IM功能实现经验文档

> **文档目的**：按功能分类记录实现思路、技术细节和注意事项  
> **适用对象**：开发团队、Code Reviewer、新成员  
> **最后更新**：2025-01-XX

---

## 📋 文档索引

### 核心功能（Core Features）

1. [连接与认证](./connection_and_auth.md) - XMPP连接、认证、平台分离
2. [联系人管理](./contact_management.md) - 添加/删除联系人、Roster管理
3. [消息收发](./message_sending.md) - 消息发送、自动持久化、乐观更新
4. [历史消息](./message_history.md) - MAM查询、分页、时间戳处理
5. [好友请求](./subscription_requests.md) - 订阅请求处理、双向订阅

### UI功能（UI Features）

6. [聊天列表](./chat_list.md) - 会话列表、时间格式化、未读徽章
7. [聊天详情](./chat_detail.md) - 消息显示、flutter_chat_ui集成、消息状态、长按菜单、表情选择器
8. [消息操作](./message_operations.md) - 复制、删除、转发、重试
9. [输入增强](./input_enhancements.md) - 表情选择器、文件选择器、@提及输入 ✅
10. [搜索功能](./search.md) - 消息搜索、关键词高亮
11. [未读管理](./unread_management.md) - 未读计数、自动标记已读
12. [时间显示](./time_display.md) - 时间格式化、差异化显示策略 ✅

### 数据层（Data Layer）

13. [数据库实现](./database.md) - Drift数据库、跨平台支持、Web端内存数据库 ✅

### 代码质量（Code Quality）

14. [代码质量](./code_quality.md) - 日志规范、代码注释、文档同步 ✅

---

## 📖 使用说明

每个文档包含：
- **实现状态** - 详细代码位置（行号）、Native/Web实现对比
- **技术细节** - 实现方式、技术选型、关键代码片段
- **注意事项** - 常见问题、限制、最佳实践
- **代码质量** - 架构评审、代码质量分析

---

## 🔍 快速查找

**按功能查找**：
- 想了解连接实现 → [连接与认证](./connection_and_auth.md)
- 想了解消息发送 → [消息收发](./message_sending.md)
- 想了解UI集成 → [聊天详情](./chat_detail.md)

**按问题查找**：
- flutter_chat_ui集成问题 → [聊天详情](./chat_detail.md)
- 平台差异处理 → [连接与认证](./connection_and_auth.md)
- 数据库设计 → [数据库实现](./database.md)

---

## 📚 相关文档

### 文档说明

**本目录**：按功能分类的详细实现经验，包含具体代码位置和技术细节

**已拆解完成**：
- ✅ 原 `GENERAL_IMPLEMENTATION_EXPERIENCE.md` 的内容已按功能拆解到本目录各文档中（原文档已归档）
- ✅ 消息状态、长按菜单、flutter_chat_ui集成经验 → `chat_detail.md`
- ✅ 表情选择器、文件选择器、@提及输入 → `input_enhancements.md`
- ✅ 时间格式化 → `time_display.md`
- ✅ Web平台数据库支持 → `database.md`
- ✅ 日志规范、代码注释、文档同步 → `code_quality.md`

### 其他相关文档
- [PENDING_TASKS.md](../../status/PENDING_TASKS.md) - 待完成任务（技术方案）
- [IM_FEATURE_BENCHMARK.md](../../status/IM_FEATURE_BENCHMARK.md) - 完整功能清单和行业对比

---

**维护者**: 项目团队  
**最后更新**: 2025-01-XX

