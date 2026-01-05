/// 群成员数据源接口
///
/// 定义从业务 API 获取群成员的契约
///
/// 支持两种获取方式：
/// - 按 JID：适用于所有群
/// - 按 classId：适用于班级群（现有接口）
library;

import '../models/api_group_info.dart';
import '../models/member_sync_result.dart';

/// 群成员数据源接口
///
/// 职责：
/// - 从业务 API 获取群成员
/// - 同步成员到本地（软删除策略）
/// - 版本检查（跳过无变化的群）
abstract class GroupMemberDataSource {
  /// 获取群成员（按 JID）
  ///
  /// [roomBareJid] 群组 JID
  ///
  /// 抛出异常：
  /// - [NetworkException] 网络错误
  /// - [NotFoundException] 群组不存在
  Future<List<ApiGroupMemberInfo>> fetchMembersByJid(String roomBareJid);

  /// 获取班级群成员（按 classId）
  ///
  /// [classId] 业务班级 ID
  ///
  /// 这是现有接口的封装，用于班级群场景
  Future<List<ApiGroupMemberInfo>> fetchMembersByClassId(int classId);

  /// 同步成员到本地
  ///
  /// 策略：
  /// - 新成员：添加到列表 + 缓存用户信息
  /// - 已有成员：更新信息
  /// - 被移除成员：从列表标记为非活跃（isActive=false），ImUserCache 保留
  ///
  /// [roomBareJid] 群组 JID
  /// [members] API 返回的成员列表
  /// [newVersion] 新的成员版本号
  Future<MemberSyncResult> syncMembers(
    String roomBareJid,
    List<ApiGroupMemberInfo> members,
    int newVersion,
  );

  /// 检查是否需要同步
  ///
  /// 对比本地版本与服务器版本
  ///
  /// [roomBareJid] 群组 JID
  /// [serverVersion] 服务器返回的成员版本号
  /// 返回 true 表示需要同步
  Future<bool> needsSync(String roomBareJid, int serverVersion);

  /// 刷新并同步群成员
  ///
  /// 组合 fetchMembers + syncMembers 的便捷方法
  ///
  /// [roomBareJid] 群组 JID
  /// [newVersion] 新的成员版本号（同步后更新）
  Future<MemberSyncResult> refreshAndSync(String roomBareJid, int newVersion);

  /// 刷新班级群成员
  ///
  /// [roomBareJid] 群组 JID
  /// [classId] 业务班级 ID
  /// [newVersion] 新的成员版本号
  Future<MemberSyncResult> refreshClassMembers(
    String roomBareJid,
    int classId,
    int newVersion,
  );
}

/// 群成员数据源 - 本地缓存接口
///
/// 用于查询本地缓存的群成员数据
abstract class GroupMemberLocalDataSource {
  /// 获取活跃成员列表
  ///
  /// 只返回 isActive = true 的成员
  Future<List<ApiGroupMemberInfo>> getActiveMembers(String roomBareJid);

  /// 获取所有成员（含历史）
  ///
  /// 包含已标记为非活跃的成员，用于历史消息显示
  Future<List<ApiGroupMemberInfo>> getAllMembers(String roomBareJid);

  /// 获取成员数量
  Future<int> getMemberCount(String roomBareJid);

  /// 获取指定成员信息
  Future<ApiGroupMemberInfo?> getMember(String roomBareJid, String memberJid);

  /// 根据 uid 查找成员
  Future<ApiGroupMemberInfo?> getMemberByUid(String roomBareJid, int uid);

  /// 监听活跃成员列表
  Stream<List<ApiGroupMemberInfo>> watchActiveMembers(String roomBareJid);
}
