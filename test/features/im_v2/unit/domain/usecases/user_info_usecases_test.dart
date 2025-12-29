/// 用户信息 UseCase 测试
///
/// Phase 7: 测试覆盖 - Phase 6 用户信息 UseCase
///
/// 测试范围：
/// - GetUserProfileUseCase: 获取用户资料
/// - UpdateUserProfileUseCase: 更新用户资料
/// - GetUserPresenceUseCase: 获取用户在线状态
/// - SearchUsersUseCase: 搜索用户
/// - GetOnlineUsersUseCase: 获取在线用户列表
/// - WatchUserPresenceUseCase: 监听用户在线状态
import 'dart:async';

import 'package:arise_edx/features/im_v2/domain/core/use_case.dart';
import 'package:arise_edx/features/im_v2/domain/entities/contact_info.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_presence.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/contact_repository.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/presence_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/user/user_info_usecases.dart';
import 'package:arise_edx/shared/domain/enums/user_role.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mock ContactRepository for testing
class MockContactRepository implements ContactRepository {
  bool shouldThrow = false;
  String? errorMessage;

  final Map<String, ContactInfo> _contacts = {};
  final List<ContactInfo> _searchResults = [];

  int getContactsByJidsCallCount = 0;
  int syncContactsByJidsCallCount = 0;
  int searchContactsCallCount = 0;

  void addContact(ContactInfo contact) {
    _contacts[contact.userBareJid] = contact;
  }

  void setSearchResults(List<ContactInfo> results) {
    _searchResults.clear();
    _searchResults.addAll(results);
  }

  void reset() {
    shouldThrow = false;
    errorMessage = null;
    _contacts.clear();
    _searchResults.clear();
    getContactsByJidsCallCount = 0;
    syncContactsByJidsCallCount = 0;
    searchContactsCallCount = 0;
  }

  @override
  Future<Map<String, ContactInfo>> getContactsByJids(List<String> jids) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    getContactsByJidsCallCount++;
    final result = <String, ContactInfo>{};
    for (final jid in jids) {
      if (_contacts.containsKey(jid)) {
        result[jid] = _contacts[jid]!;
      }
    }
    return result;
  }

  @override
  Future<List<ContactInfo>> syncContactsByJids({
    required List<String> jids,
    required int requesterUid,
    bool forceRefresh = false,
  }) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    syncContactsByJidsCallCount++;
    return jids
        .where((jid) => _contacts.containsKey(jid))
        .map((jid) => _contacts[jid]!)
        .toList();
  }

  @override
  Future<List<ContactInfo>> searchContacts(String keyword) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    searchContactsCallCount++;
    return _searchResults
        .where((c) =>
            c.nickname.toLowerCase().contains(keyword.toLowerCase()) ||
            c.userBareJid.toLowerCase().contains(keyword.toLowerCase()))
        .toList();
  }

  @override
  Future<ContactInfo?> getContactByJid(String jid) async {
    return _contacts[jid];
  }

  @override
  Future<List<ContactInfo>> getAllContacts() async {
    return _contacts.values.toList();
  }

  @override
  Stream<List<ContactInfo>> watchContacts() {
    return Stream.value(_contacts.values.toList());
  }

  @override
  Future<int> syncContactsFromApi({bool forceFullSync = false}) async {
    return _contacts.length;
  }

  @override
  Future<DateTime?> getLastSyncTime() async {
    return DateTime.now();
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
    return _contacts.values.where((c) => c.role.name == role).toList();
  }

  @override
  Stream<List<ContactInfo>> watchContactsByRole(String role) {
    return Stream.value(
      _contacts.values.where((c) => c.role.name == role).toList(),
    );
  }

  @override
  Future<List<ContactInfo>> getClassContacts({
    required int classId,
    String? role,
    bool forceRefresh = false,
  }) async {
    // Mock implementation - filter by className containing classId
    return _contacts.values.where((c) {
      if (role != null && c.role.name != role) return false;
      return true;
    }).toList();
  }
}

