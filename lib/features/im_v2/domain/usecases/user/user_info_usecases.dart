/// 用户信息 UseCase 集合
///
/// Phase 6: 用户信息管理 UseCase
///
/// 包含：
/// - GetUserProfileUseCase: 获取用户资料
/// - UpdateUserProfileUseCase: 更新用户资料
/// - GetUserPresenceUseCase: 获取用户在线状态
/// - SearchUsersUseCase: 搜索用户
///
/// 架构位置：
/// ```
/// UI → UseCase → ContactRepository / PresenceRepository
///                        ↓
///              ImUserCacheDao + PresenceCache
/// ```
library;

import 'package:arise_edx/features/im_v2/domain/core/result.dart';
import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/entities/contact_info.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/contact_repository.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/presence_repository.dart';

// ===========================================================================
// GetUserProfileUseCase
// ===========================================================================

/// 获取用户资料 UseCase
///
/// 获取单个或批量用户的详细资料信息。
///
/// 数据来源优先级：
/// 1. 本地缓存（ImUserCache）
/// 2. 远程 API（如缓存未命中或需要刷新）
///
/// 使用场景：
/// - 查看用户详情页
/// - 显示消息发送者信息
/// - 群成员列表展示
///
/// 示例：
/// ```dart
/// // 获取单个用户资料
/// final result = await getUserProfileUseCase.execute(
///   GetUserProfileParams.single(userBareJid: 'user@example.com'),
/// );
///
/// // 批量获取用户资料
/// final result = await getUserProfileUseCase.execute(
///   GetUserProfileParams.batch(
///     userBareJids: ['user1@example.com', 'user2@example.com'],
///   ),
/// );
/// ```
class GetUserProfileUseCase
    extends UseCase<GetUserProfileParams, List<ContactInfo>> {
  final ContactRepository _contactRepository;

  GetUserProfileUseCase(this._contactRepository);

  @override
  Future<Result<List<ContactInfo>>> execute(GetUserProfileParams params) async {
    try {
      if (params.userBareJids.isEmpty) {
        return Result.success([]);
      }

      List<ContactInfo> contacts;

      if (params.forceRefresh) {
        // 强制从 API 刷新
        contacts = await _contactRepository.syncContactsByJids(
          jids: params.userBareJids,
          requesterUid: params.requesterUid ?? 0,
          forceRefresh: true,
        );
      } else {
        // 优先使用缓存
        final cachedMap =
            await _contactRepository.getContactsByJids(params.userBareJids);

        // 找出未缓存的 JID
        final missingJids = params.userBareJids
            .where((jid) => !cachedMap.containsKey(jid))
            .toList();

        if (missingJids.isNotEmpty && params.requesterUid != null) {
          // 从 API 获取缺失的联系人
          final fetchedContacts = await _contactRepository.syncContactsByJids(
            jids: missingJids,
            requesterUid: params.requesterUid!,
          );

          // 合并缓存和新获取的数据
          for (final contact in fetchedContacts) {
            cachedMap[contact.userBareJid] = contact;
          }
        }

        // 按原始顺序返回
        contacts = params.userBareJids
            .map((jid) => cachedMap[jid])
            .whereType<ContactInfo>()
            .toList();
      }

      return Result.success(contacts);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 获取用户资料参数
class GetUserProfileParams {
  /// 用户 JID 列表
  final List<String> userBareJids;

  /// 请求者 UID（用于 API 权限控制）
  final int? requesterUid;

  /// 是否强制刷新（忽略缓存）
  final bool forceRefresh;

  const GetUserProfileParams({
    required this.userBareJids,
    this.requesterUid,
    this.forceRefresh = false,
  });

  /// 工厂构造：获取单个用户
  factory GetUserProfileParams.single({
    required String userBareJid,
    int? requesterUid,
    bool forceRefresh = false,
  }) {
    return GetUserProfileParams(
      userBareJids: [userBareJid],
      requesterUid: requesterUid,
      forceRefresh: forceRefresh,
    );
  }

  /// 工厂构造：批量获取用户
  factory GetUserProfileParams.batch({
    required List<String> userBareJids,
    int? requesterUid,
    bool forceRefresh = false,
  }) {
    return GetUserProfileParams(
      userBareJids: userBareJids,
      requesterUid: requesterUid,
      forceRefresh: forceRefresh,
    );
  }
}

// ===========================================================================
// UpdateUserProfileUseCase
// ===========================================================================

/// 更新用户资料 UseCase
///
/// 更新当前用户的资料信息（需要后端 API 支持）。
///
/// 使用场景：
/// - 用户编辑个人资料
/// - 更新头像
/// - 修改昵称
///
/// 注意：此 UseCase 目前为接口预留，需要后端 API 支持。
///
/// 示例：
/// ```dart
/// final result = await updateUserProfileUseCase.execute(
///   UpdateUserProfileParams(
///     nickname: '新昵称',
///     avatar: 'https://example.com/avatar.jpg',
///   ),
/// );
/// ```
class UpdateUserProfileUseCase
    extends UseCase<UpdateUserProfileParams, ContactInfo> {
  // 预留：需要 UserProfileRepository 或 API 服务
  // final UserProfileService _profileService;

  UpdateUserProfileUseCase();

  @override
  Future<Result<ContactInfo>> execute(UpdateUserProfileParams params) async {
    // Phase 6 预留实现
    // 待后端 API 支持后实现以下逻辑：
    // 1. 调用更新 API
    // 2. 更新本地缓存
    // 3. 返回更新后的用户信息

    return Result.failureMessage('用户资料更新功能暂未实现，请等待后续版本');
  }
}

/// 更新用户资料参数
class UpdateUserProfileParams {
  /// 新昵称（null 表示不更新）
  final String? nickname;

  /// 新头像 URL（null 表示不更新）
  final String? avatar;

  /// 新签名/状态（null 表示不更新）
  final String? statusText;

  /// 新性别（null 表示不更新）
  final int? gender;

  const UpdateUserProfileParams({
    this.nickname,
    this.avatar,
    this.statusText,
    this.gender,
  });

  /// 是否有任何字段需要更新
  bool get hasChanges =>
      nickname != null ||
      avatar != null ||
      statusText != null ||
      gender != null;
}

// ===========================================================================
// GetUserPresenceUseCase
// ===========================================================================

/// 获取用户在线状态 UseCase
///
/// 获取单个或多个用户的当前在线状态。
///
/// 数据来源：
/// - PresenceCache（内存缓存）
/// - XMPP Presence 订阅
///
/// 使用场景：
/// - 会话列表显示在线状态
/// - 用户详情页显示状态
/// - 群成员在线状态统计
///
/// 示例：
/// ```dart
/// // 获取单个用户状态
/// final result = await getUserPresenceUseCase.execute(
///   GetUserPresenceParams.single(userBareJid: 'user@example.com'),
/// );
///
/// // 批量获取用户状态
/// final result = await getUserPresenceUseCase.execute(
///   GetUserPresenceParams.batch(
///     userBareJids: ['user1@example.com', 'user2@example.com'],
///   ),
/// );
/// ```
class GetUserPresenceUseCase
    extends UseCase<GetUserPresenceParams, Map<String, UserPresenceInfo>> {
  final PresenceRepository _presenceRepository;

  GetUserPresenceUseCase(this._presenceRepository);

  @override
  Future<Result<Map<String, UserPresenceInfo>>> execute(
    GetUserPresenceParams params,
  ) async {
    try {
      if (params.userBareJids.isEmpty) {
        return Result.success({});
      }

      final presences =
          await _presenceRepository.getPresences(params.userBareJids);

      // 转换为 UserPresenceInfo
      final result = <String, UserPresenceInfo>{};
      for (final jid in params.userBareJids) {
        final presence = presences[jid];
        result[jid] = UserPresenceInfo(
          userBareJid: jid,
          isOnline: presence?.isOnline ?? false,
          status: _mapPresenceStatus(presence),
          statusText: presence?.status,
          lastSeen: null, // 本地缓存不存储最后在线时间
        );
      }

      return Result.success(result);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }

  PresenceStatus _mapPresenceStatus(ImPresence? presence) {
    if (presence == null || !presence.isOnline) {
      return PresenceStatus.unavailable;
    }

    switch (presence.show) {
      case 'away':
        return PresenceStatus.away;
      case 'dnd':
        return PresenceStatus.dnd;
      case 'xa':
        return PresenceStatus.xa;
      default:
        return PresenceStatus.available;
    }
  }
}

/// 获取用户在线状态参数
class GetUserPresenceParams {
  /// 用户 JID 列表
  final List<String> userBareJids;

  const GetUserPresenceParams({required this.userBareJids});

  /// 工厂构造：获取单个用户状态
  factory GetUserPresenceParams.single({required String userBareJid}) {
    return GetUserPresenceParams(userBareJids: [userBareJid]);
  }

  /// 工厂构造：批量获取用户状态
  factory GetUserPresenceParams.batch({required List<String> userBareJids}) {
    return GetUserPresenceParams(userBareJids: userBareJids);
  }
}

/// 用户在线状态信息
class UserPresenceInfo {
  /// 用户 JID
  final String userBareJid;

  /// 是否在线
  final bool isOnline;

  /// 状态类型
  final PresenceStatus status;

  /// 状态文本（如"开会中"）
  final String? statusText;

  /// 最后在线时间（如果已知）
  final DateTime? lastSeen;

  const UserPresenceInfo({
    required this.userBareJid,
    required this.isOnline,
    required this.status,
    this.statusText,
    this.lastSeen,
  });

  /// 状态显示文本
  String get displayStatus {
    if (!isOnline) return '离线';
    switch (status) {
      case PresenceStatus.available:
        return statusText ?? '在线';
      case PresenceStatus.away:
        return statusText ?? '离开';
      case PresenceStatus.dnd:
        return statusText ?? '忙碌';
      case PresenceStatus.xa:
        return statusText ?? '离开';
      case PresenceStatus.unavailable:
        return '离线';
    }
  }
}

// ===========================================================================
// SearchUsersUseCase
// ===========================================================================

/// 搜索用户 UseCase
///
/// 在本地缓存和/或远程搜索用户。
///
/// 搜索范围：
/// - 本地缓存的联系人
/// - 远程用户搜索（如需要）
///
/// 搜索字段：
/// - 昵称（模糊匹配）
/// - JID（精确/模糊匹配）
/// - UID（精确匹配）
///
/// 使用场景：
/// - 联系人列表搜索
/// - 发起聊天时选择用户
/// - 群聊邀请成员
///
/// 示例：
/// ```dart
/// final result = await searchUsersUseCase.execute(
///   SearchUsersParams(
///     keyword: '张三',
///     searchScope: SearchScope.local,
///     limit: 20,
///   ),
/// );
/// result.whenSuccess((users) {
///   print('找到 ${users.length} 个用户');
/// });
/// ```
class SearchUsersUseCase
    extends UseCase<SearchUsersParams, List<ContactInfo>> {
  final ContactRepository _contactRepository;

  SearchUsersUseCase(this._contactRepository);

  @override
  Future<Result<List<ContactInfo>>> execute(SearchUsersParams params) async {
    try {
      if (params.keyword.isEmpty) {
        return Result.success([]);
      }

      List<ContactInfo> results;

      switch (params.searchScope) {
        case SearchScope.local:
          // 仅搜索本地缓存
          results = await _contactRepository.searchContacts(params.keyword);

        case SearchScope.remote:
          // 仅搜索远程（待后端支持）
          // TODO: 实现远程搜索 API
          return Result.failureMessage('远程搜索功能暂未实现');

        case SearchScope.both:
          // 先搜本地，再搜远程
          results = await _contactRepository.searchContacts(params.keyword);
          // TODO: 合并远程搜索结果
      }

      // 应用限制
      if (params.limit != null && results.length > params.limit!) {
        results = results.take(params.limit!).toList();
      }

      // 应用角色过滤（按角色名称字符串匹配）
      if (params.roleFilter != null) {
        results = results
            .where((c) => c.role.name == params.roleFilter)
            .toList();
      }

      return Result.success(results);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 搜索用户参数
class SearchUsersParams {
  /// 搜索关键字
  final String keyword;

  /// 搜索范围
  final SearchScope searchScope;

  /// 结果数量限制
  final int? limit;

  /// 角色过滤（如 'student', 'teacher', 'admin'）
  final String? roleFilter;

  const SearchUsersParams({
    required this.keyword,
    this.searchScope = SearchScope.local,
    this.limit,
    this.roleFilter,
  });

  /// 工厂构造：本地搜索
  factory SearchUsersParams.local({
    required String keyword,
    int? limit,
    String? roleFilter,
  }) {
    return SearchUsersParams(
      keyword: keyword,
      searchScope: SearchScope.local,
      limit: limit,
      roleFilter: roleFilter,
    );
  }

  /// 工厂构造：全局搜索
  factory SearchUsersParams.global({
    required String keyword,
    int? limit,
  }) {
    return SearchUsersParams(
      keyword: keyword,
      searchScope: SearchScope.both,
      limit: limit,
    );
  }
}

/// 搜索范围
enum SearchScope {
  /// 仅搜索本地缓存
  local,

  /// 仅搜索远程服务器
  remote,

  /// 搜索本地和远程
  both,
}

// ===========================================================================
// 便捷版 UseCase
// ===========================================================================

/// 获取在线用户列表 UseCase（便捷版）
///
/// 获取当前所有在线的用户 JID 列表
class GetOnlineUsersUseCase extends UseCase<NoParams, List<String>> {
  final PresenceRepository _presenceRepository;

  GetOnlineUsersUseCase(this._presenceRepository);

  @override
  Future<Result<List<String>>> execute(NoParams params) async {
    try {
      final onlineUsers = await _presenceRepository.getOnlineUsers();
      return Result.success(onlineUsers);
    } catch (e, stackTrace) {
      return Result.failureException(e, stackTrace);
    }
  }
}

/// 监听用户在线状态 UseCase（便捷版）
///
/// 返回特定用户的在线状态变化 Stream
class WatchUserPresenceUseCase {
  final PresenceRepository _presenceRepository;

  WatchUserPresenceUseCase(this._presenceRepository);

  /// 监听特定用户的在线状态
  Stream<ImPresence> watch(String userBareJid) {
    return _presenceRepository.watchPresence(userBareJid);
  }

  /// 监听所有用户的在线状态
  Stream<ImPresence> watchAll() {
    return _presenceRepository.watchAllPresences();
  }
}
