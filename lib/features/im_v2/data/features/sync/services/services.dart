/// 数据同步服务模块
///
/// 从 DataSyncCoordinator 拆分出的单职责服务
///
/// 设计原则：
/// - 单一职责：每个服务只负责一种同步任务
/// - 可取消：支持通过 CancellationToken 中断
/// - 可组合：DataSyncCoordinator 作为 Orchestrator 协调各服务
library;

// 基础接口
export 'sync_service.dart';

// 同步服务
export 'roster_sync_service.dart';
export 'bookmarks_sync_service.dart';
export 'muc_join_service.dart';
export 'mam_fetch_service.dart';
export '../class/class_member_sync_service.dart';
export 'failed_message_retry_service.dart';
export 'user_info_sync_service.dart';