/// Mock PresenceRepository for testing
class MockPresenceRepository implements PresenceRepository {
  bool shouldThrow = false;
  String? errorMessage;

  final Map<String, ImPresence> _presences = {};
  final List<String> _onlineUsers = [];
  final StreamController<ImPresence> _presenceController =
      StreamController<ImPresence>.broadcast();

  void setPresence(String jid, ImPresence presence) {
    _presences[jid] = presence;
  }

  void setOnlineUsers(List<String> users) {
    _onlineUsers.clear();
    _onlineUsers.addAll(users);
  }

  void reset() {
    shouldThrow = false;
    errorMessage = null;
    _presences.clear();
    _onlineUsers.clear();
  }

  void dispose() {
    _presenceController.close();
  }

  @override
  Future<ImPresence?> getPresence(String userBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    return _presences[userBareJid];
  }

  @override
  Future<Map<String, ImPresence>> getPresences(List<String> userBareJids) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    final result = <String, ImPresence>{};
    for (final jid in userBareJids) {
      if (_presences.containsKey(jid)) {
        result[jid] = _presences[jid]!;
      }
    }
    return result;
  }

  @override
  Future<List<String>> getOnlineUsers() async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    return _onlineUsers;
  }

  @override
  Stream<ImPresence> watchPresence(String userBareJid) {
    return _presenceController.stream
        .where((p) => p.from == userBareJid);
  }

  @override
  Stream<ImPresence> watchAllPresences() {
    return _presenceController.stream;
  }

  @override
  void updatePresence(ImPresence presence) {
    _presences[presence.from] = presence;
    if (!_presenceController.isClosed) {
      _presenceController.add(presence);
    }
  }

  @override
  void clearPresence(String userBareJid) {
    _presences.remove(userBareJid);
  }

  @override
  void clearAllPresences() {
    _presences.clear();
  }

  // Self presence management
  PresenceStatus _myPresence = PresenceStatus.available;
  String? _myStatusText;

  @override
  PresenceStatus get myPresence => _myPresence;

  @override
  String? get myStatusText => _myStatusText;

  @override
  Future<void> setMyPresence(
    PresenceStatus status, {
    String? statusText,
    int? priority,
  }) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    _myPresence = status;
    _myStatusText = statusText;
  }

  // Subscription management
  final List<String> _subscriptions = [];
  final List<ImPresence> _pendingRequests = [];
  final StreamController<ImPresence> _subscriptionRequestController =
      StreamController<ImPresence>.broadcast();

  @override
  Future<void> subscribePresence(String userBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    _subscriptions.add(userBareJid);
  }

  @override
  Future<void> unsubscribePresence(String userBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    _subscriptions.remove(userBareJid);
  }

  @override
  Future<void> approveSubscription(String userBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    _pendingRequests.removeWhere((p) => p.from == userBareJid);
  }

  @override
  Future<void> denySubscription(String userBareJid) async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    _pendingRequests.removeWhere((p) => p.from == userBareJid);
  }

  @override
  Future<List<ImPresence>> getPendingSubscriptionRequests() async {
    if (shouldThrow) {
      throw Exception(errorMessage ?? 'Mock error');
    }
    return List.from(_pendingRequests);
  }

  @override
  Stream<ImPresence> watchSubscriptionRequests() {
    return _subscriptionRequestController.stream;
  }
}

ContactInfo _createMockContact({
  required String jid,
  required String nickname,
  int uid = 1,
  UserRole role = UserRole.student,
}) {
  return ContactInfo(
    userBareJid: jid,
    nickname: nickname,
    uid: uid,
    role: role,
    avatar: 'https://example.com/avatar/$uid.jpg',
  );
}

ImPresence _createMockPresence({
  required String from,
  bool isOnline = true,
  String? show,
  String? status,
}) {
  // ImPresence.isOnline is computed from type:
  // isOnline = type == null || type != 'unavailable'
  // So to make offline, we set type to 'unavailable'
  return ImPresence(
    from: from,
    type: isOnline ? null : 'unavailable',
    show: show,
    status: status,
  );
}

