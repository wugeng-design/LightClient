/// 通知流程集成测试
///
/// Phase 7: 测试覆盖 - 集成测试
///
/// 测试场景：
/// - 消息接收 → 未读数递增 → 显示通知
/// - 进入会话 → 未读数重置 → 清除通知
/// - 免打扰设置 → 消息接收 → 不显示通知
/// - 多会话并发更新
import 'dart:async';

import 'package:arise_edx/features/im_v2/domain/entities/conversation.dart';
import 'package:arise_edx/features/im_v2/domain/repositories/conversation_repository.dart';
import 'package:arise_edx/features/im_v2/domain/usecases/notification/notification_usecases.dart';
import 'package:flutter_test/flutter_test.dart';

/// 集成测试用 ConversationRepository 实现
///
/// 模拟完整的会话数据管理，包括状态变化通知
class IntegrationConversationRepository implements ConversationRepository {
  // 会话数据存储
  final Map<String, _ConversationData> _conversations = {};
  final _conversationsController = StreamController<List<Conversation>>.broadcast();

  // 调用记录
  final List<String> actionLog = [];

  void reset() {
    _conversations.clear();
    actionLog.clear();
  }

  void dispose() {
    _conversationsController.close();
  }

  /// 添加测试会话
  void addConversation(String jid, {int unreadCount = 0, bool isMuted = false}) {
    _conversations[jid] = _ConversationData(
      jid: jid,
      unreadCount: unreadCount,
      isMuted: isMuted,
      lastMessage: 'Hello',
      lastMessageTime: DateTime.now(),
    );
    _emitConversations();
  }

  /// 获取未读数
  int getUnreadCount(String jid) => _conversations[jid]?.unreadCount ?? 0;

  /// 获取静音状态
  bool isMuted(String jid) => _conversations[jid]?.isMuted ?? false;

  /// 获取全局未读总数
  int getTotalUnreadCount() {
    return _conversations.values
        .where((c) => !c.isMuted)
        .fold(0, (sum, c) => sum + c.unreadCount);
  }

  @override
  Future<void> incrementUnreadCount(String conversationBareJid) async {
    actionLog.add('incrementUnreadCount($conversationBareJid)');

    final data = _conversations[conversationBareJid];
    if (data != null) {
      _conversations[conversationBareJid] = data.copyWith(
        unreadCount: data.unreadCount + 1,
      );
      _emitConversations();
    }
  }

  @override
  Future<void> resetUnreadCount(String conversationBareJid) async {
    actionLog.add('resetUnreadCount($conversationBareJid)');

    final data = _conversations[conversationBareJid];
    if (data != null) {
      _conversations[conversationBareJid] = data.copyWith(
        unreadCount: 0,
      );
      _emitConversations();
    }
  }

  @override
  Future<void> setMuted(String conversationBareJid, bool isMuted) async {
    actionLog.add('setMuted($conversationBareJid, $isMuted)');

    final data = _conversations[conversationBareJid];
    if (data != null) {
      _conversations[conversationBareJid] = data.copyWith(
        isMuted: isMuted,
      );
      _emitConversations();
    }
  }

  @override
  Stream<List<Conversation>> watchConversations() {
    return _conversationsController.stream;
  }

  @override
  Future<List<Conversation>> getAllConversations() async {
    return _conversations.values.map(_toConversation).toList();
  }

  @override
  Future<Conversation?> getConversationByJid(String jid) async {
    final data = _conversations[jid];
    return data != null ? _toConversation(data) : null;
  }

  @override
  Future<void> togglePin(String jid) async {
    actionLog.add('togglePin($jid)');
  }

  @override
  Future<void> deleteConversation(String jid) async {
    actionLog.add('deleteConversation($jid)');
    _conversations.remove(jid);
    _emitConversations();
  }

  @override
  Future<void> updateLastMessage({
    required String conversationBareJid,
    required String lastMessageBody,
    required int lastMessageTimestamp,
    bool force = false,
  }) async {
    actionLog.add('updateLastMessage($conversationBareJid)');

    final data = _conversations[conversationBareJid];
    if (data != null) {
      _conversations[conversationBareJid] = data.copyWith(
        lastMessage: lastMessageBody,
        lastMessageTime: DateTime.fromMillisecondsSinceEpoch(lastMessageTimestamp),
      );
      _emitConversations();
    }
  }

  @override
  Future<void> saveDraft(String jid, String? draft) async {
    actionLog.add('saveDraft($jid, $draft)');
  }

  @override
  Future<String?> getDraft(String jid) async {
    return null;
  }

  @override
  Future<void> clearDraft(String conversationBareJid) async {
    actionLog.add('clearDraft($conversationBareJid)');
  }

  void _emitConversations() {
    if (!_conversationsController.isClosed) {
      _conversationsController.add(
        _conversations.values.map(_toConversation).toList(),
      );
    }
  }

