import '../../core/jid_helper.dart';
import '../../data/database/daos/im_user_cache_dao.dart';
import '../entities/contact_info.dart';

/// 获取联系人信息 UseCase
///
/// 职责:
/// 1. JID → UID 映射
/// 2. 调用 Shared 的 UserRepository 获取用户数据
/// 3. User → ContactInfo 转换
///
/// v2.7.1 增强:
/// - 优先查询 ImUserCache（业务 API 缓存）
/// - Fallback 到 JID → uid → UserRepository
/// - 支持非纯数字 JID（通过缓存）
class GetContactInfoUseCase {
  GetContactInfoUseCase({
    required String xmppDomain,
    ImUserCacheDao? imUserCacheDao, // v2.7.1: 可选依赖，优先查询缓存
  })  : _xmppDomain = xmppDomain,
        _imUserCacheDao = imUserCacheDao;

  final String _xmppDomain;
  final ImUserCacheDao? _imUserCacheDao; // v2.7.1: 缓存优先查询

  /// 批量获取联系人信息
  ///
  /// v2.7.1 增强:
  /// 1. 优先从 ImUserCache 查询（通过 bareJid）
  /// 2. 缓存命中直接返回，缓存未命中才调用 UserRepository
  /// 3. 对于非数字 JID，如果缓存未命中，跳过（需通过 ImUserInfoService 获取）
  ///
  /// [jids] XMPP JID 列表
  /// 返回 JID → ContactInfo 映射
  Future<Map<String, ContactInfo>> call(List<String> jids) async {
    if (jids.isEmpty) return {};

    // 规范化 JID
    final normalizedJids = jids.map((jid) => JidHelper.normalizeBareJid(jid)).toList();

    // 1. 优先从 ImUserCache 查询（通过 bareJid）
    final result = <String, ContactInfo>{};
    final jidsNeedFetch = <String>[];

    if (_imUserCacheDao != null) {
      final cachedUsers = await _imUserCacheDao.getByJids(normalizedJids);

      for (final jid in normalizedJids) {
        final userCache = cachedUsers[jid];
        if (userCache != null) {
          // 缓存命中，直接返回
          result[jid] = ContactInfo(
            uid: userCache.uid ?? 0,
            userBareJid: jid,
            nickname: userCache.nickname ?? '',
            avatar: userCache.avatar,
            gender: Gender.fromInt(userCache.gender),
            email: null,
            role: UserRole.student,
          );
        } else {
          // 缓存未命中，需要获取
          jidsNeedFetch.add(jid);
        }
      }
    } else {
      // 没有 ImUserCacheDao，全部需要获取
      jidsNeedFetch.addAll(normalizedJids);
    }

    // 2. 对于缓存未命中的 JID，不再尝试推断 UID
    // v2.7.1: 缓存未命中的 JID 返回空，由调用方触发 ImUserInfoService.queueUserInfoFetchByJid 请求
    // 这样可以避免 bareJid → uid 推断，统一使用 batch-jid API 获取

    return result;
  }

  /// 获取单个联系人信息
  ///
  /// v2.7.1 增强:
  /// 1. 优先查询 ImUserCache（业务 API 缓存）
  /// 2. 如果缓存命中，直接返回（支持非数字 JID）
  /// 3. 如果缓存未命中，Fallback 到 JID → uid → UserRepository
  Future<ContactInfo?> getByJid(String userBareJid) async {
    // v2.7.1: 优先查询 ImUserCache
    if (_imUserCacheDao != null) {
      final normalizedJid = JidHelper.normalizeBareJid(userBareJid);
      final userCache = await _imUserCacheDao.getByBareJid(normalizedJid);

      if (userCache != null) {
        // 缓存命中，直接返回（无需 JID → uid 推断）
        return ContactInfo(
          uid: userCache.uid ?? 0, // 处理可空
          userBareJid: normalizedJid,
          nickname: userCache.nickname ?? '', // 处理可空
          avatar: userCache.avatar,
          gender: Gender.fromInt(userCache.gender), // int? → Gender
          email: null, // ImUserCache 不存储 email
          role: UserRole.student, // 默认值，详情页会从 UserProfile 更新
        );
      }
    }

    // Fallback: 原流程（JID → uid → UserRepository）
    final result = await call([userBareJid]);
    return result[userBareJid];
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
