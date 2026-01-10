/// 基础设施层
///
/// 包含底层基础设施：
/// - database/: 数据库 + DAOs
/// - xmpp/: XMPP 连接层
/// - storage/: 缓存 + 持久化队列
/// - media/: 媒体处理
/// - upload/: 文件上传
library;

// Database
export 'database/app_database.dart';

// XMPP Connection
export 'xmpp/xmpp_connection.dart';
export 'xmpp/xmpp_stream_bridge.dart';
export 'xmpp/xmpp_heartbeat_manager.dart';
export 'xmpp/xmpp_reconnect_manager.dart';
export 'xmpp/connection_guardian.dart';

// Storage
export 'storage/presence_cache.dart';
export 'storage/persistence_queue.dart';

// Media
export 'media/media.dart';

// Upload
export 'upload/media_upload_queue.dart';
export 'upload/media_uploader.dart';
