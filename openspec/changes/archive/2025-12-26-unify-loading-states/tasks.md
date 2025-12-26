# Tasks: 统一数据加载状态处理

## Phase 1: 基础设施 (P0)

### 1.1 错误处理工具
- [x] 重命名 `ErrorWidget` 为 `AppErrorWidget` 避免与 Flutter 内置冲突
- [x] `AppErrorWidget` 支持国际化重试按钮
- [x] 创建 `lib/core/utils/error_utils.dart`
  - [x] `ErrorUtils.extractMessage()` - 提取用户友好错误消息
  - [x] Release 模式隐藏技术细节
  - [x] 支持常见错误类型映射（DioException, StateError 等）

### 1.2 IM 模块状态组件改造
- [x] `conversation_list_states.dart` 国际化
  - [x] `ConversationListEmptyState` 使用 `l10n`
  - [x] `ConversationListErrorState` 隐藏 `error.toString()`，使用 `ErrorUtils`
  - [x] `ConversationListNotConnectedState` 使用 `l10n`
- [x] 添加缺失的国际化文本到 `app_localizations.dart`

## Phase 2: 页面改造 (P1)

### 2.1 已完成
- [x] `agreement_page.dart` - 使用 `LoadingWidget` + `AppErrorWidget`

### 2.2 全局页面
- [x] `home_page.dart`
  - [x] 移除 `_extractErrorMessage` 使用 `ErrorUtils`
  - [x] 下拉刷新失败显示 Toast（保留旧数据）
- [x] `homework_list_page.dart`
  - [x] 移除重复的 `_extractErrorMessage`
  - [x] 下拉刷新失败显示 Toast（保留旧数据）
- [x] `course_detail_page.dart`
  - [x] 移除 `_extractErrorMessage` 使用 `ErrorUtils`
- [x] `lesson_detail_page.dart`
  - [x] 移除 `_extractErrorMessage` 使用 `ErrorUtils`
- [x] `course_list_page.dart`
  - [x] 移除 `_extractErrorMessage` 使用 `ErrorUtils`

### 2.3 IM 页面
- [x] `conversation_list_page.dart`
  - [x] 使用改造后的 IM 状态组件 (Phase 1 已完成)
  - [x] 同步状态由 `ImConnectionBanner` 显示（事件驱动，数据来自数据库流）
- [x] `im_connection_banner.dart`
  - [x] 添加 `_buildSyncProgressBanner()` - 正常模式显示同步进度
  - [x] 非 Debug 模式：同步中显示 "正在同步消息..." + 小转轮
  - [x] 同步完成/未同步时自动隐藏
  - [x] 添加 `_buildUserFriendlyConnectionBanner()` - 微信风格连接状态
  - [x] 断开/错误时显示 "网络连接异常，点击重试"（不显示技术错误）
  - [x] 点击后触发重连
- [x] `group_members_page.dart`
  - [x] 下拉刷新失败显示 Toast（保留旧数据）
- [x] `group_detail_page.dart`
  - [x] 下拉刷新失败显示 Toast
- [x] `contact_list_page.dart`
  - [x] 使用 `ErrorUtils.extractMessage()` 隐藏技术错误
  - [x] 添加重试按钮
- [x] `media_list_page.dart`
  - [x] 完善错误处理（使用 `ErrorUtils.extractMessage()`）
  - [x] 添加重试机制（`ref.invalidate(mediaMessagesProvider)`）

### 2.4 局部组件
- [x] `course_selector_panel.dart`
  - [x] 使用 `ErrorUtils`
- [x] `class_selector_panel.dart`
  - [x] 使用 `ErrorUtils`

## Phase 3: 高级功能 (P2)

### 3.1 AsyncValueBuilder
- [x] 创建 `lib/shared/widgets/common/async_value_builder.dart`
  - [x] `AsyncValueBuilder<T>` - 标准版本
  - [x] `SliverAsyncValueBuilder<T>` - Sliver 版本
  - [x] 支持 `skipLoadingOnRefresh` 刷新时保留旧数据
  - [x] 自动使用 `ErrorUtils.extractMessage()` 处理错误
  - [x] 可选重试按钮（传入 `onRetry` 即显示）
  - [x] Debug 模式显示可折叠的原始错误详情区域
