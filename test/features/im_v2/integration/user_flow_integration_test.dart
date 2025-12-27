/// 用户信息流程集成测试
///
/// Phase 7: 测试覆盖 - 集成测试
///
/// 测试场景：
/// - 用户资料获取流程：缓存查询 → API获取 → 本地存储
/// - 在线状态流程：订阅 → 接收状态更新 → 状态展示
/// - 搜索流程：本地搜索 → 结果过滤 → 分页
/// - 多用户并发查询
import 'dart:async';

import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/entities/contact_info.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/contact_repository.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/presence_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/user/user_info_usecases.dart';
import 'package:arise_edx/shared/domain/enums/user_role.dart';
import 'package:flutter_test/flutter_test.dart';

/// 集成测试用 ContactRepository 实现
class IntegrationContactRepository implements ContactRepository {
  final Map<String, ContactInfo> _contacts = {};
  final _contactsController = StreamController<List<ContactInfo>>.broadcast();
  DateTime? _lastSyncTime;

  // 调用记录
  final List<String> actionLog = [];
  int apiCallCount = 0;

  void reset() {
    _contacts.clear();
    _lastSyncTime = null;
    actionLog.clear();
    apiCallCount = 0;
  }

  void dispose() {
    _contactsController.close();
  }

  /// 添加测试联系人
  void addContact(ContactInfo contact) {
    _contacts[contact.userBareJid] = contact;
    _emitContacts();
  }

  /// 批量添加联系人
  void addContacts(List<ContactInfo> contacts) {
    for (final contact in contacts) {
      _contacts[contact.userBareJid] = contact;
    }
    _emitContacts();
  }

  @override
  Future<List<ContactInfo>> syncContactsByJids({
    required List<String> jids,
    required int requesterUid,
    bool forceRefresh = false,
  }) async {
    actionLog.add('syncContactsByJids(${jids.length} jids, force=$forceRefresh)');
    apiCallCount++;

    // 模拟API调用延迟
    await Future.delayed(const Duration(milliseconds: 10));

    // 返回已有的联系人，模拟从API获取
    return jids
        .where((jid) => _contacts.containsKey(jid))
        .map((jid) => _contacts[jid]!)
        .toList();
  }

  @override
  Future<Map<String, ContactInfo>> getContactsByJids(List<String> jids) async {
    actionLog.add('getContactsByJids(${jids.length} jids)');

    final result = <String, ContactInfo>{};
    for (final jid in jids) {
      if (_contacts.containsKey(jid)) {
        result[jid] = _contacts[jid]!;
      }
    }
    return result;
  }

  @override
  Future<ContactInfo?> getContactByJid(String contactBareJid) async {
    actionLog.add('getContactByJid($contactBareJid)');
    return _contacts[contactBareJid];
  }

  @override
  Future<List<ContactInfo>> getAllContacts() async {
    actionLog.add('getAllContacts()');
    return _contacts.values.toList();
  }

  @override
  Stream<List<ContactInfo>> watchContacts() {
    return _contactsController.stream;
  }

  @override
  Future<List<ContactInfo>> searchContacts(String keyword) async {
    actionLog.add('searchContacts($keyword)');

    return _contacts.values.where((c) {
      final lowerKeyword = keyword.toLowerCase();
      return c.nickname.toLowerCase().contains(lowerKeyword) ||
          c.userBareJid.toLowerCase().contains(lowerKeyword);
    }).toList();
  }

  @override
  Future<int> syncContactsFromApi({bool forceFullSync = false}) async {
    actionLog.add('syncContactsFromApi(force=$forceFullSync)');
    apiCallCount++;
    _lastSyncTime = DateTime.now();
    return _contacts.length;
  }

  @override
  Future<DateTime?> getLastSyncTime() async {
    return _lastSyncTime;
  }

  @override
  Future<int> getContactCount() async {
    return _contacts.length;
  }

