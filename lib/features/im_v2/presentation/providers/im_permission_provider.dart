/// IM 权限控制 Provider
///
/// Phase 15.3: 集中管理 IM 模块的权限检查
/// Phase 22: 重构使用 Shared.UserRole
/// Phase 23: 添加 Presence 订阅权限控制
/// v7 更新: 使用 ImRosterDao 替代 ContactsDao
///
/// 提供：
/// - canStartPrivateChat: 是否可以发起私聊
/// - canCreateGroup: 是否可以创建群组
/// - canJoinGroup: 是否可以加入群组
/// - canSendMessage: 是否可以发送消息
/// - canSubscribeToPresence: 是否可以查看他人在线状态
///
/// 业务规则：
/// - 管理员：可以发起任何会话，可以创建群组，可以查看所有人在线状态
/// - 教师：只能与管理员发起单聊，不能创建群组，不能查看在线状态
/// - 学生：不能主动发起单聊，不能创建群组，不能查看在线状态
///
/// 调试模式：
/// - 设置 [kImDebugBypassPermissions] = true 可绕过权限检查
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/im_logger.dart';

import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/features/im_v2/data/database/daos/im_roster_dao.dart';
import 'package:arise_edx/shared/data/database/daos/user_profiles_dao.dart';

import 'package:arise_edx/shared/domain/entities/user.dart';
import 'package:arise_edx/shared/domain/enums/user_role.dart';
import 'package:arise_edx/shared/utils/role_utils.dart';

import 'conversation_provider.dart';

/// 调试开关：绕过权限检查（开发时使用）
///
/// 设置为 true 时，所有用户都拥有完整权限（老师/管理员权限）
/// 发布前务必设置为 false
const bool kImDebugBypassPermissions = false; // MVP: 已关闭权限绕过

/// IM 权限状态
///
/// 业务规则（班级讨论群场景）：
/// - 管理员：可与所有人发起单聊，可创建群组，可查看所有人在线状态
/// - 教师：只能与管理员发起单聊，不能创建群组，不能查看在线状态
/// - 学生：不能主动发起单聊（只能被动），不能创建群组，不能查看在线状态
/// - 群组由管理员创建并拉人，成员不能主动加入
class ImPermissions {
  /// 是否可以发起私聊
  final bool canStartPrivateChat;

  /// 发起私聊的目标限制
  /// - null: 无限制，可与所有人聊天（管理员）
  /// - [TargetRestriction.adminOnly]: 只能与管理员聊天（教师）
  final TargetRestriction? privateChatTargetRestriction;

  /// 是否可以创建群组
  final bool canCreateGroup;

  /// 是否可以发送消息（在已有会话中）
  final bool canSendMessage;

  /// 是否可以查看联系人列表
  final bool canViewContacts;

  /// 是否可以订阅他人在线状态
  final bool canSubscribeToPresence;

  /// 订阅 Presence 的目标限制
  /// - null: 无限制，可订阅所有人（管理员/教师）
  /// - [TargetRestriction.nonAdminOnly]: 不能订阅管理员（学生）
  final TargetRestriction? presenceTargetRestriction;

  /// 用户角色
  final UserRole role;

  const ImPermissions({
    required this.canStartPrivateChat,
    this.privateChatTargetRestriction,
    required this.canCreateGroup,
    required this.canSendMessage,
    required this.canViewContacts,
    required this.canSubscribeToPresence,
    this.presenceTargetRestriction,
    required this.role,
  });

  /// 是否是管理员
  bool get isAdmin => role == UserRole.admin || role == UserRole.superAdmin;

  /// 是否是老师
  bool get isTeacher => role == UserRole.teacher || role == UserRole.seniorTeacher;

  /// 是否是学生
  bool get isStudent => role == UserRole.student || role == UserRole.classMonitor;

  /// 默认权限（未登录时）
  static const ImPermissions guest = ImPermissions(
    canStartPrivateChat: false,
    privateChatTargetRestriction: null,
    canCreateGroup: false,
    canSendMessage: false,
    canViewContacts: false,
    canSubscribeToPresence: false,
    presenceTargetRestriction: null,
    role: UserRole.student, // guest 作为最低权限
  );

  /// 学生权限：不能主动发起单聊，不能创建群组，不能查看在线状态
  static const ImPermissions student = ImPermissions(
    canStartPrivateChat: false,
    privateChatTargetRestriction: null,
    canCreateGroup: false,
    canSendMessage: true,
    canViewContacts: true,
    canSubscribeToPresence: false,
    presenceTargetRestriction: null,
    role: UserRole.student,
  );

  /// 教师权限：只能与管理员发起单聊，不能创建群组，不能查看在线状态
  static const ImPermissions teacher = ImPermissions(
    canStartPrivateChat: true,
    privateChatTargetRestriction: TargetRestriction.adminOnly,
    canCreateGroup: false,
    canSendMessage: true,
    canViewContacts: true,
    canSubscribeToPresence: false,
    presenceTargetRestriction: null,
    role: UserRole.teacher,
  );

