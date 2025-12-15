import 'package:drift/drift.dart';
import '../../core/jid_helper.dart';
import '../../domain/entities/contact_info.dart';
import '../database/app_database.dart' as im_db;
import '../../../../shared/data/database/shared_database.dart' as shared_db;

/// 联系人数据映射器
///
/// v7 重构：使用 ImUserCache 替代 Contacts 表
/// v8 清理：移除旧的 Contact 相关方法
///
/// 数据源:
/// - im_db.ImUserCacheData: bareJid, uid, nickname, avatar, gender
/// - shared_db.UserProfile: id(uid), name, avatar, gender, roles, email（可选，用于获取 roles/email）
class ContactMapper {
  /// 从 JID 创建最小 ContactInfo（无 Profile 数据时的 fallback）
  /// TODO: 等业务通讯录 API 完成后，改为从 API 获取真实用户信息
  static ContactInfo fromJidOnly(String userBareJid, int uid) {
    // 兜底名称：使用 JID localpart（如 "test1@domain" → "test1"）
    final fallbackName = JidHelper.getJidLocalpart(userBareJid) ?? userBareJid;

    return ContactInfo(
      uid: uid,
      userBareJid: userBareJid,
      nickname: fallbackName,
      avatar: null,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student,
      className: null,
      updatedAt: null,
    );
  }

  /// 从 UserProfile 创建 ContactInfo（无 IM Contact 时）
  static ContactInfo fromProfileOnly(shared_db.UserProfile profile, String userBareJid) {
    return ContactInfo(
      uid: profile.id,
      userBareJid: userBareJid,
      nickname: profile.name,
      avatar: profile.avatar,
      gender: Gender.fromInt(profile.gender ?? 0),
      email: profile.email,
      role: _parseRole(profile.roles),
      className: null,
      updatedAt: profile.updatedAt,
    );
  }

  /// Domain → SharedDatabase UserProfile Companion
  static shared_db.UserProfilesCompanion toProfileCompanion(ContactInfo contactInfo) {
    return shared_db.UserProfilesCompanion(
      id: Value(contactInfo.uid),
      name: Value(contactInfo.nickname),
      avatar: Value(contactInfo.avatar),
      gender: Value(contactInfo.gender.value),
      email: Value(contactInfo.email),
      roles: Value(_roleToJson(contactInfo.role)),
      updatedAt: contactInfo.updatedAt != null
          ? Value(contactInfo.updatedAt!)
          : const Value.absent(),
    );
  }

  /// 解析 roles JSON 字符串为 UserRole
  static UserRole _parseRole(String rolesJson) {
    try {
      // roles 格式: '["student"]' 或 '["teacher", "admin"]'
      // 取第一个角色作为主角色
      final cleaned = rolesJson
          .replaceAll('[', '')
          .replaceAll(']', '')
          .replaceAll('"', '')
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      if (cleaned.isEmpty) return UserRole.student;

      // 按优先级返回最高角色
      for (final role in ['superAdmin', 'admin', 'seniorTeacher', 'teacher', 'classMonitor', 'student']) {
        if (cleaned.contains(role)) {
          return UserRole.fromString(role);
        }
      }
      return UserRole.student;
    } catch (_) {
      return UserRole.student;
    }
  }

  /// 将 UserRole 转为 JSON 字符串
  static String _roleToJson(UserRole role) {
    return '["${role.value}"]';
  }

  // ===========================================================================
  // ImUserCacheData 转换方法
  // ===========================================================================

  /// ImUserCacheData + UserProfile → ContactInfo
  ///
  /// [userCache] 用户缓存数据（bareJid, uid, nickname, avatar, gender）
  /// [profile] 用户 Profile 数据（可选，用于获取 roles, email）
  static ContactInfo fromUserCache(
    im_db.ImUserCacheData userCache, {
    shared_db.UserProfile? profile,
  }) {
    // 兜底名称：使用 JID localpart（如 "test1@domain" → "test1"）
    final fallbackName =
        JidHelper.getJidLocalpart(userCache.bareJid) ?? userCache.bareJid;

    return ContactInfo(
      uid: userCache.uid ?? 0,
      userBareJid: userCache.bareJid,
      nickname: userCache.nickname ?? profile?.name ?? fallbackName,
      avatar: userCache.avatar ?? profile?.avatar,
      gender: userCache.gender != null
          ? Gender.fromInt(userCache.gender!)
          : (profile != null ? Gender.fromInt(profile.gender ?? 0) : Gender.unknown),
      email: profile?.email,
      role: profile != null ? _parseRole(profile.roles) : UserRole.student,
      className: null,
      updatedAt: userCache.updatedAt,
    );
  }

  /// 批量转换 ImUserCacheData → ContactInfo
  ///
  /// [users] 用户缓存列表
  /// [profileMap] Profile Map (uid → UserProfile)，可选
  static List<ContactInfo> fromUserCacheList(
    List<im_db.ImUserCacheData> users, {
    Map<int, shared_db.UserProfile>? profileMap,
  }) {
    return users.map((user) {
      // 避免 null-aware indexing 语法（drift 代码生成器不支持）
      shared_db.UserProfile? profile;
      if (user.uid != null && profileMap != null) {
        profile = profileMap[user.uid!];
      }
      return fromUserCache(user, profile: profile);
    }).toList();
  }

  /// Domain → ImUserCacheCompanion
  static im_db.ImUserCacheCompanion toUserCacheCompanion(ContactInfo contactInfo) {
    return im_db.ImUserCacheCompanion(
      bareJid: Value(contactInfo.userBareJid),
      uid: Value(contactInfo.uid),
      nickname: Value(contactInfo.nickname),
      avatar: Value(contactInfo.avatar),
      gender: Value(contactInfo.gender.value),
      updatedAt: contactInfo.updatedAt != null
          ? Value(contactInfo.updatedAt!)
          : Value(DateTime.now()),
    );
  }
}
