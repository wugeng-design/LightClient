/// IM Data Layer
///
/// 采用混合分层架构：
/// ```
/// data/
/// ├── repositories/        [公开] Repository 实现
/// ├── adapters/            [公开] Domain 适配器
/// ├── module/              [公开] 模块管理入口
/// │
/// ├── protocol/            [内部] XMPP 协议处理
/// ├── features/            [内部] 业务功能
/// ├── infrastructure/      [内部] 基础设施
/// │
/// ├── mappers/             [内部] 数据映射
/// └── models/              [内部] 数据模型
/// ```
///
/// 外部代码只应导入公开层的内容。
library;

// =============================================================================
// 公开 API
// =============================================================================

/// Repository 实现（供 DI 绑定）
export 'repositories/message_repository_impl.dart';
export 'repositories/conversation_repository_impl.dart';
export 'repositories/contact_repository_impl.dart';
export 'repositories/group_repository_impl.dart';
export 'repositories/presence_repository_impl.dart';
export 'repositories/connection_repository_impl.dart';
export 'repositories/sync_repository_impl.dart';

/// 媒体模块（包含适配器）
export 'features/media/media.dart';

/// 模块管理
export 'module/module.dart';

// =============================================================================
// 内部实现（供模块内部使用）
// =============================================================================

/// 协议层 - XMPP 消息处理
export 'protocol/protocol.dart';

/// 业务层 - 领域功能
export 'features/features.dart';

/// 基础设施 - 数据库、连接、存储
export 'infrastructure/infrastructure.dart';

/// 数据模型
export 'models/sync_types.dart';
export 'models/class_dto.dart';
export 'models/contacts_api_model.dart';
export 'models/user_info_model.dart';

/// 映射器
export 'mappers/message_mapper.dart';
export 'mappers/conversation_mapper.dart';
export 'mappers/contact_mapper.dart';
export 'mappers/group_mapper.dart';