  @override
  Future<Map<String, int>> getContactCountByRole() async {
    final counts = <String, int>{};
    for (final contact in _contacts.values) {
      final roleStr = contact.role.name;
      counts[roleStr] = (counts[roleStr] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Future<Map<String, int>> getContactCountByClass() async {
    final counts = <String, int>{};
    for (final contact in _contacts.values) {
      final className = contact.className ?? 'unknown';
      counts[className] = (counts[className] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Future<List<ContactInfo>> getContactsByRole(String role) async {
    actionLog.add('getContactsByRole($role)');
    return _contacts.values.where((c) => c.role.name == role).toList();
  }

  @override
  Stream<List<ContactInfo>> watchContactsByRole(String role) {
    return _contactsController.stream.map(
      (contacts) => contacts.where((c) => c.role.name == role).toList(),
    );
  }

  @override
  Future<List<ContactInfo>> getClassContacts({
    required int classId,
    String? role,
    bool forceRefresh = false,
  }) async {
    actionLog.add('getClassContacts(classId=$classId, role=$role)');
    return _contacts.values.where((c) {
      if (role != null && c.role.name != role) return false;
      return true;
    }).toList();
  }

  void _emitContacts() {
    if (!_contactsController.isClosed) {
      _contactsController.add(_contacts.values.toList());
    }
  }
}

/// 集成测试用 PresenceRepository 实现
class IntegrationPresenceRepository implements PresenceRepository {
  final Map<String, ImPresence> _presences = {};
  final List<String> _onlineUsers = [];
  final _presenceController = StreamController<ImPresence>.broadcast();
  final _subscriptionRequestController = StreamController<ImPresence>.broadcast();

  PresenceStatus _myPresence = PresenceStatus.available;
  String? _myStatusText;

  // 调用记录
  final List<String> actionLog = [];
  final Set<String> _subscriptions = {};

  void reset() {
    _presences.clear();
    _onlineUsers.clear();
    _myPresence = PresenceStatus.available;
    _myStatusText = null;
    actionLog.clear();
    _subscriptions.clear();
  }

  void dispose() {
    _presenceController.close();
    _subscriptionRequestController.close();
  }

  /// 设置用户在线状态
  void setUserOnline(String jid, {String? show, String? status}) {
    final presence = ImPresence(from: jid, show: show, status: status);
    _presences[jid] = presence;
    if (!_onlineUsers.contains(jid)) {
      _onlineUsers.add(jid);
    }
    _emitPresence(presence);
  }

  /// 设置用户离线
  void setUserOffline(String jid) {
    final presence = ImPresence(from: jid, type: 'unavailable');
    _presences[jid] = presence;
    _onlineUsers.remove(jid);
    _emitPresence(presence);
  }

  @override
  Future<void> setMyPresence(
    PresenceStatus status, {
    String? statusText,
    int? priority,
  }) async {
    actionLog.add('setMyPresence($status, statusText=$statusText)');
    _myPresence = status;
    _myStatusText = statusText;
  }

  @override
  PresenceStatus get myPresence => _myPresence;

  @override
  String? get myStatusText => _myStatusText;

  @override
  Future<void> subscribePresence(String userBareJid) async {
    actionLog.add('subscribePresence($userBareJid)');
    _subscriptions.add(userBareJid);
  }

  @override
  Future<void> unsubscribePresence(String userBareJid) async {
    actionLog.add('unsubscribePresence($userBareJid)');
    _subscriptions.remove(userBareJid);
  }

  @override
  Future<void> approveSubscription(String userBareJid) async {
    actionLog.add('approveSubscription($userBareJid)');
  }

  @override
  Future<void> denySubscription(String userBareJid) async {
    actionLog.add('denySubscription($userBareJid)');
  }

  @override
  Stream<ImPresence> watchPresence(String userBareJid) {
    return _presenceController.stream.where((p) => p.from == userBareJid);
  }

  @override
  Stream<ImPresence> watchAllPresences() {
    return _presenceController.stream;
  }

  @override
  Future<ImPresence?> getPresence(String userBareJid) async {
    actionLog.add('getPresence($userBareJid)');
    return _presences[userBareJid];
  }

  @override
  Future<Map<String, ImPresence>> getPresences(List<String> jids) async {
    actionLog.add('getPresences(${jids.length} jids)');
    final result = <String, ImPresence>{};
    for (final jid in jids) {
      if (_presences.containsKey(jid)) {
        result[jid] = _presences[jid]!;
      }
    }
    return result;
  }

  @override
  Future<List<String>> getOnlineUsers() async {
    actionLog.add('getOnlineUsers()');
    return List.from(_onlineUsers);
  }

  @override
  Future<List<ImPresence>> getPendingSubscriptionRequests() async {
    return [];
  }

  @override
  Stream<ImPresence> watchSubscriptionRequests() {
    return _subscriptionRequestController.stream;
  }

  void _emitPresence(ImPresence presence) {
    if (!_presenceController.isClosed) {
      _presenceController.add(presence);
    }
  }
}

/// 创建测试联系人
ContactInfo _createContact({
  required String jid,
  required String nickname,
  int uid = 1,
  UserRole role = UserRole.student,
  String? className,
}) {
  return ContactInfo(
    userBareJid: jid,
    nickname: nickname,
    uid: uid,
    role: role,
    className: className,
    avatar: 'https://example.com/avatar/$uid.jpg',
  );
}

void main() {
  group('User Flow Integration Tests', () {
    late IntegrationContactRepository contactRepository;
    late IntegrationPresenceRepository presenceRepository;
    late GetUserProfileUseCase getUserProfileUseCase;
    late GetUserPresenceUseCase getUserPresenceUseCase;
    late SearchUsersUseCase searchUsersUseCase;
    late GetOnlineUsersUseCase getOnlineUsersUseCase;
    late WatchUserPresenceUseCase watchUserPresenceUseCase;

    setUp(() {
      contactRepository = IntegrationContactRepository();
      presenceRepository = IntegrationPresenceRepository();

      // 创建所有 UseCase
      getUserProfileUseCase = GetUserProfileUseCase(contactRepository);
      getUserPresenceUseCase = GetUserPresenceUseCase(presenceRepository);
      searchUsersUseCase = SearchUsersUseCase(contactRepository);
      getOnlineUsersUseCase = GetOnlineUsersUseCase(presenceRepository);
      watchUserPresenceUseCase = WatchUserPresenceUseCase(presenceRepository);

      // 添加测试数据
      contactRepository.addContacts([
        _createContact(jid: 'alice@example.com', nickname: 'Alice', uid: 1),
        _createContact(jid: 'bob@example.com', nickname: 'Bob', uid: 2),
        _createContact(
          jid: 'charlie@example.com',
          nickname: 'Charlie',
          uid: 3,
          role: UserRole.teacher,
        ),
        _createContact(
          jid: 'david@example.com',
          nickname: 'David',
          uid: 4,
          className: 'Class A',
        ),
      ]);

      // 设置在线状态
      presenceRepository.setUserOnline('alice@example.com');
      presenceRepository.setUserOnline('bob@example.com', show: 'dnd', status: '忙碌中');
      presenceRepository.setUserOffline('charlie@example.com');
    });

    tearDown(() {
      contactRepository.dispose();
      presenceRepository.dispose();
    });

    group('User Profile Flow', () {
      test('get single user profile from cache', () async {
        final result = await getUserProfileUseCase.execute(
          GetUserProfileParams.single(userBareJid: 'alice@example.com'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((contacts) {
          expect(contacts.length, 1);
          expect(contacts[0].nickname, 'Alice');
          expect(contacts[0].userBareJid, 'alice@example.com');
        });

        // 验证只查询了缓存，没有调用API
        expect(contactRepository.apiCallCount, 0);
      });

      test('get multiple user profiles', () async {
        final result = await getUserProfileUseCase.execute(
          GetUserProfileParams.batch(
            userBareJids: ['alice@example.com', 'bob@example.com', 'charlie@example.com'],
          ),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((contacts) {
          expect(contacts.length, 3);
        });
      });

      test('force refresh triggers API call', () async {
        final result = await getUserProfileUseCase.execute(
          GetUserProfileParams.single(
            userBareJid: 'alice@example.com',
            requesterUid: 100,
            forceRefresh: true,
          ),
        );

        expect(result.isSuccess, isTrue);
        expect(contactRepository.apiCallCount, 1);
      });

      test('missing user returns empty result', () async {
        final result = await getUserProfileUseCase.execute(
          GetUserProfileParams.single(userBareJid: 'unknown@example.com'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((contacts) {
          expect(contacts, isEmpty);
        });
      });
    });

    group('User Presence Flow', () {
      test('get single user presence', () async {
        final result = await getUserPresenceUseCase.execute(
          GetUserPresenceParams.single(userBareJid: 'alice@example.com'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((presences) {
          expect(presences.length, 1);
          expect(presences['alice@example.com']?.isOnline, isTrue);
        });
      });

      test('get multiple user presences', () async {
        final result = await getUserPresenceUseCase.execute(
          GetUserPresenceParams.batch(
            userBareJids: ['alice@example.com', 'bob@example.com', 'charlie@example.com'],
          ),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((presences) {
          expect(presences.length, 3);
          expect(presences['alice@example.com']?.isOnline, isTrue);
          expect(presences['bob@example.com']?.isOnline, isTrue);
          expect(presences['charlie@example.com']?.isOnline, isFalse);
        });
      });

      test('presence status mapping', () async {
        final result = await getUserPresenceUseCase.execute(
          GetUserPresenceParams.single(userBareJid: 'bob@example.com'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((presences) {
          final info = presences['bob@example.com']!;
          expect(info.status, PresenceStatus.dnd);
          expect(info.statusText, '忙碌中');
        });
      });

      test('get online users list', () async {
        final result = await getOnlineUsersUseCase.execute(NoParams());

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          expect(users.length, 2);
          expect(users, contains('alice@example.com'));
          expect(users, contains('bob@example.com'));
          expect(users, isNot(contains('charlie@example.com')));
        });
      });
    });

    group('Search Flow', () {
      test('search by name', () async {
        final result = await searchUsersUseCase.execute(
          SearchUsersParams.local(keyword: 'Alice'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          expect(users.length, 1);
          expect(users[0].nickname, 'Alice');
        });
      });

      test('search with partial match', () async {
        final result = await searchUsersUseCase.execute(
          SearchUsersParams.local(keyword: 'a'), // All match via @example.com
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          // All 4 users match because JID contains '@example.com' (has 'a')
          expect(users.length, 4);
        });
      });

      test('search with limit', () async {
        final result = await searchUsersUseCase.execute(
          SearchUsersParams.local(keyword: 'a', limit: 2),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          expect(users.length, 2);
        });
      });

      test('search with role filter', () async {
        // Search with keyword that matches multiple users, then filter by role
        final result = await searchUsersUseCase.execute(
          SearchUsersParams.local(keyword: 'example', roleFilter: 'teacher'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          // Only Charlie is a teacher
          expect(users.length, 1);
          expect(users[0].nickname, 'Charlie');
        });
      });

      test('empty keyword returns empty result', () async {
        final result = await searchUsersUseCase.execute(
          const SearchUsersParams(keyword: ''),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          expect(users, isEmpty);
        });
      });

      test('no match returns empty result', () async {
        final result = await searchUsersUseCase.execute(
          SearchUsersParams.local(keyword: 'xyz'),
        );

        expect(result.isSuccess, isTrue);
        result.onSuccess((users) {
          expect(users, isEmpty);
        });
      });
    });

    group('Watch Presence Flow', () {
      test('watch returns stream for user', () async {
        final stream = watchUserPresenceUseCase.watch('alice@example.com');
        expect(stream, isA<Stream<ImPresence>>());
      });

      test('watch all returns stream for all users', () async {
        final stream = watchUserPresenceUseCase.watchAll();
        expect(stream, isA<Stream<ImPresence>>());
      });

      test('stream emits on presence change', () async {
        final updates = <ImPresence>[];
        final subscription = watchUserPresenceUseCase.watchAll().listen((p) {
          updates.add(p);
        });

        // 模拟状态变化
        presenceRepository.setUserOffline('alice@example.com');
        await Future.delayed(const Duration(milliseconds: 10));

        expect(updates.isNotEmpty, isTrue);
        expect(updates.last.from, 'alice@example.com');
        expect(updates.last.isOnline, isFalse);

        await subscription.cancel();
      });
    });

    group('Combined Flow', () {
      test('get user profile with presence', () async {
        // 1. 获取用户资料
        final profileResult = await getUserProfileUseCase.execute(
          GetUserProfileParams.single(userBareJid: 'alice@example.com'),
        );

        expect(profileResult.isSuccess, isTrue);
        ContactInfo? profile;
        profileResult.onSuccess((contacts) {
          profile = contacts.first;
        });

        // 2. 获取在线状态
        final presenceResult = await getUserPresenceUseCase.execute(
          GetUserPresenceParams.single(userBareJid: 'alice@example.com'),
        );

        expect(presenceResult.isSuccess, isTrue);
        presenceResult.onSuccess((presences) {
          final presence = presences['alice@example.com'];
          expect(presence?.isOnline, isTrue);
        });

        // 3. 验证完整信息
        expect(profile?.nickname, 'Alice');
      });

      test('search and check online status', () async {
        // 1. 搜索用户
        final searchResult = await searchUsersUseCase.execute(
          SearchUsersParams.local(keyword: 'a'),
        );

        List<ContactInfo> searchResults = [];
        searchResult.onSuccess((users) {
          searchResults = users;
        });

        // 2. 批量获取在线状态
        final jids = searchResults.map((c) => c.userBareJid).toList();
        final presenceResult = await getUserPresenceUseCase.execute(
          GetUserPresenceParams.batch(userBareJids: jids),
        );

        expect(presenceResult.isSuccess, isTrue);
        presenceResult.onSuccess((presences) {
          // 验证每个搜索结果都有对应的在线状态
          for (final contact in searchResults) {
            final presence = presences[contact.userBareJid];
            expect(presence, isNotNull);
          }
        });
      });

      test('concurrent profile and presence queries', () async {
        // 并发查询
        final results = await Future.wait([
          getUserProfileUseCase.execute(
            GetUserProfileParams.batch(
              userBareJids: ['alice@example.com', 'bob@example.com'],
            ),
          ),
          getUserPresenceUseCase.execute(
            GetUserPresenceParams.batch(
              userBareJids: ['alice@example.com', 'bob@example.com'],
            ),
          ),
          getOnlineUsersUseCase.execute(NoParams()),
        ]);

        expect(results[0].isSuccess, isTrue);
        expect(results[1].isSuccess, isTrue);
        expect(results[2].isSuccess, isTrue);
      });
    });
  });
}