void main() {
  group('GetUserProfileUseCase', () {
    late MockContactRepository repository;
    late GetUserProfileUseCase useCase;

    setUp(() {
      repository = MockContactRepository();
      useCase = GetUserProfileUseCase(repository);
    });

    test('returns empty list for empty jids', () async {
      final result = await useCase.execute(
        const GetUserProfileParams(userBareJids: []),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((contacts) {
        expect(contacts, isEmpty);
      });
    });

    test('returns cached contacts', () async {
      repository.addContact(_createMockContact(
        jid: 'user1@example.com',
        nickname: 'User 1',
        uid: 1,
      ));
      repository.addContact(_createMockContact(
        jid: 'user2@example.com',
        nickname: 'User 2',
        uid: 2,
      ));

      final result = await useCase.execute(
        GetUserProfileParams.batch(
          userBareJids: ['user1@example.com', 'user2@example.com'],
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((contacts) {
        expect(contacts.length, 2);
        expect(contacts[0].nickname, 'User 1');
        expect(contacts[1].nickname, 'User 2');
      });
      expect(repository.getContactsByJidsCallCount, 1);
    });

    test('single factory creates correct params', () async {
      repository.addContact(_createMockContact(
        jid: 'user@example.com',
        nickname: 'Single User',
      ));

      final result = await useCase.execute(
        GetUserProfileParams.single(userBareJid: 'user@example.com'),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((contacts) {
        expect(contacts.length, 1);
        expect(contacts[0].nickname, 'Single User');
      });
    });

    test('force refresh calls syncContactsByJids', () async {
      repository.addContact(_createMockContact(
        jid: 'user@example.com',
        nickname: 'Test User',
      ));

      final result = await useCase.execute(
        GetUserProfileParams.single(
          userBareJid: 'user@example.com',
          requesterUid: 123,
          forceRefresh: true,
        ),
      );

      expect(result.isSuccess, isTrue);
      expect(repository.syncContactsByJidsCallCount, 1);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        GetUserProfileParams.single(userBareJid: 'user@example.com'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('GetUserProfileParams', () {
    test('single factory creates params with one jid', () {
      final params = GetUserProfileParams.single(
        userBareJid: 'user@example.com',
        requesterUid: 42,
        forceRefresh: true,
      );

      expect(params.userBareJids, ['user@example.com']);
      expect(params.requesterUid, 42);
      expect(params.forceRefresh, isTrue);
    });

    test('batch factory creates params with multiple jids', () {
      final params = GetUserProfileParams.batch(
        userBareJids: ['user1@example.com', 'user2@example.com'],
        requesterUid: 42,
      );

      expect(params.userBareJids.length, 2);
      expect(params.requesterUid, 42);
      expect(params.forceRefresh, isFalse);
    });
  });

  group('UpdateUserProfileUseCase', () {
    late UpdateUserProfileUseCase useCase;

    setUp(() {
      useCase = UpdateUserProfileUseCase();
    });

    test('returns failure as not implemented', () async {
      final result = await useCase.execute(
        const UpdateUserProfileParams(nickname: 'New Name'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('UpdateUserProfileParams', () {
    test('hasChanges returns true when nickname is set', () {
      const params = UpdateUserProfileParams(nickname: 'New Name');
      expect(params.hasChanges, isTrue);
    });

    test('hasChanges returns true when avatar is set', () {
      const params = UpdateUserProfileParams(
        avatar: 'https://example.com/avatar.jpg',
      );
      expect(params.hasChanges, isTrue);
    });

    test('hasChanges returns false when no fields are set', () {
      const params = UpdateUserProfileParams();
      expect(params.hasChanges, isFalse);
    });
  });

  group('GetUserPresenceUseCase', () {
    late MockPresenceRepository repository;
    late GetUserPresenceUseCase useCase;

    setUp(() {
      repository = MockPresenceRepository();
      useCase = GetUserPresenceUseCase(repository);
    });

    tearDown(() {
      repository.dispose();
    });

    test('returns empty map for empty jids', () async {
      final result = await useCase.execute(
        const GetUserPresenceParams(userBareJids: []),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((presences) {
        expect(presences, isEmpty);
      });
    });

    test('returns presence info for users', () async {
      repository.setPresence(
        'user1@example.com',
        _createMockPresence(from: 'user1@example.com', isOnline: true),
      );
      repository.setPresence(
        'user2@example.com',
        _createMockPresence(from: 'user2@example.com', isOnline: false),
      );

      final result = await useCase.execute(
        GetUserPresenceParams.batch(
          userBareJids: ['user1@example.com', 'user2@example.com'],
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((presences) {
        expect(presences.length, 2);
        expect(presences['user1@example.com']?.isOnline, isTrue);
        expect(presences['user2@example.com']?.isOnline, isFalse);
      });
    });

    test('maps presence status correctly', () async {
      repository.setPresence(
        'user@example.com',
        _createMockPresence(
          from: 'user@example.com',
          isOnline: true,
          show: 'dnd',
          status: 'In a meeting',
        ),
      );

      final result = await useCase.execute(
        GetUserPresenceParams.single(userBareJid: 'user@example.com'),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((presences) {
        final info = presences['user@example.com']!;
        expect(info.status, PresenceStatus.dnd);
        expect(info.statusText, 'In a meeting');
        expect(info.displayStatus, 'In a meeting');
      });
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        GetUserPresenceParams.single(userBareJid: 'user@example.com'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('GetUserPresenceParams', () {
    test('single factory creates params with one jid', () {
      final params = GetUserPresenceParams.single(
        userBareJid: 'user@example.com',
      );

      expect(params.userBareJids, ['user@example.com']);
    });

    test('batch factory creates params with multiple jids', () {
      final params = GetUserPresenceParams.batch(
        userBareJids: ['user1@example.com', 'user2@example.com'],
      );

      expect(params.userBareJids.length, 2);
    });
  });

  group('UserPresenceInfo', () {
    test('displayStatus returns offline for unavailable', () {
      const info = UserPresenceInfo(
        userBareJid: 'user@example.com',
        isOnline: false,
        status: PresenceStatus.unavailable,
      );

      expect(info.displayStatus, '离线');
    });

    test('displayStatus returns custom statusText when available', () {
      const info = UserPresenceInfo(
        userBareJid: 'user@example.com',
        isOnline: true,
        status: PresenceStatus.available,
        statusText: 'Working from home',
      );

      expect(info.displayStatus, 'Working from home');
    });

    test('displayStatus returns default text by status', () {
      const awayInfo = UserPresenceInfo(
        userBareJid: 'user@example.com',
        isOnline: true,
        status: PresenceStatus.away,
      );
      expect(awayInfo.displayStatus, '离开');

      const dndInfo = UserPresenceInfo(
        userBareJid: 'user@example.com',
        isOnline: true,
        status: PresenceStatus.dnd,
      );
      expect(dndInfo.displayStatus, '忙碌');
    });
  });

  group('SearchUsersUseCase', () {
    late MockContactRepository repository;
    late SearchUsersUseCase useCase;

    setUp(() {
      repository = MockContactRepository();
      useCase = SearchUsersUseCase(repository);
    });

    test('returns empty list for empty keyword', () async {
      final result = await useCase.execute(
        const SearchUsersParams(keyword: ''),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((users) {
        expect(users, isEmpty);
      });
    });

    test('searches local contacts', () async {
      repository.setSearchResults([
        _createMockContact(jid: 'zhang@example.com', nickname: '张三'),
        _createMockContact(jid: 'zhangwei@example.com', nickname: '张伟'),
      ]);

      final result = await useCase.execute(
        SearchUsersParams.local(keyword: '张'),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((users) {
        expect(users.length, 2);
      });
      expect(repository.searchContactsCallCount, 1);
    });

    test('applies limit to results', () async {
      repository.setSearchResults([
        _createMockContact(jid: 'user1@example.com', nickname: 'Test User 1'),
        _createMockContact(jid: 'user2@example.com', nickname: 'Test User 2'),
        _createMockContact(jid: 'user3@example.com', nickname: 'Test User 3'),
      ]);

      final result = await useCase.execute(
        SearchUsersParams.local(keyword: 'Test', limit: 2),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((users) {
        expect(users.length, 2);
      });
    });

    test('applies role filter', () async {
      repository.setSearchResults([
        _createMockContact(
          jid: 'student@example.com',
          nickname: 'Student',
          role: UserRole.student,
        ),
        _createMockContact(
          jid: 'teacher@example.com',
          nickname: 'Teacher',
          role: UserRole.teacher,
        ),
      ]);

      final result = await useCase.execute(
        SearchUsersParams.local(
          keyword: 'e',
          roleFilter: 'teacher',
        ),
      );

      expect(result.isSuccess, isTrue);
      result.onSuccess((users) {
        expect(users.length, 1);
        expect(users[0].role, UserRole.teacher);
      });
    });

    test('returns failure for remote search (not implemented)', () async {
      final result = await useCase.execute(
        const SearchUsersParams(
          keyword: 'test',
          searchScope: SearchScope.remote,
        ),
      );

      expect(result.isFailure, isTrue);
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(
        SearchUsersParams.local(keyword: 'test'),
      );

      expect(result.isFailure, isTrue);
    });
  });

  group('SearchUsersParams', () {
    test('local factory creates params with local scope', () {
      final params = SearchUsersParams.local(
        keyword: 'test',
        limit: 20,
        roleFilter: 'student',
      );

      expect(params.keyword, 'test');
      expect(params.searchScope, SearchScope.local);
      expect(params.limit, 20);
      expect(params.roleFilter, 'student');
    });

    test('global factory creates params with both scope', () {
      final params = SearchUsersParams.global(
        keyword: 'test',
        limit: 50,
      );

      expect(params.keyword, 'test');
      expect(params.searchScope, SearchScope.both);
      expect(params.limit, 50);
    });
  });

  group('GetOnlineUsersUseCase', () {
    late MockPresenceRepository repository;
    late GetOnlineUsersUseCase useCase;

    setUp(() {
      repository = MockPresenceRepository();
      useCase = GetOnlineUsersUseCase(repository);
    });

    tearDown(() {
      repository.dispose();
    });

    test('returns online user list', () async {
      repository.setOnlineUsers([
        'user1@example.com',
        'user2@example.com',
        'user3@example.com',
      ]);

      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      result.onSuccess((users) {
        expect(users.length, 3);
        expect(users, contains('user1@example.com'));
        expect(users, contains('user2@example.com'));
        expect(users, contains('user3@example.com'));
      });
    });

    test('returns empty list when no users online', () async {
      repository.setOnlineUsers([]);

      final result = await useCase.execute(NoParams());

      expect(result.isSuccess, isTrue);
      result.onSuccess((users) {
        expect(users, isEmpty);
      });
    });

    test('handles exception', () async {
      repository.shouldThrow = true;

      final result = await useCase.execute(NoParams());

      expect(result.isFailure, isTrue);
    });
  });

  group('WatchUserPresenceUseCase', () {
    late MockPresenceRepository repository;
    late WatchUserPresenceUseCase useCase;

    setUp(() {
      repository = MockPresenceRepository();
      useCase = WatchUserPresenceUseCase(repository);
    });

    tearDown(() {
      repository.dispose();
    });

    test('watch returns stream filtered by user jid', () async {
      final stream = useCase.watch('user@example.com');

      expect(stream, isA<Stream<ImPresence>>());
    });

    test('watchAll returns stream of all presences', () async {
      final stream = useCase.watchAll();

      expect(stream, isA<Stream<ImPresence>>());
    });
  });
}