  Conversation _toConversation(_ConversationData data) {
    return Conversation(
      id: data.jid,
      isGroup: data.jid.contains('@conference.'),
      name: data.jid.split('@').first,
      unreadCount: data.unreadCount,
      isMuted: data.isMuted,
      lastMessage: data.lastMessage,
      lastMessageTime: data.lastMessageTime,
    );
  }
}

class _ConversationData {
  final String jid;
  final int unreadCount;
  final bool isMuted;
  final String lastMessage;
  final DateTime lastMessageTime;

  _ConversationData({
    required this.jid,
    required this.unreadCount,
    required this.isMuted,
    required this.lastMessage,
    required this.lastMessageTime,
  });

  _ConversationData copyWith({
    int? unreadCount,
    bool? isMuted,
    String? lastMessage,
    DateTime? lastMessageTime,
  }) {
    return _ConversationData(
      jid: jid,
      unreadCount: unreadCount ?? this.unreadCount,
      isMuted: isMuted ?? this.isMuted,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageTime: lastMessageTime ?? this.lastMessageTime,
    );
  }
}

void main() {
  group('Notification Flow Integration Tests', () {
    late IntegrationConversationRepository repository;
    late UpdateBadgeCountUseCase updateBadgeUseCase;
    late ToggleNotificationSettingUseCase toggleMuteUseCase;
    late IncrementBadgeUseCase incrementBadgeUseCase;
    late ResetBadgeUseCase resetBadgeUseCase;
    late MuteNotificationUseCase muteUseCase;
    late UnmuteNotificationUseCase unmuteUseCase;

    setUp(() {
      repository = IntegrationConversationRepository();

      // 创建所有 UseCase
      updateBadgeUseCase = UpdateBadgeCountUseCase(repository);
      toggleMuteUseCase = ToggleNotificationSettingUseCase(repository);
      incrementBadgeUseCase = IncrementBadgeUseCase(repository);
      resetBadgeUseCase = ResetBadgeUseCase(repository);
      muteUseCase = MuteNotificationUseCase(repository);
      unmuteUseCase = UnmuteNotificationUseCase(repository);

      // 添加测试会话
      repository.addConversation('alice@example.com');
      repository.addConversation('bob@example.com');
      repository.addConversation('group@conference.example.com');
    });

    tearDown(() {
      repository.dispose();
    });

    group('Message Receive Flow', () {
      test('new message increments unread count', () async {
        expect(repository.getUnreadCount('alice@example.com'), 0);

        // 收到新消息
        await incrementBadgeUseCase.execute('alice@example.com');

        expect(repository.getUnreadCount('alice@example.com'), 1);
        expect(repository.actionLog, contains('incrementUnreadCount(alice@example.com)'));
      });

      test('multiple messages accumulate unread count', () async {
        // 收到多条消息
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');

        expect(repository.getUnreadCount('alice@example.com'), 3);
      });

      test('messages from different users tracked separately', () async {
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('bob@example.com');

        expect(repository.getUnreadCount('alice@example.com'), 2);
        expect(repository.getUnreadCount('bob@example.com'), 1);
        expect(repository.getTotalUnreadCount(), 3);
      });
    });

    group('Enter Conversation Flow', () {
      test('entering conversation resets unread count', () async {
        // 先积累一些未读消息
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        expect(repository.getUnreadCount('alice@example.com'), 2);

        // 进入会话
        await resetBadgeUseCase.execute('alice@example.com');

        expect(repository.getUnreadCount('alice@example.com'), 0);
        expect(repository.actionLog, contains('resetUnreadCount(alice@example.com)'));
      });

      test('reset does not affect other conversations', () async {
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('bob@example.com');

        await resetBadgeUseCase.execute('alice@example.com');

        expect(repository.getUnreadCount('alice@example.com'), 0);
        expect(repository.getUnreadCount('bob@example.com'), 1);
      });
    });

    group('Mute Flow', () {
      test('mute conversation updates status', () async {
        expect(repository.isMuted('alice@example.com'), isFalse);

        await muteUseCase.execute('alice@example.com');

        expect(repository.isMuted('alice@example.com'), isTrue);
        expect(repository.actionLog, contains('setMuted(alice@example.com, true)'));
      });

      test('unmute conversation updates status', () async {
        await muteUseCase.execute('alice@example.com');
        expect(repository.isMuted('alice@example.com'), isTrue);

        await unmuteUseCase.execute('alice@example.com');

        expect(repository.isMuted('alice@example.com'), isFalse);
        expect(repository.actionLog, contains('setMuted(alice@example.com, false)'));
      });

      test('muted conversations excluded from total unread count', () async {
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('bob@example.com');
        expect(repository.getTotalUnreadCount(), 2);

        // 静音 alice
        await muteUseCase.execute('alice@example.com');

        // 总未读数不包含静音会话
        expect(repository.getTotalUnreadCount(), 1);
      });

      test('toggle mute using params', () async {
        // 使用 params 静音
        await toggleMuteUseCase.execute(
          NotificationSettingParams.mute(conversationBareJid: 'alice@example.com'),
        );
        expect(repository.isMuted('alice@example.com'), isTrue);

        // 使用 params 取消静音
        await toggleMuteUseCase.execute(
          NotificationSettingParams.unmute(conversationBareJid: 'alice@example.com'),
        );
        expect(repository.isMuted('alice@example.com'), isFalse);
      });
    });

    group('UpdateBadgeCount Operations', () {
      test('increment operation', () async {
        final result = await updateBadgeUseCase.execute(
          UpdateBadgeParams.increment(conversationBareJid: 'alice@example.com'),
        );

        expect(result.isSuccess, isTrue);
        expect(repository.getUnreadCount('alice@example.com'), 1);
      });

      test('reset operation', () async {
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');

        final result = await updateBadgeUseCase.execute(
          UpdateBadgeParams.reset(conversationBareJid: 'alice@example.com'),
        );

        expect(result.isSuccess, isTrue);
        expect(repository.getUnreadCount('alice@example.com'), 0);
      });

      test('set operation with specific count', () async {
        final result = await updateBadgeUseCase.execute(
          UpdateBadgeParams.set(
            conversationBareJid: 'alice@example.com',
            count: 5,
          ),
        );

        expect(result.isSuccess, isTrue);
        expect(repository.getUnreadCount('alice@example.com'), 5);
      });

      test('set operation with count 0 resets', () async {
        await incrementBadgeUseCase.execute('alice@example.com');

        final result = await updateBadgeUseCase.execute(
          UpdateBadgeParams.set(
            conversationBareJid: 'alice@example.com',
            count: 0,
          ),
        );

        expect(result.isSuccess, isTrue);
        expect(repository.getUnreadCount('alice@example.com'), 0);
      });
    });

    group('Concurrent Updates', () {
      test('multiple conversations updated concurrently', () async {
        // 并发更新多个会话
        await Future.wait([
          incrementBadgeUseCase.execute('alice@example.com'),
          incrementBadgeUseCase.execute('bob@example.com'),
          incrementBadgeUseCase.execute('group@conference.example.com'),
        ]);

        expect(repository.getUnreadCount('alice@example.com'), 1);
        expect(repository.getUnreadCount('bob@example.com'), 1);
        expect(repository.getUnreadCount('group@conference.example.com'), 1);
        expect(repository.getTotalUnreadCount(), 3);
      });

      test('mixed operations on same conversation', () async {
        // 快速连续的混合操作
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        await muteUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        await resetBadgeUseCase.execute('alice@example.com');

        expect(repository.getUnreadCount('alice@example.com'), 0);
        expect(repository.isMuted('alice@example.com'), isTrue);
      });
    });

    group('Stream Updates', () {
      test('conversation stream emits on unread change', () async {
        final updates = <List<Conversation>>[];
        final subscription = repository.watchConversations().listen((convs) {
          updates.add(convs);
        });

        await incrementBadgeUseCase.execute('alice@example.com');
        await Future.delayed(const Duration(milliseconds: 10));

        expect(updates.isNotEmpty, isTrue);

        await subscription.cancel();
      });

      test('conversation stream emits on mute change', () async {
        final updates = <List<Conversation>>[];
        final subscription = repository.watchConversations().listen((convs) {
          updates.add(convs);
        });

        await muteUseCase.execute('alice@example.com');
        await Future.delayed(const Duration(milliseconds: 10));

        expect(updates.isNotEmpty, isTrue);
        final lastUpdate = updates.last;
        final alice = lastUpdate.firstWhere((c) => c.id == 'alice@example.com');
        expect(alice.isMuted, isTrue);

        await subscription.cancel();
      });
    });

    group('Complete Notification Workflow', () {
      test('full flow: messages -> enter -> exit -> new messages', () async {
        // 1. 收到消息
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        expect(repository.getUnreadCount('alice@example.com'), 2);

        // 2. 进入会话（清除未读）
        await resetBadgeUseCase.execute('alice@example.com');
        expect(repository.getUnreadCount('alice@example.com'), 0);

        // 3. 退出后收到新消息
        await incrementBadgeUseCase.execute('alice@example.com');
        expect(repository.getUnreadCount('alice@example.com'), 1);

        // 4. 验证完整操作日志
        expect(repository.actionLog.length, 4);
      });

      test('muted conversation flow', () async {
        // 1. 静音会话
        await muteUseCase.execute('alice@example.com');
        expect(repository.isMuted('alice@example.com'), isTrue);

        // 2. 收到消息（未读数增加，但不计入总数）
        await incrementBadgeUseCase.execute('alice@example.com');
        await incrementBadgeUseCase.execute('alice@example.com');
        expect(repository.getUnreadCount('alice@example.com'), 2);
        expect(repository.getTotalUnreadCount(), 0); // 静音不计入

        // 3. 取消静音
        await unmuteUseCase.execute('alice@example.com');

        // 4. 未读数现在计入总数
        expect(repository.getTotalUnreadCount(), 2);
      });
    });
  });
}
