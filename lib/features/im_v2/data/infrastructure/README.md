# Infrastructure Layer

基础设施层，提供底层技术能力。

## 目录结构

```
infrastructure/
├── database/        Drift 数据库 + DAOs
├── xmpp/            XMPP 连接管理
├── storage/         缓存 + 持久化队列
├── media/           媒体文件处理
└── upload/          文件上传服务
```

## 各模块职责

### database/
Drift 数据库：
- `app_database.dart` - 数据库定义
- `daos/` - 数据访问对象

### xmpp/
XMPP 连接层：
- `xmpp_connection.dart` - 连接封装
- `xmpp_stream_bridge.dart` - 流桥接
- `connection_guardian.dart` - 连接守护
- `xmpp_heartbeat_manager.dart` - 心跳管理
- `xmpp_reconnect_manager.dart` - 重连管理

### storage/
存储服务：
- `presence_cache.dart` - 在线状态缓存
- `persistence_queue.dart` - 持久化队列

### media/
媒体处理：
- `audio_processor.dart` - 音频处理
- `image_processor.dart` - 图片处理
- `video_processor.dart` - 视频处理
- `file_cache_service.dart` - 文件缓存

### upload/
上传服务：
- `media_upload_queue.dart` - 上传队列
- `media_uploader.dart` - 上传器
- `http_upload_service.dart` - HTTP 上传
