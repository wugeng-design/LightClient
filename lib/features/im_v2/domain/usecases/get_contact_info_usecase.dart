import '../../../../shared/domain/entities/user.dart';
import '../../../../shared/domain/repositories/user_repository.dart';
import '../../core/jid_helper.dart';
import '../entities/contact_info.dart';

/// 获取联系人信息 UseCase
///
/// 职责:
/// 1. JID → UID 映射
/// 2. 调用 Shared 的 UserRepository 获取用户数据
/// 3. User → ContactInfo 转换
class GetContactInfoUseCase {
  GetContactInfoUseCase({
    required UserRepository userRepository,
    required String xmppDomain,
  })  : _userRepository = userRepository,
        _xmppDomain = xmppDomain;

  final UserRepository _userRepository;
  final String _xmppDomain;

  /// 批量获取联系人信息
  ///
  /// [jids] XMPP JID 列表
  /// 返回 JID → ContactInfo 映射
  Future<Map<String, ContactInfo>> call(List<String> jids) async {
    if (jids.isEmpty) return {};

    // 1. JID → UID 映射
    final uidToJid = <int, String>{};
    for (final userBareJid in jids) {
      final uid = _extractUidFromJid(userBareJid);
      if (uid > 0) {
        uidToJid[uid] = userBareJid;
      }
    }

    if (uidToJid.isEmpty) return {};

    // 2. 调用 UserRepository 获取用户数据
    final users = await _userRepository.batchGetUsers(uidToJid.keys.toList());

    // 3. User → ContactInfo 转换
    final result = <String, ContactInfo>{};
    for (final user in users) {
      final jid = uidToJid[user.id];
      if (jid != null) {
        result[jid] = _userToContactInfo(user, jid);
      }
    }

    return result;
  }

  /// 获取单个联系人信息
  Future<ContactInfo?> getByJid(String userBareJid) async {
    final result = await call([userBareJid]);
    return result[userBareJid];
  }

  /// 获取单个联系人信息（通过 UID）
  Future<ContactInfo?> getByUid(int uid) async {
    final jid = _generateJid(uid);
    final result = await call([jid]);
    return result[jid];
  }

  /// 从 JID 提取 UID
  ///
  /// 使用 JidHelper 解析 JID
  /// 格式: {uid}@{domain} → uid
  int _extractUidFromJid(String userBareJid) {
    final localpart = JidHelper.getJidLocalpart(userBareJid);
    return int.tryParse(localpart ?? '') ?? 0;
  }

  /// 生成 JID
  ///
  /// 使用 JidHelper 构建 JID
  /// 格式: {uid}@{domain}
  String _generateJid(int uid) {
    return JidHelper.buildFullJid(jidLocalpart: uid.toString(), jidDomain: _xmppDomain);
  }

  /// User → ContactInfo 转换
  ///
  /// Phase 22: 直接使用 Shared 的枚举类型
  /// User.gender 和 User.roles 已经是 Shared 枚举
  ContactInfo _userToContactInfo(User user, String userBareJid) {
    return ContactInfo(
      uid: user.id,
      userBareJid: userBareJid,
      nickname: user.nickname,
      avatar: user.avatar.isEmpty ? null : user.avatar,
      gender: user.gender, // Shared.Gender 直接传递
      email: user.email,
      role: _getFirstRole(user.roles),
    );
  }

  /// 获取第一个角色
  ///
  /// User.roles 是 `List<UserRole>`，直接取第一个
  /// 默认返回 student（学员）
  UserRole _getFirstRole(List<UserRole> roles) {
    if (roles.isEmpty) return UserRole.student;
    return roles.first;
  }
}
