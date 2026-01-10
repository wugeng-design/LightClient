import '../../conversations/datasources/data_source_mode.dart';
import 'group_info_dto.dart';

/// 群信息数据源抽象接口
///
/// 提供统一的群信息获取接口，支持三种数据源模式：
/// - xmpp: 仅使用 Groups 表
/// - hybridClassId: ApiGroups 优先，Groups 兜底
/// - apiIncremental: 仅使用 ApiGroups 表
///
/// 使用场景：
/// - 会话列表中显示群名称和头像
/// - 群详情页面
/// - 群成员管理
///
/// 使用方式：
/// ```dart
/// final dataSource = ref.watch(groupInfoDataSourceProvider);
/// final groupInfo = await dataSource.getGroupInfo(roomBareJid);
/// ```
abstract class GroupInfoDataSource {
  /// 数据源模式
  DataSourceMode get mode;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  /// 获取单个群信息
  ///
  /// [roomBareJid] 群的 XMPP bareJid
  ///
  /// 返回群信息，未找到时返回 null
  Future<GroupInfoDto?> getGroupInfo(String roomBareJid);

  /// 监听单个群信息变化
  ///
  /// [roomBareJid] 群的 XMPP bareJid
  ///
  /// 返回群信息流，未找到时发出 null
  Stream<GroupInfoDto?> watchGroupInfo(String roomBareJid);

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  /// 批量获取群信息
  ///
  /// [roomBareJids] 群的 XMPP bareJid 列表
  ///
  /// 返回 `Map<roomBareJid, GroupInfoDto>`，未找到的不包含在结果中
  Future<Map<String, GroupInfoDto>> getGroupInfoBatch(List<String> roomBareJids);

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  /// 保存群信息到本地
  ///
  /// [groupInfo] 要保存的群信息
  ///
  /// 不同数据源模式会保存到不同的表：
  /// - xmpp: Groups 表
  /// - hybridClassId/apiIncremental: ApiGroups 表
  Future<void> saveGroupInfo(GroupInfoDto groupInfo);

  /// 批量保存群信息
  ///
  /// [groups] 要保存的群信息列表
  Future<void> saveGroupInfoBatch(List<GroupInfoDto> groups);

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  /// 释放资源
  void dispose();
}
