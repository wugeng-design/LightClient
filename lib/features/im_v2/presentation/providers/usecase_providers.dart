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
/// - presence_providers.dart - 在线状态订阅

// Repository 层
export 'repository_providers.dart';

// Message UseCases
export 'message_usecase_providers.dart';

// Group UseCases
export 'group_usecase_providers.dart';

// Presence 订阅
export 'presence_providers.dart';
