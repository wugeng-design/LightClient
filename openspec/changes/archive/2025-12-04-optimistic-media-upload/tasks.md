# 媒体消息乐观更新 - 任务清单

> 预估总工时: 6-8 小时
> 完成: 2025-12-04

## Phase 1: 数据层

### 1.1 数据库变更

- [x] Messages 表字段重命名 stanzaId → messageId（客户端 UUID）
- [x] ImMessage 实体对应更新
- [x] MessageMapper 更新映射
- [x] 创建 UploadTasks 表定义
- [x] 重新生成 Drift 代码

### 1.2 DAO 层

- [x] 创建 UploadTasksDao
  - [x] insert() - 创建上传任务
  - [x] deleteByMessageId() - 删除上传任务
  - [x] getPendingTasks() - 查询待处理任务（启动恢复用）
  - [x] updateStatus() - 更新状态
  - [x] updateProgress() - 更新进度
  - [x] resetForRetry() - 重置任务用于重试

## Phase 2: Provider 层

### 2.1 上传任务 Provider

- [x] 创建 UploadTasksNotifier (StateNotifierProvider)
  - [x] 管理 Map<messageId, UploadTask>
  - [x] createTask() - 创建任务
  - [x] updateProgress() - 更新进度（内存）
  - [x] persistProgress() - 持久化进度（数据库）
  - [x] updateStatus() - 更新状态
  - [x] completeTask() - 完成并清理
  - [x] retryTask() - 重试任务
  - [x] _loadPendingTasks() - 启动时加载

## Phase 3: 并行上传队列

### 3.1 MediaUploadQueue

- [x] 创建 MediaUploadQueue 类
  - [x] maxConcurrent = 9 (最大并发数)
  - [x] enqueueImage() - 图片压缩 + 上传
  - [x] enqueueVideo() - 视频缩略图 + 上传
  - [x] enqueueFile() - 文件上传
  - [x] 进度回调支持

### 3.2 重构现有 Sender

- [x] ImageMessageSender 改用队列
  - [x] sendImageOptimistic() 立即创建占位消息（<500ms）
  - [x] 保存到数据库触发 UI 更新
  - [x] 加入并行队列后台处理
- [x] VideoMessageSender 改用队列
  - [x] sendVideoOptimistic() 方法
  - [x] _processVideoInBackground() 后台处理
  - [x] 修复时长单位问题（毫秒不再乘 1000）
- [x] FileMessageSender 改用队列
  - [x] sendFileOptimistic() 方法
  - [x] _processFileInBackground() 后台处理

## Phase 4: UI 层

### 4.1 消息气泡更新

- [x] 创建 MediaUploadOverlay 组件
  - [x] processing 状态显示
  - [x] uploading 状态显示（转圈 + 进度）
  - [x] failed 状态显示（重试按钮）
- [x] 修改 ImageMessageBubble
  - [x] 判断是否有 uploadTaskId
  - [x] 有 → 显示本地预览 + 遮罩
  - [x] 无 → 显示远程 URL
- [ ] 修改 VideoMessageBubble（待完善）
- [ ] 修改 FileMessageBubble（待完善）

### 4.2 重试功能

- [x] MediaUploadOverlay 添加重试按钮
- [x] 点击重试回调 onRetry

## Phase 5: 生命周期管理

### 5.1 应用启动

- [x] UploadTasksNotifier 初始化时自动加载未完成任务

### 5.2 清理机制

- [x] 上传成功后删除 UploadTask (completeTask)

## Phase 6: Bug 修复

- [x] 修复占位消息不显示问题（需保存到数据库）
- [x] 修复视频时长显示错误（MediaInfo.duration 是毫秒，不需要 *1000）

---

## 已完成的关键文件

- `data/database/tables.dart` - UploadTasks 表
- `data/database/daos/upload_tasks_dao.dart` - DAO
- `data/upload/media_upload_queue.dart` - 并行上传队列
- `data/coordinators/senders/image_message_sender.dart` - 图片乐观发送
- `data/coordinators/senders/video_message_sender.dart` - 视频乐观发送
- `data/coordinators/senders/file_message_sender.dart` - 文件乐观发送
- `presentation/providers/upload_providers.dart` - Provider 配置
- `presentation/widgets/media_upload_overlay.dart` - 上传遮罩组件
- `presentation/widgets/business/message_bubbles/image_message_bubble.dart` - 图片气泡

## 待后续优化

- [ ] VideoMessageBubble 上传进度显示
- [ ] FileMessageBubble 上传进度显示
- [ ] 应用重启后恢复上传任务
- [ ] 单元测试和集成测试
