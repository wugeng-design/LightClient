# Tasks

## Investigation

- [x] **复现 Bug**
  - 发送图片 → 等待 → 刷新 → 观察截断现象
  - 记录：哪些图片会出问题？所有还是特定尺寸？

- [x] **对比数据**
  - 打印初次显示时的 ImageMessage 数据
  - 打印刷新后的 ImageMessage 数据
  - 重点关注：width, height, uri, metadata

- [x] **检查持久化**
  - 确认 mediaInfo (width/height) 是否正确存入数据库
  - 查询数据库验证字段值

- [x] **检查渲染逻辑**
  - ImageMessageWidget 的尺寸约束
  - maxHeight 是否一致应用

## Root Cause Analysis

**问题定位**：

1. `sendImageOptimistic` 创建占位消息时**没有**包含 `mediaWidth` 和 `mediaHeight`
2. 占位消息保存到数据库后，`PersistenceQueue._saveMessage` 的幂等性检查会**跳过**后续的更新
3. 因此即使上传完成后有正确的尺寸信息，数据库中的消息仍然没有尺寸

**代码位置**：
- `image_message_sender.dart:321-338` - 占位消息缺少尺寸
- `persistence_queue.dart:435-439` - 幂等性检查跳过已存在消息

## Fix

- [x] 在 `ImageProcessor` 添加公开的 `getImageDimensions(File)` 方法
- [x] 在 `sendImageOptimistic` 创建占位消息前获取图片尺寸
- [x] 将尺寸信息添加到占位消息的 `MessageMediaInfo` 中
- [x] 验证编译通过

**修改文件**：
- `data/upload/image_processor.dart` - 添加 `getImageDimensions` 方法
- `data/coordinators/senders/image_message_sender.dart` - 使用尺寸信息

## Verification

> 已抽取到 `verify-image-display-fix`

---

## 归档信息

- **归档日期**: 2025-12-05
- **完成状态**: Bug 分析和代码修复完成
- **遗留任务**: 真机验证（已抽取到 `verify-image-display-fix`）

---

## 代码修改摘要

**已完成的修改**：
- `image_processor.dart:291-303` - 添加公开的 `getImageDimensions(File)` 方法
- `image_message_sender.dart:318-320` - 在创建占位消息前调用 `getImageDimensions` 获取尺寸
- `image_message_sender.dart:341-342` - 将尺寸添加到占位消息的 `MessageMediaInfo` 中
