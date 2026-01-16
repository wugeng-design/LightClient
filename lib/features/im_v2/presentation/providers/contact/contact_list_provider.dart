/// 联系人列表 Provider - Phase 16.1
///
/// 提供联系人列表页面所需的数据和状态管理
///
/// 功能：
/// - 获取所有联系人（响应式）
/// - 搜索过滤
/// - 按首字母分组
/// - 基于角色的过滤（教师只看管理员）
/// - 创建单聊时自动添加 Roster（可配置）
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/im_logger.dart';

import '../../../core/config/im_config.dart';
import '../../../data/mappers/contact_mapper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../../domain/entities/conversation.dart';
import '../conversation/conversation_provider.dart' show conversationRepositoryProvider, contactRepositoryProvider, apiUsersDaoProvider;
import '../infrastructure/coordinator_providers.dart' show sendCoordinatorProvider;
import '../user/im_permission_provider.dart';

/// 所有联系人 Provider（响应式）
///
/// 监听数据库变化，自动更新
final allContactsProvider = StreamProvider<List<ContactInfo>>((ref) {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.watchContacts();
});

/// 搜索关键词 Provider
final contactSearchQueryProvider = StateProvider<String>((ref) => '');

/// 过滤后的联系人 Provider
///
/// 根据搜索关键词和用户角色过滤联系人列表：
/// - 管理员/调试模式：显示所有联系人
/// - 教师：只显示管理员联系人
/// - 学生：不应该访问通讯录（由 UI 层控制）
final filteredContactsProvider = Provider<AsyncValue<List<ContactInfo>>>((ref) {
  final contactsAsync = ref.watch(allContactsProvider);
  final query = ref.watch(contactSearchQueryProvider).toLowerCase().trim();
  final permissions = ref.watch(imPermissionsProvider);

  return contactsAsync.whenData((contacts) {
    var filtered = contacts;

    // 角色过滤：教师只看管理员
    if (permissions.isTeacher) {
      filtered = filtered.where((c) => c.isAdmin).toList();
    }

    // 搜索过滤（仅匹配用户名称，不匹配 bareJid/uid）
    if (query.isNotEmpty) {
      filtered = filtered.where((contact) {
        return contact.nickname.toLowerCase().contains(query);
      }).toList();
    }

    return filtered;
  });
});

/// 分组后的联系人 Provider
///
/// 按首字母分组，返回 `Map<String, List<ContactInfo>>`
/// 键为大写字母（A-Z）或 # 表示非字母开头
final groupedContactsProvider =
    Provider<AsyncValue<Map<String, List<ContactInfo>>>>((ref) {
  final filteredAsync = ref.watch(filteredContactsProvider);

  return filteredAsync.whenData((contacts) {
    final grouped = <String, List<ContactInfo>>{};

    for (final contact in contacts) {
      final firstChar = _getFirstLetter(contact.nickname);
      grouped.putIfAbsent(firstChar, () => []).add(contact);
    }

    // 按字母顺序排序，# 放最后
    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == '#') return 1;
        if (b == '#') return -1;
        return a.compareTo(b);
      });

    final sortedMap = <String, List<ContactInfo>>{};
    for (final key in sortedKeys) {
      // 每组内按昵称排序
      final list = grouped[key]!
        ..sort((a, b) => a.nickname.compareTo(b.nickname));
      sortedMap[key] = list;
    }

    return sortedMap;
  });
});

/// 可用的字母索引 Provider
///
/// 返回当前联系人列表中存在的字母列表
final availableLettersProvider = Provider<List<String>>((ref) {
  final groupedAsync = ref.watch(groupedContactsProvider);

  return groupedAsync.maybeWhen(
    data: (grouped) => grouped.keys.toList(),
    orElse: () => [],
  );
});

