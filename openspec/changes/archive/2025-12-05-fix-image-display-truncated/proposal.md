# Debug: Image Display Truncated After Refresh

## Summary

发送图片后初始显示正常，但过一会刷新后图片只显示头部（顶部一部分），没有完整显示。

## Bug Description

### 复现步骤
1. 发送一张图片
2. 图片初始显示正常（完整）
3. 等待一段时间或刷新页面
4. 图片只显示顶部一部分，被截断

### 期望行为
- 图片始终完整显示

### 实际行为
- 刷新后图片只显示头部

## Possible Causes

### 1. 图片尺寸信息丢失
- 乐观上传时使用本地计算的尺寸
- 服务器返回后可能没有正确保存/恢复尺寸信息
- 导致容器高度计算错误

### 2. 缓存问题
- 初次显示用本地文件
- 刷新后用网络 URL + 缓存
- 缓存的图片元数据不完整

### 3. ImageMessage 高度约束
- `maxHeight` 约束可能在刷新后应用不一致
- AspectRatio 计算可能出错

### 4. flutter_chat_ui 渲染问题
- 图片 builder 在不同状态下行为不一致

## Investigation Plan

- [ ] 检查 `ImageMessage` 的 width/height 字段存储
- [ ] 对比初次显示 vs 刷新后的 ImageMessage 数据
- [ ] 检查图片消息的 metadata 是否正确持久化
- [ ] 查看 `ImageMessageWidget` 的尺寸计算逻辑
- [ ] 日志：打印刷新前后的图片尺寸信息

## Related Files

- `presentation/widgets/business/image_message_widget.dart`
- `data/database/daos/messages_dao.dart`
- `domain/entities/im_message.dart` (mediaInfo)
- 乐观上传相关代码
