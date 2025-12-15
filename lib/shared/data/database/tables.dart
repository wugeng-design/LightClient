/// Shared数据库表定义
///
/// 业务数据按 UID 聚合，供 IM 和业务模块共用。
/// 主要存储用户信息、班级成员关系等跨模块共享数据。

import 'package:drift/drift.dart';

/// UserProfiles表 - 用户信息缓存
///
/// 统一存储所有用户的基础信息，作为 IM 和业务模块的 Profile 数据源。
/// 数据来源：
/// - /api/v1/contacts (通讯录)
/// - /api/v1/users/me (当前用户)
/// - /api/v1/classes/{classId}/members (班级成员)
@TableIndex(name: 'idx_user_profiles_updated', columns: {#updatedAt})
class UserProfiles extends Table {
  /// 用户ID（业务系统主键）
  IntColumn get id => integer()();

  /// 昵称
  TextColumn get name => text()();

  /// 头像URL
  TextColumn get avatar => text().nullable()();

  /// 性别：0=未知, 1=男, 2=女
  IntColumn get gender => integer().nullable()();

  /// 默认角色（JSON数组）如 ["student"], ["teacher", "admin"]
  TextColumn get roles => text().withDefault(const Constant('[]'))();

  /// 邮箱（可能为空，仅部分接口返回）
  TextColumn get email => text().nullable()();

  /// 最后更新时间（用于判断缓存是否过期）
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  /// HTTP ETag（用于条件请求）
  TextColumn get etag => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// ClassMemberships表 - 班级成员关系
///
/// 记录用户在特定班级中的角色（可能与默认角色不同）。
/// 例如：张三在 A 班是普通学生，在 B 班是班长。
/// 数据来源：/api/v1/classes/{classId}/members
@TableIndex(name: 'idx_class_memberships_class', columns: {#classId})
@TableIndex(name: 'idx_class_memberships_updated', columns: {#updatedAt})
class ClassMemberships extends Table {
  /// 用户ID
  IntColumn get userId => integer()();

  /// 班级ID
  IntColumn get classId => integer()();

  /// 班级内角色（JSON数组）如 ["student", "class_monitor"]
  TextColumn get classRoles => text().withDefault(const Constant('[]'))();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {userId, classId};
}

/// Classes表 - 班级信息缓存
///
/// 缓存班级基本信息，避免频繁请求。
/// 数据来源：/api/v1/classes
@TableIndex(name: 'idx_classes_status', columns: {#status})
@DataClassName('ClassInfo')
class Classes extends Table {
  /// 班级ID
  IntColumn get id => integer()();

  /// 班级名称
  TextColumn get name => text()();

  /// 状态：0=未开始, 1=进行中, 2=已结束
  IntColumn get status => integer().withDefault(const Constant(0))();

  /// 开始时间戳（秒）
  IntColumn get startTime => integer().nullable()();

  /// 结束时间戳（秒）
  IntColumn get endTime => integer().nullable()();

  /// 最后更新时间
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}