/// 获取昵称首字母（大写）
///
/// - 中文：取首字母拼音（简化：直接用 #）
/// - 英文：取首字母大写
/// - 其他：返回 #
String _getFirstLetter(String name) {
  if (name.isEmpty) return '#';

  final firstChar = name[0].toUpperCase();

  // 英文字母
  if (RegExp(r'[A-Z]').hasMatch(firstChar)) {
    return firstChar;
  }

  // 中文或其他字符：简化处理，使用 pinyin 库可以更精确
  // 这里暂时返回 #，后续可集成 lpinyin 库
  return '#';
}

// =============================================================================
// 会话操作
// =============================================================================

/// 根据联系人获取或创建会话
///
/// 优先从数据库获取现有会话，如果不存在则创建一个临时会话对象
/// 临时会话在发送第一条消息时会自动持久化
///
/// 当创建新会话且 [ImConfig.autoAddToRosterOnChat] 为 true 时，
/// 会自动发送 Roster 订阅请求，确保对方能看到你的在线状态
///
/// 注意：此方法会将联系人信息保存到 ApiUsers 表，确保 ChatAppBar 能正确显示
final getOrCreateConversationProvider =
    FutureProvider.family<Conversation, ContactInfo>((ref, contact) async {
  final repository = ref.watch(conversationRepositoryProvider);
  final config = ref.watch(imConfigProvider);
  final apiUsersDao = ref.watch(apiUsersDaoProvider);

  // 确保联系人信息保存到 ApiUsers 表
  // 这样 ChatAppBar 等组件能从 ApiUsers 获取用户昵称和头像
  try {
    final companion = ContactMapper.toApiUserCompanion(contact);
    await apiUsersDao.upsert(companion);
    imLog('保存联系人到 ApiUsers: ${contact.nickname}', tag: 'Contact');
  } catch (e) {
    // 保存失败不影响会话创建
    imLogWarn('保存联系人到 ApiUsers 失败: $e', tag: 'Contact');
  }

  // 尝试获取现有会话
  final existing = await repository.getConversationByJid(contact.userBareJid);
  if (existing != null) {
    return existing;
  }

  // 创建新会话时，如果配置了自动添加 Roster，则发送订阅请求
  if (config.autoAddToRosterOnChat) {
    try {
      final sendCoordinator = ref.read(sendCoordinatorProvider);
      sendCoordinator.sendRosterSubscribe(contact.userBareJid);
      imLog('自动发送 Roster 订阅请求: ${contact.userBareJid}', tag: 'Roster');
    } catch (e) {
      // 订阅失败不影响会话创建
      imLogWarn('Roster 订阅请求失败: $e', tag: 'Roster');
    }
  }

  // 创建临时会话对象（不立即持久化，等待发送消息时自动创建）
  return Conversation(
    id: contact.userBareJid,
    name: contact.nickname,
    avatarUrl: contact.avatar,
    lastMessage: null,
    lastMessageTime: DateTime.now().toUtc(),
    unreadCount: 0,
    isPinned: false,
    isMuted: false,
    isGroup: false,
    draft: null,
  );
});

// =============================================================================
// Phase 22: 分组统计 Provider
// =============================================================================

/// 联系人分组类型
enum ContactGroupType {
  /// 按角色分组
  role,

  /// 按班级分组
  className,

  /// 按首字母分组
  letter,
}

/// 当前分组类型 Provider
final contactGroupTypeProvider = StateProvider<ContactGroupType>((ref) {
  return ContactGroupType.role; // 默认按角色分组
});

/// 按角色分组的联系人数量 Provider
///
/// 返回 `Map<String, int>`（role -> count）
final contactCountByRoleProvider = FutureProvider<Map<String, int>>((ref) async {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.getContactCountByRole();
});

/// 按班级分组的联系人数量 Provider
///
/// 返回 `Map<String, int>`（className -> count）
final contactCountByClassProvider = FutureProvider<Map<String, int>>((ref) async {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.getContactCountByClass();
});

/// 联系人总数 Provider
final contactTotalCountProvider = FutureProvider<int>((ref) async {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.getContactCount();
});