  /// 管理员权限：可与所有人发起单聊，可创建群组，可订阅所有人
  static const ImPermissions admin = ImPermissions(
    canStartPrivateChat: true,
    privateChatTargetRestriction: null,
    canCreateGroup: true,
    canSendMessage: true,
    canViewContacts: true,
    canSubscribeToPresence: true,
    presenceTargetRestriction: null,
    role: UserRole.admin,
  );
}

/// 聊天目标限制
enum TargetRestriction {
  /// 只能与管理员聊天
  adminOnly,

  /// 只能与非管理员用户（学生订阅 Presence 时不能看管理员）
  nonAdminOnly,
}

/// IM 权限 Provider
///
/// 根据当前用户角色计算权限
///
/// 使用方式：
/// ```dart
/// final permissions = ref.watch(imPermissionsProvider);
/// if (permissions.canCreateGroup) {
///   // 显示创建群组按钮
/// }
/// ```
///
/// 调试模式：
/// 当 [kImDebugBypassPermissions] = true 时，返回管理员权限
final imPermissionsProvider = Provider<ImPermissions>((ref) {
  // 调试模式：绕过权限检查，返回管理员权限
  if (kImDebugBypassPermissions) {
    return ImPermissions.admin;
  }

  final user = ref.watch(currentUserProvider);

  if (user == null) {
    return ImPermissions.guest;
  }

  // 管理员
  if (user.isAdmin) {
    return ImPermissions.admin;
  }

  // 教师
  if (user.isTeacher) {
    return ImPermissions.teacher;
  }

  // 学生（包括班长）
  return ImPermissions.student;
});

/// 是否可以发起私聊 Provider
final canStartPrivateChatProvider = Provider<bool>((ref) {
  return ref.watch(imPermissionsProvider).canStartPrivateChat;
});

/// 是否可以创建群组 Provider
final canCreateGroupProvider = Provider<bool>((ref) {
  return ref.watch(imPermissionsProvider).canCreateGroup;
});

/// 是否可以发送消息 Provider
final canSendMessageProvider = Provider<bool>((ref) {
  return ref.watch(imPermissionsProvider).canSendMessage;
});

// ===========================================================================
// CheckCanStartConversationUseCase
// ===========================================================================

/// 检查是否可以与指定用户发起会话
///
/// 业务规则：
/// - 不能与自己发起会话
/// - 老师/管理员可以与任何人发起会话
/// - 学生可以与老师、同班同学发起会话
///
/// 注意：当前简化实现，默认允许所有登录用户发起会话
/// 未来可扩展为基于班级关系的权限检查
class CheckCanStartConversationUseCase {
  final User? currentUser;

  CheckCanStartConversationUseCase({required this.currentUser});

  /// 检查是否可以与指定用户发起会话
  ///
  /// [targetUid] 目标用户 UID
  /// 返回 (canStart, reason)
  (bool, String?) check(int targetUid) {
    // 未登录
    if (currentUser == null) {
      return (false, '请先登录');
    }

    // 不能与自己聊天
    if (currentUser!.id == targetUid) {
      return (false, '不能与自己发起会话');
    }

    // 老师/管理员可以与任何人聊天
    if (currentUser!.isTeacher || currentUser!.isAdmin) {
      return (true, null);
    }

    // 学生默认可以与其他人聊天
    // TODO: 未来可添加班级关系检查
    return (true, null);
  }

  /// 检查是否可以与指定 JID 发起会话
  (bool, String?) checkByJid(String targetJid, int currentUid) {
    // 从 JID 提取 UID
    final targetUid = _extractUidFromJid(targetJid);
    if (targetUid == null || targetUid <= 0) {
      return (false, '无效的用户');
    }

    return check(targetUid);
  }

  int? _extractUidFromJid(String bareJid) {
    final localpart = JidHelper.getJidLocalpart(bareJid);
    return localpart != null ? int.tryParse(localpart) : null;
  }
}

/// CheckCanStartConversationUseCase Provider
final checkCanStartConversationUseCaseProvider =
    Provider<CheckCanStartConversationUseCase>((ref) {
  final user = ref.watch(currentUserProvider);
  return CheckCanStartConversationUseCase(currentUser: user);
});

// ===========================================================================
// CheckCanSubscribeToPresenceUseCase
// ===========================================================================

/// 检查是否可以订阅指定用户的在线状态
///
/// 业务规则（教育平台场景）：
/// - 管理员/教师：可以订阅所有人的在线状态
/// - 学生：只能订阅非管理员用户的在线状态
///
/// 使用场景：
/// - 发送消息时自动订阅对方在线状态前的权限检查
///
/// v7 更新：使用 ImRosterDao 替代 ContactsDao
/// v12 更新：角色信息从 SharedDatabase.UserProfiles 获取
class CheckCanSubscribeToPresenceUseCase {
  final ImRosterDao _imRosterDao;
  final UserProfilesDao _userProfilesDao;
  final ImPermissions _permissions;

