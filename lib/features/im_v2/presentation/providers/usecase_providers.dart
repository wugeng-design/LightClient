/// UseCase Providers - 统一导出文件
///
/// 架构位置（Phase R7）：
/// ```
/// UI → ref.read(usecaseProvider) → UseCase → Repository → DataSource
/// ```
///
/// 拆分结构：
/// - repository_providers.dart - DataSource 和 Repository
/// - message_usecase_providers.dart - 消息相关 UseCase
/// - group_usecase_providers.dart - 群组相关 UseCase
/// - media_usecase_providers.dart - 媒体相关 UseCase (Phase 4)
/// - conversation_usecase_providers.dart - 会话相关 UseCase (Phase 4.4)
/// - connection_usecase_providers.dart - 连接管理 UseCase (Phase 5)
/// - notification_usecase_providers.dart - 通知管理 UseCase (Phase 5)
/// - sync_usecase_providers.dart - 同步管理 UseCase (Phase 6)
/// - user_info_usecase_providers.dart - 用户信息 UseCase (Phase 6)
/// - presence_providers.dart - 在线状态订阅

// Repository 层
export 'infrastructure/repository_providers.dart';

// Message UseCases
export 'message/message_usecase_providers.dart';

// Group UseCases
export 'group/group_usecase_providers.dart';

// Media UseCases (Phase 4: 适配器和 UseCase 集成)
export 'media/media_usecase_providers.dart';

// Conversation UseCases (Phase 4.4: Provider 瘦身)
export 'conversation/conversation_usecase_providers.dart';

// Connection UseCases (Phase 5: 连接管理)
export 'connection/connection_usecase_providers.dart';

// Notification UseCases (Phase 5: 通知管理)
export 'sync/notification_usecase_providers.dart';

// Sync UseCases (Phase 6: 同步管理)
export 'sync/sync_usecase_providers.dart';

// User Info UseCases (Phase 6: 用户信息)
export 'user/user_info_usecase_providers.dart';

// Presence 订阅
export 'contact/presence_providers.dart';
