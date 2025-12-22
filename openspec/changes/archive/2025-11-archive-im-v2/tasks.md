# IM v2 已完成任务

> 归档说明: 此任务清单在 OpenSpec 引入前完成，后期整理归档

## 1. 架构重构
- [x] 1.1 建立 im_v2 目录结构
- [x] 1.2 定义 Core 层 (ImConfig, JidHelper, EventBus)
- [x] 1.3 定义 Domain Entity (ImMessage, Conversation, ContactInfo)
- [x] 1.4 建立 UseCase 层
- [x] 1.5 建立 Repository 接口

## 2. 数据层重构
- [x] 2.1 Pipeline 架构 (Inbound/Outbound)
- [x] 2.2 Parser 层 (Stanza → 中间数据)
- [x] 2.3 Processor 层 (中间数据 → Domain Entity)
- [x] 2.4 Mapper 层 (Domain ↔ Data 转换)
- [x] 2.5 新数据库表设计 (Groups 表)

## 3. Provider 重构
- [x] 3.1 拆分基础 Provider (appDatabaseProvider, etc.)
- [x] 3.2 conversationProvider (会话列表)
- [x] 3.3 conversationMessagesProvider (消息列表)
- [x] 3.4 UseCase Provider
- [x] 3.5 权限 Provider (imPermissionsProvider)

## 4. UI 重写 - Sprint UI-1~5
- [x] 4.1 ImDesignTokens 主题系统
- [x] 4.2 基础组件 (ImAvatar, ImBadge, ImTimeLabel)
- [x] 4.3 ConversationListPage
- [x] 4.4 ChatDetailPage
- [x] 4.5 ContactListPage
- [x] 4.6 GroupDetailPage
- [x] 4.7 ImSettingsPage
- [x] 4.8 ImDebugPageV2

## 5. Repository 重写 - Sprint R-1~5
- [x] 5.1 MessagingRepositoryImpl
- [x] 5.2 ConversationRepositoryImpl
- [x] 5.3 ContactRepositoryImpl
- [x] 5.4 GroupRepositoryImpl
- [x] 5.5 DAO 层增强

## 6. 核心 UseCase
- [x] 6.1 ConnectUseCase
- [x] 6.2 SendMessageUseCase
- [x] 6.3 GetConversationMessagesUseCase
- [x] 6.4 MarkMessageAsReadUseCase
- [x] 6.5 GetContactInfoUseCase
- [x] 6.6 RetractMessageUseCase
- [x] 6.7 EditMessageUseCase
- [x] 6.8 SearchMessagesUseCase

## 7. 权限控制
- [x] 7.1 ImPermissions 实体
- [x] 7.2 imPermissionsProvider
- [x] 7.3 UI 权限判断集成
- [x] 7.4 API 权限校验

## 8. 集成与测试
- [x] 8.1 UI 轨道 + Repository 轨道合并
- [x] 8.2 端到端流程验证
- [x] 8.3 多用户隔离测试
- [x] 8.4 主题切换测试

## 9. 文档更新
- [x] 9.1 CLASS_HIERARCHY.md
- [x] 9.2 IM_DEVELOPMENT_GUIDE.md
- [x] 9.3 架构分析文档

---

**完成率**: 100% (36/36 tasks)
**代码位置**: `lib/features/im_v2/`
**继承者**: `add-im-v3` (OpenSpec 管理)