/// 按角色分组的联系人 Provider
///
/// 参数: role 字符串（如 'student', 'teacher', 'admin'）
final contactsByRoleProvider =
    StreamProvider.family<List<ContactInfo>, String>((ref, role) {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.watchContactsByRole(role);
});

/// 按班级分组的联系人 Provider
///
/// 返回 `Map<String, List<ContactInfo>>`（className -> contacts）
final contactsByClassProvider =
    Provider<AsyncValue<Map<String, List<ContactInfo>>>>((ref) {
  final contactsAsync = ref.watch(allContactsProvider);

  return contactsAsync.whenData((contacts) {
    final grouped = <String, List<ContactInfo>>{};

    for (final contact in contacts) {
      final className = contact.className ?? '无班级';
      grouped.putIfAbsent(className, () => []).add(contact);
    }

    // 排序：按班级名称排序，"无班级"放最后
    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        if (a == '无班级') return 1;
        if (b == '无班级') return -1;
        return a.compareTo(b);
      });

    final sortedMap = <String, List<ContactInfo>>{};
    for (final key in sortedKeys) {
      sortedMap[key] = grouped[key]!
        ..sort((a, b) => a.nickname.compareTo(b.nickname));
    }

    return sortedMap;
  });
});

/// 按角色分组的联系人 Provider
///
/// 返回 `Map<String, List<ContactInfo>>`（roleDisplayName -> contacts）
final contactsByRoleGroupedProvider =
    Provider<AsyncValue<Map<String, List<ContactInfo>>>>((ref) {
  final contactsAsync = ref.watch(allContactsProvider);

  return contactsAsync.whenData((contacts) {
    final grouped = <String, List<ContactInfo>>{};

    for (final contact in contacts) {
      final roleDisplayName = contact.role.displayName;
      grouped.putIfAbsent(roleDisplayName, () => []).add(contact);
    }

    // 排序：按角色优先级排序
    // 优先级：超级管理员 > 管理员 > 高级教师 > 教师 > 班长 > 学员
    const rolePriority = {
      '超级管理员': 0,
      '管理员': 1,
      '高级教师': 2,
      '教师': 3,
      '班长': 4,
      '学员': 5,
    };

    final sortedKeys = grouped.keys.toList()
      ..sort((a, b) {
        final priorityA = rolePriority[a] ?? 99;
        final priorityB = rolePriority[b] ?? 99;
        return priorityA.compareTo(priorityB);
      });

    final sortedMap = <String, List<ContactInfo>>{};
    for (final key in sortedKeys) {
      sortedMap[key] = grouped[key]!
        ..sort((a, b) => a.nickname.compareTo(b.nickname));
    }

    return sortedMap;
  });
});

/// 同步联系人 Provider
///
/// 从 API 同步联系人列表
final syncContactsProvider = FutureProvider<int>((ref) async {
  final repository = ref.watch(contactRepositoryProvider);
  return repository.syncContactsFromApi();
});

/// 手动触发同步的操作类
class ContactSyncOperations {
  ContactSyncOperations(this._ref);

  final Ref _ref;

  /// 同步联系人（增量同步）
  Future<int> sync() async {
    final repository = _ref.read(contactRepositoryProvider);
    final count = await repository.syncContactsFromApi();
    // 刷新相关 Provider
    _ref.invalidate(contactCountByRoleProvider);
    _ref.invalidate(contactCountByClassProvider);
    _ref.invalidate(contactTotalCountProvider);
    return count;
  }

  /// 强制全量同步
  Future<int> forceSync() async {
    final repository = _ref.read(contactRepositoryProvider);
    final count = await repository.syncContactsFromApi(forceFullSync: true);
    // 刷新相关 Provider
    _ref.invalidate(contactCountByRoleProvider);
    _ref.invalidate(contactCountByClassProvider);
    _ref.invalidate(contactTotalCountProvider);
    return count;
  }
}

/// 联系人同步操作 Provider
final contactSyncOperationsProvider = Provider<ContactSyncOperations>((ref) {
  return ContactSyncOperations(ref);
});