  CheckCanSubscribeToPresenceUseCase({
    required ImRosterDao imRosterDao,
    required UserProfilesDao userProfilesDao,
    required ImPermissions permissions,
  })  : _imRosterDao = imRosterDao,
        _userProfilesDao = userProfilesDao,
        _permissions = permissions;

  /// 检查当前用户是否可以订阅目标用户的在线状态
  ///
  /// [targetBareJid] 目标用户的 bare JID（格式：uid@domain）
  /// 返回 `true` 表示有权限订阅
  Future<bool> canSubscribeTo(String targetBareJid) async {
    // 调试模式：绕过权限检查
    if (kImDebugBypassPermissions) {
      return true;
    }

    // 基础权限检查
    if (!_permissions.canSubscribeToPresence) {
      imLog('无订阅权限', tag: 'PresencePermission');
      return false;
    }

    // 无目标限制：可以订阅所有人
    if (_permissions.presenceTargetRestriction == null) {
      return true;
    }

    // 有限制：需要检查目标用户角色
    final targetRole = await _getTargetRole(targetBareJid);

    final allowed = _checkRestriction(targetRole);

    imLog(
      '${_permissions.role.name} → ${targetRole?.name ?? "unknown"} = ${allowed ? "allowed" : "denied"}',
      tag: 'PresencePermission',
    );

    return allowed;
  }

  /// 获取目标用户的角色
  ///
  /// v7 更新：从 ImRoster 获取 uid，再从 UserProfile 获取 roles
  Future<UserRole?> _getTargetRole(String targetBareJid) async {
    // 确保 JID 规范化（参数虽名为 bareJid，仍需防御性规范化）
    final normalizedTargetBareJid = JidHelper.normalizeBareJid(targetBareJid);
    final roster = await _imRosterDao.getByBareJid(normalizedTargetBareJid);

    if (roster == null) {
      // 联系人不存在，默认允许（后续会通过 Roster 同步补充信息）
      imLogWarn('未找到联系人 $normalizedTargetBareJid', tag: 'PresencePermission');
      return null;
    }

    // 检查 uid 是否有效
    final uid = roster.uid;
    if (uid == null) {
      imLogWarn('联系人 uid 为空: $normalizedTargetBareJid', tag: 'PresencePermission');
      return null;
    }

    // 从 UserProfile 获取角色
    final profile = await _userProfilesDao.get(uid);
    if (profile == null) {
      imLogWarn('未找到用户信息 uid=$uid', tag: 'PresencePermission');
      return null;
    }

    return _parseRoles(profile.roles);
  }

  /// 解析 roles JSON 字符串
  ///
  /// roles 格式: '["student"]' 或 '["teacher", "admin"]'
  /// 返回最高优先级的角色
  UserRole? _parseRoles(String rolesJson) {
    try {
      final decoded = jsonDecode(rolesJson);
      if (decoded is! List || decoded.isEmpty) {
        return null;
      }

      final roles = decoded.cast<String>();

      // 按优先级返回最高角色
      for (final role in roles) {
        switch (role.toLowerCase()) {
          case 'admin':
          case 'superadmin':
            return UserRole.admin;
          case 'teacher':
          case 'seniorteacher':
            return UserRole.teacher;
          case 'student':
          case 'classmonitor':
            return UserRole.student;
        }
      }

      return null;
    } catch (_) {
      return null;
    }
  }

  /// 根据限制类型检查是否允许
  bool _checkRestriction(UserRole? targetRole) {
    switch (_permissions.presenceTargetRestriction) {
      case TargetRestriction.nonAdminOnly:
        // 不能订阅管理员
        if (targetRole == UserRole.admin ||
            targetRole == UserRole.superAdmin) {
          return false;
        }
        return true;

      case TargetRestriction.adminOnly:
        // 只能订阅管理员（这个场景暂不用于 Presence）
        return targetRole == UserRole.admin ||
            targetRole == UserRole.superAdmin;

      case null:
        return true;
    }
  }
}

/// CheckCanSubscribeToPresenceUseCase Provider
///
/// v7 更新：使用 ImRosterDao 替代 ContactsDao
/// v12 更新：添加 userProfilesDao 依赖
final checkCanSubscribeToPresenceUseCaseProvider =
    Provider<CheckCanSubscribeToPresenceUseCase>((ref) {
  final imRosterDao = ref.watch(imRosterDaoProvider);
  final userProfilesDao = ref.watch(userProfilesDaoProvider);
  final permissions = ref.watch(imPermissionsProvider);
  return CheckCanSubscribeToPresenceUseCase(
    imRosterDao: imRosterDao,
    userProfilesDao: userProfilesDao,
    permissions: permissions,
  );
});