- [x] 页面迁移到 AsyncValueBuilder（8 个页面）
  - [x] `group_detail_page.dart`
  - [x] `group_members_page.dart`
  - [x] `pending_subscriptions_page.dart`
  - [x] `message_search_page.dart`
  - [x] `device_management_page.dart`
  - [x] `forward_message_sheet.dart`
  - [x] `contact_picker_page.dart`
  - [x] `group_invitations_page.dart`
- [x] 跳过的页面（有特殊逻辑）
  - `course_list_page.dart` - data 回调有 setState 副作用
  - `chat_settings_page.dart` - Debug 页面，多处 .when()

### 3.2 文档
- [x] 更新 `LOADING_STATE_GUIDE.md` 添加 AsyncValueBuilder 使用示例
- [x] 添加参数说明表格

## 验收标准

1. Release 模式不显示技术错误信息
2. 所有数据加载页面有 loading/error/empty 处理
3. 所有错误页面有重试机制
4. IM 模块所有状态文本支持国际化
5. 无重复的 `_extractErrorMessage` 实现

## 已完成的工作

| 日期 | 任务 | 说明 |
|------|------|------|
| 2024-12-24 | `AppErrorWidget` 改造 | 重命名、支持 l10n |
| 2024-12-24 | `agreement_page.dart` | 使用统一组件 |
| 2024-12-24 | 分析报告 | 完成页面状态处理分析 |
| 2024-12-24 | `error_utils.dart` | 创建错误处理工具，Release 模式隐藏技术细节 |
| 2024-12-24 | `conversation_list_states.dart` | 国际化 + ErrorUtils 集成 |
| 2024-12-24 | `app_localizations.dart` | 添加 IM 会话列表状态文本 (zh/en) |
| 2024-12-24 | 页面改造 (7个文件) | 移除重复 `_extractErrorMessage`，使用 ErrorUtils |
| 2024-12-24 | 下拉刷新优化 (6个文件) | 刷新失败时保留旧数据 + Toast 提示 |
| 2024-12-24 | `im_connection_banner.dart` | 添加 `_buildSyncProgressBanner()` 正常模式同步进度展示 |
| 2024-12-24 | `conversation_list_page.dart` | 改用 Banner 展示同步状态（事件驱动场景） |
| 2024-12-24 | `im_connection_banner.dart` | 添加 `_buildUserFriendlyConnectionBanner()` 微信风格连接异常横幅 |
| 2024-12-24 | `LOADING_STATE_GUIDE.md` | 更新文档，添加事件驱动同步和连接异常横幅模式 |
| 2024-12-26 | `contact_list_page.dart` | 使用 ErrorUtils + 添加重试按钮 |
| 2024-12-26 | `media_list_page.dart` | 使用 ErrorUtils + 添加重试按钮 |
| 2024-12-26 | `async_value_builder.dart` | 创建通用 AsyncValue 构建器 + Sliver 版本 |
| 2024-12-26 | `LOADING_STATE_GUIDE.md` | 添加 AsyncValueBuilder 使用文档 |
| 2024-12-26 | 8 个页面迁移 | 使用 AsyncValueBuilder 替换 .when() 模式 |
| 2024-12-26 | `AppErrorWidget` | Debug 模式显示可折叠原始错误详情区域 |

## 下拉刷新最佳实践

基于业内标准实现的刷新行为：

| 场景 | 处理方式 |
|------|----------|
| 首次加载失败 | 全屏 Error State + 重试按钮 |
| 下拉刷新失败 + 有旧数据 | 保留旧数据 + Toast 提示 |
| 下拉刷新失败 + 无旧数据 | Error State |
| Loading（首次） | 居中小转轮 |
| Loading（刷新） | RefreshIndicator 自带动画 |
| **事件驱动同步** | Banner 显示 "正在同步消息..." |

实现文件：
- `home_provider.dart` - `refresh()` 方法返回错误信息
- `homework_list_page.dart` - `refresh()` 方法
- `conversation_list_page.dart` - 同步状态由 `ImConnectionBanner` 展示
- `im_connection_banner.dart` - `_buildSyncProgressBanner()` 正常模式同步提示
- `group_members_page.dart` - 刷新失败时 Toast
- `group_detail_page.dart` - 刷新失败时 Toast
