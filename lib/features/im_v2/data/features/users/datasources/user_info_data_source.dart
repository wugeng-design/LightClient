import '../../conversations/datasources/data_source_mode.dart';
import 'user_info_dto.dart';

/// 用户信息数据源抽象接口
///
/// 提供统一的用户信息获取接口，支持三种数据源模式：
/// - xmpp: 仅使用 VCards 表
/// - hybridClassId: ApiUsers 优先，VCards 兜底
/// - apiIncremental: 仅使用 ApiUsers 表
///
/// 使用场景：
/// - 会话列表中显示用户名称和头像
/// - 消息发送者信息显示
/// - 用户详情页面
///
/// 使用方式：
/// ```dart
/// final dataSource = ref.watch(userInfoDataSourceProvider);
/// final userInfo = await dataSource.getUserInfo(bareJid);
/// ```
abstract class UserInfoDataSource {
  /// 数据源模式
  DataSourceMode get mode;

  // ===========================================================================
  // 单条查询
  // ===========================================================================

  /// 获取单个用户信息
  ///
  /// [bareJid] 用户的 XMPP bareJid
  ///
  /// 返回用户信息，未找到时返回 null
  Future<UserInfoDto?> getUserInfo(String bareJid);

  /// 监听单个用户信息变化
  ///
  /// [bareJid] 用户的 XMPP bareJid
  ///
  /// 返回用户信息流，未找到时发出 null
  Stream<UserInfoDto?> watchUserInfo(String bareJid);

  // ===========================================================================
  // 批量查询
  // ===========================================================================

  /// 批量获取用户信息
  ///
  /// [bareJids] 用户的 XMPP bareJid 列表
  ///
  /// 返回 `Map<bareJid, UserInfoDto>`，未找到的不包含在结果中
  Future<Map<String, UserInfoDto>> getUserInfoBatch(List<String> bareJids);

  // ===========================================================================
  // 数据更新
  // ===========================================================================

  /// 保存用户信息到本地
  ///
  /// [userInfo] 要保存的用户信息
  ///
  /// 不同数据源模式会保存到不同的表：
  /// - xmpp: VCards 表
  /// - hybridClassId/apiIncremental: ApiUsers 表
  Future<void> saveUserInfo(UserInfoDto userInfo);

  /// 批量保存用户信息
  ///
  /// [users] 要保存的用户信息列表
  Future<void> saveUserInfoBatch(List<UserInfoDto> users);

  // ===========================================================================
  // 生命周期
  // ===========================================================================

  /// 释放资源
  void dispose();
}
