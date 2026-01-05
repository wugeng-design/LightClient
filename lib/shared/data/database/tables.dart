/// Shared数据库表定义
///
/// @deprecated v18: SharedDatabase 已废弃
///
/// 用户信息已迁移到 AppDatabase：
/// - ApiUsers: 业务 API 用户信息
/// - VCards: XMPP vCard 用户信息
///
/// 此文件保留用于向后兼容，将在后续版本中删除。

import 'package:drift/drift.dart';

// v18: UserProfiles 已废弃，数据迁移到 AppDatabase.ApiUsers
// 保留空文件，避免 shared_database.dart 编译错误
