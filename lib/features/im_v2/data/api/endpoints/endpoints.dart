/// API 端点定义汇总
///
/// 每个端点内部处理自己的字段映射（实现细节，不对外暴露）
/// 直接返回 Domain Entity 或 DTO
///
/// 字段映射规则：
/// - v1 API (contacts): 使用 'id' 字段
/// - v2 API (members, conversations, groups): 使用 'userId' 字段
library;

export 'contacts_endpoints.dart';
export 'conversations_endpoints.dart';
export 'groups_endpoints.dart';
export 'members_endpoints.dart';
