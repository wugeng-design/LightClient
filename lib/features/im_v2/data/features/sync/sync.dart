/// 同步功能模块
///
/// 包含所有数据同步相关功能：
/// - mam/: MAM 历史消息同步
/// - class/: 班级成员同步
/// - retry/: 消息重试
/// - services/: 同步服务基类
library;

// 编排器
export 'data_sync_orchestrator.dart';

// MAM 同步
export 'mam/mam_manager.dart';
export 'mam/mam_gap_detector.dart';
export 'mam/mam_task_executor.dart';

// 班级同步
export 'class/class_sync_manager.dart';
export 'class/class_member_sync_service.dart';

// 重试
export 'retry/retry_manager.dart';
export 'retry/retry_uploader.dart';

// 同步服务
export 'services/services.dart';
