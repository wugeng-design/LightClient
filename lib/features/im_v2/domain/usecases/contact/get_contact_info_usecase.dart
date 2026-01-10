import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/api_users_dao.dart';
import '../../entities/contact_info.dart';

/// 获取联系人信息 UseCase
///
/// 职责:
/// 1. JID → UID 映射
/// 2. 调用 Shared 的 UserRepository 获取用户数据
/// 3. User → ContactInfo 转换
///
/// v18 重构:
/// - 使用 ApiUsersDao 查询业务用户数据
/// - ApiUsers 包含：bareJid, uid, name, avatar, role, gender
class GetContactInfoUseCase {
  GetContactInfoUseCase({
    required String xmppDomain,
    ApiUsersDao? apiUsersDao, // v18: 业务用户数据
  })  : _xmppDomain = xmppDomain,
        _apiUsersDao = apiUsersDao;

  final String _xmppDomain;
  final ApiUsersDao? _apiUsersDao; // v18: 业务用户数据

  /// 批量获取联系人信息
  ///
  /// v18 重构:
  /// 1. 从 ApiUsers 查询业务用户数据
  /// 2. 缓存命中直接返回，缓存未命中返回空（由调用方触发 API 获取）
  ///
  /// [jids] XMPP JID 列表
  /// 返回 JID → ContactInfo 映射
  Future<Map<String, ContactInfo>> call(List<String> jids) async {
    if (jids.isEmpty) return {};

    // 规范化 JID
    final normalizedJids = jids.map((jid) => JidHelper.normalizeBareJid(jid)).toList();

    // 从 ApiUsers 查询业务用户数据
    final result = <String, ContactInfo>{};

    if (_apiUsersDao != null) {
      final cachedUsers = await _apiUsersDao.getByJids(normalizedJids);

      for (final jid in normalizedJids) {
        final apiUser = cachedUsers[jid];
        if (apiUser != null) {
          // 缓存命中，直接返回
          result[jid] = ContactInfo(
            uid: apiUser.uid ?? 0,
            userBareJid: jid,
            nickname: apiUser.name ?? '',
            avatar: apiUser.avatar,
            gender: Gender.fromString(apiUser.gender),
            email: null,
            role: UserRole.fromString(apiUser.role ?? 'student'),
          );
        }
        // 缓存未命中的 JID 不添加到结果中，由调用方触发 API 获取
      }
    }

    return result;
  }

  /// 获取单个联系人信息
  ///
  /// v18 重构:
  /// 1. 从 ApiUsers 查询业务用户数据
  /// 2. 如果缓存命中，直接返回
  /// 3. 如果缓存未命中，返回 null（由调用方触发 API 获取）
  Future<ContactInfo?> getByJid(String userBareJid) async {
    // v18: 从 ApiUsers 查询
    if (_apiUsersDao != null) {
      final normalizedJid = JidHelper.normalizeBareJid(userBareJid);
      final apiUser = await _apiUsersDao.getByBareJid(normalizedJid);

      if (apiUser != null) {
        // 缓存命中，直接返回
        return ContactInfo(
          uid: apiUser.uid ?? 0,
          userBareJid: normalizedJid,
          nickname: apiUser.name ?? '',
          avatar: apiUser.avatar,
          gender: Gender.fromString(apiUser.gender),
          email: null,
          role: UserRole.fromString(apiUser.role ?? 'student'),
        );
      }
    }

    // 缓存未命中，返回 null
    return null;
  }

  /// 获取单个联系人信息（通过 UID）
  ///
  /// v2.7.1: 保留此方法用于向后兼容，但建议使用 getByJid()
  Future<ContactInfo?> getByUid(int uid) async {
    // 从 uid 构建 JID，然后调用 getByJid
    final jid = JidHelper.buildFullJid(jidLocalpart: uid.toString(), jidDomain: _xmppDomain);
    return getByJid(jid);
  }
}
