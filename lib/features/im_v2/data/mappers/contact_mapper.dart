import 'package:drift/drift.dart';
import '../../domain/entities/contact_info.dart';
import '../infrastructure/database/app_database.dart' as im_db;

/// 联系人数据映射器
///
/// v18 重构：分离 XMPP 和业务数据
/// - ApiUser: 业务用户信息（uid, name, avatar, role, gender）
/// - VCard: XMPP vCard 数据（nickname, fullName, avatar）
///
/// 数据优先级：业务数据（ApiUser）> XMPP 数据（VCard）
class ContactMapper {
  /// 从 JID 创建最小 ContactInfo（无 Profile 数据时的 fallback）
  ///
  /// v13: 无业务数据时 nickname 留空，不使用 JID localpart
  /// 后续会通过 batch-jid API 补充真实数据
  static ContactInfo fromJidOnly(String userBareJid, int uid) {
    return ContactInfo(
      uid: uid,
      userBareJid: userBareJid,
      nickname: '', // v13: 留空，不显示 JID localpart
      avatar: null,
      gender: Gender.unknown,
      email: null,
      role: UserRole.student,
      className: null,
      updatedAt: null,
    );
  }

  // ===========================================================================
  // ApiUser 转换方法（主要方法）
  // ===========================================================================

  /// ApiUser → ContactInfo
  ///
  /// [apiUser] 业务用户数据（bareJid, uid, name, avatar, role, gender）
  /// [vCard] 可选的 XMPP vCard 数据（nickname, fullName, avatar）
  ///
  /// 数据优先级：业务数据 > XMPP 数据
  /// - name: apiUser.name > vCard.nickname > vCard.fullName
  /// - avatar: apiUser.avatar > vCard.avatar
  static ContactInfo fromApiUser(im_db.ApiUser apiUser, {im_db.VCard? vCard}) {
    // 名称优先级：业务名称 > vCard 昵称 > vCard 全名
    final displayName = apiUser.name ?? vCard?.nickname ?? vCard?.fullName ?? '';

    // 头像优先级：业务头像 > vCard 头像
    final displayAvatar = apiUser.avatar ?? vCard?.avatar;

    return ContactInfo(
      uid: apiUser.uid ?? 0,
      userBareJid: apiUser.bareJid,
      nickname: displayName,
      avatar: displayAvatar,
      gender: apiUser.gender != null
          ? _parseGender(apiUser.gender!)
          : Gender.unknown,
      email: null, // v16: email 不再需要，设为 null
      role: apiUser.role != null
          ? UserRole.fromString(apiUser.role!)
          : UserRole.student,
      className: null,
      updatedAt: apiUser.updatedAt,
    );
  }

  /// 批量转换 ApiUser → ContactInfo
  static List<ContactInfo> fromApiUserList(
    List<im_db.ApiUser> users, {
    Map<String, im_db.VCard>? vCardMap,
  }) {
    return users.map((user) {
      final vCard = vCardMap?[user.bareJid];
      return fromApiUser(user, vCard: vCard);
    }).toList();
  }

  /// Domain → ApiUsersCompanion
  ///
  /// 用于将 ContactInfo 保存到 ApiUsers 表
  static im_db.ApiUsersCompanion toApiUserCompanion(ContactInfo contactInfo) {
    return im_db.ApiUsersCompanion(
      bareJid: Value(contactInfo.userBareJid),
      uid: Value(contactInfo.uid),
      name: Value(contactInfo.nickname),
      avatar: Value(contactInfo.avatar),
      gender: Value(contactInfo.gender.stringValue),
      role: Value(contactInfo.role.value),
      updatedAt: contactInfo.updatedAt != null
          ? Value(contactInfo.updatedAt!)
          : Value(DateTime.now()),
    );
  }

  // ===========================================================================
  // VCard 转换方法（仅 XMPP 数据，无业务字段）
  // ===========================================================================

  /// VCard → ContactInfo（仅用于 XMPP 数据，缺少业务字段）
  ///
  /// 注意：此方法只有 XMPP 数据，uid=0，role=student（默认值）
  /// 如果需要完整的 ContactInfo，请使用 fromApiUser()
  ///
  /// @deprecated 建议使用 fromApiUser()，VCard 作为补充数据传入
  @Deprecated('Use fromApiUser() with vCard parameter instead')
  static ContactInfo fromVCard(im_db.VCard vCard) {
    return ContactInfo(
      uid: 0, // VCards 表没有 uid
      userBareJid: vCard.bareJid,
      nickname: vCard.nickname ?? vCard.fullName ?? '',
      avatar: vCard.avatar,
      gender: Gender.unknown, // VCards 表没有 gender
      email: null,
      role: UserRole.student, // VCards 表没有 role，使用默认值
      className: null,
      updatedAt: vCard.updatedAt,
    );
  }

  /// Domain → VCardsCompanion
  ///
  /// 用于将 ContactInfo 的 XMPP 部分保存到 VCards 表
  /// 注意：VCards 表只存储 XMPP vCard 数据
  static im_db.VCardsCompanion toVCardCompanion(ContactInfo contactInfo) {
    return im_db.VCardsCompanion(
      bareJid: Value(contactInfo.userBareJid),
      nickname: Value(contactInfo.nickname),
      fullName: const Value.absent(), // ContactInfo 没有 fullName
      avatar: Value(contactInfo.avatar),
      updatedAt: contactInfo.updatedAt != null
          ? Value(contactInfo.updatedAt!)
          : Value(DateTime.now()),
    );
  }

  // ===========================================================================
  // 辅助方法
  // ===========================================================================

  /// 解析性别字符串
  static Gender _parseGender(String genderStr) {
    switch (genderStr.toLowerCase()) {
      case 'male':
        return Gender.male;
      case 'female':
        return Gender.female;
      default:
        return Gender.unknown;
    }
  }

  // ===========================================================================
  // 向后兼容（Deprecated）
  // ===========================================================================

  /// @deprecated v18: 使用 fromApiUser() 替代
  @Deprecated('Use fromApiUser() instead')
  static ContactInfo fromUserCache(im_db.VCard userCache) {
    return fromVCard(userCache);
  }

  /// @deprecated v18: 使用 fromApiUserList() 替代
  @Deprecated('Use fromApiUserList() instead')
  static List<ContactInfo> fromUserCacheList(List<im_db.VCard> users) {
    return users.map((user) => fromVCard(user)).toList();
  }

  /// @deprecated v18: 使用 toVCardCompanion() 或 toApiUserCompanion() 替代
  @Deprecated('Use toVCardCompanion() or toApiUserCompanion() instead')
  static im_db.VCardsCompanion toUserCacheCompanion(ContactInfo contactInfo) {
    return toVCardCompanion(contactInfo);
  }
}

/// Gender 扩展 - 转换为字符串
extension GenderStringExtension on Gender {
  String get stringValue {
    switch (this) {
      case Gender.male:
        return 'male';
      case Gender.female:
        return 'female';
      case Gender.unknown:
        return 'unknown';
    }
  }
}
