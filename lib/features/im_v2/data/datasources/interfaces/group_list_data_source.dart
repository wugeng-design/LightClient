/// 群列表数据源接口
///
/// 定义从业务 API 获取群列表的契约
///
/// 架构位置：
/// ```
/// UI Layer
///    ↓
/// Repository (选择数据源)
///    ↓
/// ┌─────────────────────────────────────┐
/// │ GroupListDataSource (本接口)         │
/// ├─────────────────────────────────────┤
/// │ - ApiGroupListDataSource (业务 API) │
/// │ - MockGroupListDataSource (测试)    │
/// └─────────────────────────────────────┘
/// ```
library;

import '../models/api_group_info.dart';
import '../models/member_sync_result.dart';

/// 群列表数据源接口
///
/// 职责：
/// - 从业务 API 获取群列表
/// - 返回需要同步成员的群（版本变化的）
abstract class GroupListDataSource {
  /// 获取群组列表
  ///
  /// 从业务 API 拉取当前用户的所有群组
  ///
  /// 抛出异常：
  /// - [NetworkException] 网络错误
  /// - [AuthException] 认证失败
  Future<List<ApiGroupInfo>> fetchGroups();

  /// 获取单个群组信息
  ///
  /// [bareJid] 群组 JID
  ///
  /// 返回 null 表示群组不存在或无权访问
  Future<ApiGroupInfo?> fetchGroup(String bareJid);

  /// 同步群列表到本地
  ///
  /// 策略：
  /// 1. 更新已存在的群
  /// 2. 添加新群
  /// 3. 标记不在列表中的群为 frozen
  /// 4. 返回需要同步成员的群（版本变化的）
  ///
  /// [groups] API 返回的群列表
  /// 返回同步结果，包含需要更新成员的群 JID 列表
  Future<GroupListSyncResult> syncToLocal(List<ApiGroupInfo> groups);

  /// 刷新并同步
  ///
  /// 组合 fetchGroups + syncToLocal 的便捷方法
  Future<GroupListSyncResult> refreshAndSync();
}

/// 群列表数据源 - 本地缓存接口
///
/// 用于查询本地缓存的群列表数据
abstract class GroupListLocalDataSource {
  /// 获取所有可见群组（active + frozen）
  Future<List<ApiGroupInfo>> getVisibleGroups();

  /// 按社群分组获取群组
  Future<Map<String?, List<ApiGroupInfo>>> getGroupsByCommunity();

  /// 获取单个群组
  Future<ApiGroupInfo?> getGroup(String bareJid);

  /// 监听可见群组变化
  Stream<List<ApiGroupInfo>> watchVisibleGroups();

  /// 监听指定社群的群组
  Stream<List<ApiGroupInfo>> watchGroupsByCommunity(String communityId);
}
