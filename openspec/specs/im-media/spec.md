# im-media 规格

> 版本: 1.0
> 更新: 2025-12-23
> 状态: Baseline

媒体消息（图片、视频、文件）的上传和展示功能。

---

## 1. 媒体类型

### Requirement: 支持的媒体类型

系统 SHALL 支持以下媒体类型：

#### Scenario: 图片消息
- 支持格式：JPEG, PNG, GIF, WebP
- 最大尺寸：10MB（上传前压缩）
- 自动生成缩略图

#### Scenario: 视频消息
- 支持格式：MP4, MOV
- 最大尺寸：50MB
- 自动生成首帧缩略图
- 支持视频压缩

#### Scenario: 文件消息
- 支持任意文件类型
- 最大尺寸：100MB
- 显示文件名、大小、类型图标

---

## 2. 乐观更新

### Requirement: 发送时立即显示

系统 SHALL 在发送媒体消息时立即显示预览。

#### Scenario: 图片乐观更新
- **GIVEN** 用户选择图片发送
- **WHEN** 点击发送
- **THEN** 立即在聊天界面显示本地图片
- **AND** 消息状态为 sending
- **AND** 后台开始压缩和上传

#### Scenario: 视频乐观更新
- **GIVEN** 用户选择视频发送
- **WHEN** 点击发送
- **THEN** 立即显示视频首帧缩略图
- **AND** 显示上传进度条
- **AND** 后台开始压缩和上传

---

## 3. 上传流程

### Requirement: 上传任务管理

系统 SHALL 使用 UploadTasks 表管理上传任务。

#### Scenario: 任务状态流转
- `pending`: 等待处理
- `processing`: 压缩/处理中
- `uploading`: 上传中
- `completed`: 上传成功
- `failed`: 上传失败

#### Scenario: 创建上传任务
- **GIVEN** 用户发送媒体消息
- **WHEN** 创建消息记录
- **THEN** 同时创建 UploadTask 记录
- **AND** 包含：messageId, localFilePath, contentType, totalBytes

---

### Requirement: 图片处理

系统 SHALL 在上传前处理图片。

#### Scenario: 图片压缩
- **GIVEN** 原图尺寸超过阈值
- **WHEN** 处理图片
- **THEN** 压缩至合理尺寸（最大 1920px）
- **AND** 保持合理画质（quality=85）

#### Scenario: 缩略图生成
- **GIVEN** 图片准备上传
- **WHEN** 处理完成
- **THEN** 生成缩略图（最大 200px）
- **AND** 用于消息列表预览

---

### Requirement: 视频处理

系统 SHALL 在上传前处理视频。

#### Scenario: 视频压缩
- **GIVEN** 视频文件准备上传
- **WHEN** 处理视频
- **THEN** 压缩至合理码率
- **AND** 保持合理画质

#### Scenario: 视频首帧
- **GIVEN** 视频准备上传
- **WHEN** 处理视频
- **THEN** 提取首帧作为缩略图
- **AND** 用于消息列表和播放前预览

---

### Requirement: HTTP 上传

系统 SHALL 将处理后的媒体上传到文件服务器。

#### Scenario: 上传成功
- **GIVEN** 媒体处理完成
- **WHEN** 执行 HTTP 上传
- **THEN** 上传到文件服务器
- **AND** 获取远程 URL
- **AND** 更新任务状态为 completed

#### Scenario: 上传失败
- **GIVEN** 上传过程中出错
- **WHEN** 检测到错误
- **THEN** 更新任务状态为 failed
- **AND** 记录错误信息
- **AND** 用户可以重试

---

### Requirement: XMPP 消息发送

系统 SHALL 在上传完成后发送 XMPP 消息。

#### Scenario: 发送媒体消息
- **GIVEN** 媒体上传成功
- **WHEN** 获得远程 URL
- **THEN** 构建包含 URL 的 XMPP 消息
- **AND** 发送到目标会话
- **AND** 更新消息状态为 sent

---

## 4. 重试机制

### Requirement: 失败重试

系统 SHALL 支持重试失败的媒体上传。

#### Scenario: 重试上传
- **GIVEN** 媒体消息状态为 failed
- **WHEN** 用户点击重试
- **THEN** 检查本地文件是否存在
- **AND** 重置上传任务状态
- **AND** 重新执行上传流程

#### Scenario: 本地文件丢失
- **GIVEN** 本地文件已删除
- **WHEN** 尝试重试
- **THEN** 提示用户文件不存在
- **AND** 无法重试

---

## 5. 进度展示

### Requirement: 上传进度

系统 SHALL 展示媒体上传进度。

#### Scenario: 进度更新
- **GIVEN** 媒体正在上传
- **WHEN** 上传进度变化
- **THEN** 更新 uploadedBytes 字段
- **AND** UI 实时显示进度百分比

#### Scenario: 进度指示器
- **GIVEN** 媒体消息显示中
- **WHEN** 状态为 uploading
- **THEN** 显示圆形进度条
- **AND** 显示已上传百分比

---

## 6. 媒体展示

### Requirement: 图片展示

系统 SHALL 正确展示接收的图片消息。

#### Scenario: 缩略图加载
- **GIVEN** 收到图片消息
- **WHEN** 显示在消息列表
- **THEN** 先显示缩略图或占位符
- **AND** 后台加载原图

#### Scenario: 图片查看器
- **GIVEN** 用户点击图片
- **WHEN** 打开查看器
- **THEN** 显示原图
- **AND** 支持缩放和滑动

---

### Requirement: 视频展示

系统 SHALL 正确展示接收的视频消息。

#### Scenario: 视频预览
- **GIVEN** 收到视频消息
- **WHEN** 显示在消息列表
- **THEN** 显示首帧缩略图
- **AND** 显示播放按钮
- **AND** 显示视频时长

#### Scenario: 视频播放
- **GIVEN** 用户点击视频
- **WHEN** 打开播放器
- **THEN** 播放视频
- **AND** 支持全屏播放

---

## 7. 缓存管理

### Requirement: 媒体缓存

系统 SHALL 缓存下载的媒体文件。

#### Scenario: 图片缓存
- **GIVEN** 图片已下载
- **WHEN** 再次查看
- **THEN** 从本地缓存加载
- **AND** 避免重复下载

#### Scenario: 缓存清理
- **GIVEN** 缓存占用空间过大
- **WHEN** 用户触发清理
- **THEN** 删除缓存的媒体文件
- **AND** 保留消息记录（URL 仍可重新下载）
