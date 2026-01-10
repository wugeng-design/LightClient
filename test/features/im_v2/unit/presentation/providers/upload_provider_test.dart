/// UploadProvider 测试
///
/// Phase 7.3: Provider 层状态管理测试
///
/// 测试范围：
/// - UploadTasksNotifier 上传任务状态管理
/// - 上传任务创建
/// - 上传进度更新
/// - 上传成功/失败处理
/// - 重试上传
import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/upload_tasks_dao.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart';

// ===========================================================================
// Fake UploadTasksDao for testing
// ===========================================================================

/// Fake UploadTasksDao for testing UploadTasksNotifier
///
/// Uses noSuchMethod to handle DatabaseAccessor infrastructure
/// Only implements methods used by UploadTasksNotifier
class FakeUploadTasksDao implements UploadTasksDao {
  final Map<String, UploadTask> _tasks = {};
  final List<String> actionLog = [];

  void reset() {
    _tasks.clear();
    actionLog.clear();
  }

  /// Pre-populate with pending tasks for testing loadPendingTasks
  void setupPendingTasks(List<UploadTask> tasks) {
    for (final task in tasks) {
      _tasks[task.messageId] = task;
    }
  }

  @override
  Future<List<UploadTask>> getPendingTasks() async {
    actionLog.add('getPendingTasks');
    return _tasks.values
        .where((t) =>
            t.status == UploadTaskStatus.pending.name ||
            t.status == UploadTaskStatus.processing.name ||
            t.status == UploadTaskStatus.uploading.name ||
            t.status == UploadTaskStatus.failed.name)
        .toList();
  }

  @override
  Future<void> insert(UploadTasksCompanion companion) async {
    actionLog.add('insert:${companion.messageId.value}');
    final task = UploadTask(
      messageId: companion.messageId.value,
      conversationBareJid: companion.conversationBareJid.value,
      localFilePath: companion.localFilePath.value,
      contentType: companion.contentType.value,
      totalBytes: companion.totalBytes.value,
      status: UploadTaskStatus.pending.name,
      progress: 0.0,
      errorMessage: null,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      uploadedBytes: 0,
      uploadSessionId: null,
    );
    _tasks[task.messageId] = task;
  }

  @override
  Future<int> updateStatus(
    String messageId,
    UploadTaskStatus status, {
    String? errorMessage,
  }) async {
    actionLog.add('updateStatus:$messageId:${status.name}');
    final existing = _tasks[messageId];
    if (existing != null) {
      _tasks[messageId] = existing.copyWith(
        status: status.name,
        errorMessage: Value(errorMessage),
        updatedAt: DateTime.now(),
      );
      return 1;
    }
    return 0;
  }

  @override
  Future<int> updateProgress(String messageId, double progress) async {
    actionLog.add('updateProgress:$messageId:$progress');
    final existing = _tasks[messageId];
    if (existing != null) {
      _tasks[messageId] = existing.copyWith(
        progress: progress,
        updatedAt: DateTime.now(),
      );
      return 1;
    }
    return 0;
  }

  @override
  Future<int> deleteByMessageId(String messageId) async {
    actionLog.add('deleteByMessageId:$messageId');
    return _tasks.remove(messageId) != null ? 1 : 0;
  }

  @override
  Future<int> resetForRetry(String messageId) async {
    actionLog.add('resetForRetry:$messageId');
    final existing = _tasks[messageId];
    if (existing != null) {
      _tasks[messageId] = existing.copyWith(
        status: UploadTaskStatus.pending.name,
        progress: 0.0,
        errorMessage: const Value(null),
        updatedAt: DateTime.now(),
      );
      return 1;
    }
    return 0;
  }

  @override
  Future<UploadTask?> getByMessageId(String messageId) async {
    return _tasks[messageId];
  }

  @override
  Future<List<UploadTask>> getFailedTasks() async {
    return _tasks.values
        .where((t) => t.status == UploadTaskStatus.failed.name)
        .toList();
  }

  // Helpers for test verification
  UploadTask? getTask(String messageId) => _tasks[messageId];
  bool exists(String messageId) => _tasks.containsKey(messageId);

  // Handle all other DatabaseAccessor methods
  @override
  dynamic noSuchMethod(Invocation invocation) {
    // Return sensible defaults for streaming methods
    if (invocation.memberName == #watchByMessageId) {
      return Stream<UploadTask?>.empty();
    }
    if (invocation.memberName == #watchActiveTasks) {
      return Stream<List<UploadTask>>.empty();
    }
    if (invocation.memberName == #deleteCompletedTasks) {
      return Future.value(0);
    }
    if (invocation.memberName == #markAsFailed) {
      return Future.value(0);
    }
    return null;
  }
}

// ===========================================================================
// Testable UploadTasksNotifier
// ===========================================================================

/// Testable version of UploadTasksNotifier
///
/// Mirrors the real implementation but accepts FakeUploadTasksDao
class TestableUploadTasksNotifier {
  TestableUploadTasksNotifier(this._dao) {
    _loadPendingTasks();
  }

  final FakeUploadTasksDao _dao;
  Map<String, UploadTask> _state = {};
  bool _disposed = false;

  Map<String, UploadTask> get state => _state;
  bool get mounted => !_disposed;

  Future<void> _loadPendingTasks() async {
    final tasks = await _dao.getPendingTasks();
    if (_disposed) return;
    _state = {for (final task in tasks) task.messageId: task};
  }

  Future<void> createTask({
    required String messageId,
    required String conversationBareJid,
    required String localFilePath,
    required String contentType,
    required int totalBytes,
  }) async {
    final companion = UploadTasksCompanion.insert(
      messageId: messageId,
      conversationBareJid: conversationBareJid,
      localFilePath: localFilePath,
      contentType: contentType,
      totalBytes: totalBytes,
    );

    await _dao.insert(companion);

    final task = UploadTask(
      messageId: messageId,
      conversationBareJid: conversationBareJid,
      localFilePath: localFilePath,
      contentType: contentType,
      totalBytes: totalBytes,
      status: UploadTaskStatus.pending.name,
      progress: 0.0,
      errorMessage: null,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      uploadedBytes: 0,
      uploadSessionId: null,
    );
    _state = {..._state, messageId: task};
  }

  Future<void> updateStatus(
    String messageId,
    UploadTaskStatus status, {
    String? errorMessage,
  }) async {
    await _dao.updateStatus(messageId, status, errorMessage: errorMessage);

    final existing = _state[messageId];
    if (existing != null) {
      _state = {
        ..._state,
        messageId: existing.copyWith(
          status: status.name,
          errorMessage: Value(errorMessage),
          updatedAt: DateTime.now(),
        ),
      };
    }
  }

  void updateProgress(String messageId, double progress) {
    final existing = _state[messageId];
    if (existing != null) {
      _state = {
        ..._state,
        messageId: existing.copyWith(progress: progress),
      };
    }
  }

  Future<void> persistProgress(String messageId, double progress) async {
    await _dao.updateProgress(messageId, progress);
  }

  Future<void> completeTask(String messageId) async {
    await _dao.deleteByMessageId(messageId);
    _state = Map.from(_state)..remove(messageId);
  }

  Future<void> failTask(
    String messageId,
    String errorMessage, {
    required bool canRetry,
  }) async {
    final status = UploadTaskStatus.failed;
    await _dao.updateStatus(messageId, status, errorMessage: errorMessage);

    final existing = _state[messageId];
    if (existing != null) {
      _state = {
        ..._state,
        messageId: existing.copyWith(
          status: status.name,
          errorMessage: Value(errorMessage),
          updatedAt: DateTime.now(),
        ),
      };
    }
  }

  Future<void> retryTask(String messageId) async {
    await _dao.resetForRetry(messageId);

    final existing = _state[messageId];
    if (existing != null) {
      _state = {
        ..._state,
        messageId: existing.copyWith(
          status: UploadTaskStatus.pending.name,
          progress: 0.0,
          errorMessage: const Value(null),
          updatedAt: DateTime.now(),
        ),
      };
    }
  }

  UploadTask? getTask(String messageId) => _state[messageId];

  void dispose() {
    _disposed = true;
  }
}

// ===========================================================================
// Tests
// ===========================================================================

void main() {
  group('UploadTasksNotifier', () {
    late FakeUploadTasksDao dao;
    late TestableUploadTasksNotifier notifier;

    setUp(() {
      dao = FakeUploadTasksDao();
    });

    tearDown(() {
      notifier.dispose();
      dao.reset();
    });

    group('Initialization', () {
      test('loads pending tasks on initialization', () async {
        // Setup pending tasks before creating notifier
        dao.setupPendingTasks([
          _createTask('msg1', status: UploadTaskStatus.pending),
          _createTask('msg2', status: UploadTaskStatus.uploading),
        ]);

        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.length, 2);
        expect(notifier.state.containsKey('msg1'), isTrue);
        expect(notifier.state.containsKey('msg2'), isTrue);
        expect(dao.actionLog, contains('getPendingTasks'));
      });

      test('starts with empty state if no pending tasks', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state, isEmpty);
      });

      test('loads failed tasks for retry on init', () async {
        dao.setupPendingTasks([
          _createTask('msg1', status: UploadTaskStatus.failed, errorMessage: 'Network error'),
        ]);

        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        expect(notifier.state.length, 1);
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.failed.name);
      });
    });

    group('Create Task', () {
      test('creates task and updates state', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'test-msg-1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/image.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        expect(notifier.state.containsKey('test-msg-1'), isTrue);
        final task = notifier.getTask('test-msg-1');
        expect(task, isNotNull);
        expect(task!.conversationBareJid, 'user@example.com');
        expect(task.localFilePath, '/path/to/image.jpg');
        expect(task.contentType, 'image/jpeg');
        expect(task.totalBytes, 1024);
        expect(task.status, UploadTaskStatus.pending.name);
        expect(task.progress, 0.0);
        expect(dao.actionLog, contains('insert:test-msg-1'));
      });

      test('creates multiple tasks', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user1@example.com',
          localFilePath: '/path/to/file1.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1000,
        );

        await notifier.createTask(
          messageId: 'msg2',
          conversationBareJid: 'user2@example.com',
          localFilePath: '/path/to/file2.pdf',
          contentType: 'application/pdf',
          totalBytes: 5000,
        );

        expect(notifier.state.length, 2);
        expect(notifier.getTask('msg1')?.contentType, 'image/jpeg');
        expect(notifier.getTask('msg2')?.contentType, 'application/pdf');
      });
    });

    group('Update Status', () {
      test('updates task status to uploading', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        await notifier.updateStatus('msg1', UploadTaskStatus.uploading);

        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.uploading.name);
        expect(dao.actionLog, contains('updateStatus:msg1:uploading'));
      });

      test('updates task status with error message', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        await notifier.updateStatus(
          'msg1',
          UploadTaskStatus.failed,
          errorMessage: 'Network error',
        );

        final task = notifier.getTask('msg1');
        expect(task?.status, UploadTaskStatus.failed.name);
        expect(task?.errorMessage, 'Network error');
      });

      test('updates to processing status', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        await notifier.updateStatus('msg1', UploadTaskStatus.processing);

        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.processing.name);
      });
    });

    group('Update Progress', () {
      test('updates progress in memory only', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        notifier.updateProgress('msg1', 0.5);

        expect(notifier.getTask('msg1')?.progress, 0.5);
        // Should NOT call dao.updateProgress (memory only)
        expect(dao.actionLog.where((a) => a.startsWith('updateProgress')), isEmpty);
      });

      test('persists progress to database when called', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        await notifier.persistProgress('msg1', 0.75);

        expect(dao.actionLog, contains('updateProgress:msg1:0.75'));
      });

      test('handles rapid progress updates', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        // Simulate rapid progress updates
        for (double p = 0.0; p <= 1.0; p += 0.1) {
          notifier.updateProgress('msg1', p);
        }

        // Final progress should be ~1.0
        expect(notifier.getTask('msg1')?.progress, closeTo(1.0, 0.01));
      });
    });

    group('Complete Task', () {
      test('removes task from state and database', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        expect(notifier.state.containsKey('msg1'), isTrue);

        await notifier.completeTask('msg1');

        expect(notifier.state.containsKey('msg1'), isFalse);
        expect(dao.actionLog, contains('deleteByMessageId:msg1'));
      });
    });

    group('Fail Task', () {
      test('marks task as failed with error message', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        await notifier.failTask('msg1', 'Upload failed: server error', canRetry: true);

        final task = notifier.getTask('msg1');
        expect(task?.status, UploadTaskStatus.failed.name);
        expect(task?.errorMessage, 'Upload failed: server error');
      });

      test('failed task stays in state for retry', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        await notifier.failTask('msg1', 'Network timeout', canRetry: true);

        expect(notifier.state.containsKey('msg1'), isTrue);
      });
    });

    group('Retry Task', () {
      test('resets failed task to pending', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        // Set some progress and then fail
        notifier.updateProgress('msg1', 0.5);
        await notifier.failTask('msg1', 'Error', canRetry: true);

        // Retry
        await notifier.retryTask('msg1');

        final task = notifier.getTask('msg1');
        expect(task?.status, UploadTaskStatus.pending.name);
        expect(task?.progress, 0.0);
        expect(task?.errorMessage, isNull);
        expect(dao.actionLog, contains('resetForRetry:msg1'));
      });
    });

    group('Edge Cases', () {
      test('ignores progress update for non-existent task', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        // Should not throw
        notifier.updateProgress('non-existent', 0.5);

        expect(notifier.state, isEmpty);
      });

      test('handles status update for non-existent task', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        // Should not throw
        await notifier.updateStatus('non-existent', UploadTaskStatus.completed);

        // DAO still called but state unchanged
        expect(dao.actionLog, contains('updateStatus:non-existent:completed'));
      });

      test('task state transitions: pending -> uploading -> completed', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        // Create
        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.pending.name);

        // Start uploading
        await notifier.updateStatus('msg1', UploadTaskStatus.uploading);
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.uploading.name);

        // Progress
        notifier.updateProgress('msg1', 0.5);
        notifier.updateProgress('msg1', 1.0);
        expect(notifier.getTask('msg1')?.progress, 1.0);

        // Complete
        await notifier.completeTask('msg1');
        expect(notifier.getTask('msg1'), isNull);
      });

      test('task state transitions: pending -> processing -> uploading -> completed', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );

        // Processing (image compression)
        await notifier.updateStatus('msg1', UploadTaskStatus.processing);
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.processing.name);

        // Uploading
        await notifier.updateStatus('msg1', UploadTaskStatus.uploading);
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.uploading.name);

        // Complete
        await notifier.completeTask('msg1');
        expect(notifier.getTask('msg1'), isNull);
      });

      test('task state transitions: pending -> uploading -> failed -> retry -> completed', () async {
        notifier = TestableUploadTasksNotifier(dao);
        await Future.delayed(const Duration(milliseconds: 10));

        // Create and start
        await notifier.createTask(
          messageId: 'msg1',
          conversationBareJid: 'user@example.com',
          localFilePath: '/path/to/file.jpg',
          contentType: 'image/jpeg',
          totalBytes: 1024,
        );
        await notifier.updateStatus('msg1', UploadTaskStatus.uploading);

        // Fail at 50%
        notifier.updateProgress('msg1', 0.5);
        await notifier.failTask('msg1', 'Connection lost', canRetry: true);
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.failed.name);

        // Retry
        await notifier.retryTask('msg1');
        expect(notifier.getTask('msg1')?.status, UploadTaskStatus.pending.name);
        expect(notifier.getTask('msg1')?.progress, 0.0);

        // Complete on retry
        await notifier.updateStatus('msg1', UploadTaskStatus.uploading);
        notifier.updateProgress('msg1', 1.0);
        await notifier.completeTask('msg1');
        expect(notifier.getTask('msg1'), isNull);
      });
    });
  });

  group('UploadTaskStatus', () {
    test('has expected values', () {
      expect(UploadTaskStatus.values, contains(UploadTaskStatus.pending));
      expect(UploadTaskStatus.values, contains(UploadTaskStatus.processing));
      expect(UploadTaskStatus.values, contains(UploadTaskStatus.uploading));
      expect(UploadTaskStatus.values, contains(UploadTaskStatus.completed));
      expect(UploadTaskStatus.values, contains(UploadTaskStatus.failed));
    });

    test('name property returns string', () {
      expect(UploadTaskStatus.pending.name, 'pending');
      expect(UploadTaskStatus.processing.name, 'processing');
      expect(UploadTaskStatus.uploading.name, 'uploading');
      expect(UploadTaskStatus.completed.name, 'completed');
      expect(UploadTaskStatus.failed.name, 'failed');
    });
  });
}

// ===========================================================================
// Helper Functions
// ===========================================================================

UploadTask _createTask(
  String messageId, {
  UploadTaskStatus status = UploadTaskStatus.pending,
  double progress = 0.0,
  String? errorMessage,
}) {
  return UploadTask(
    messageId: messageId,
    conversationBareJid: 'user@example.com',
    localFilePath: '/path/to/file.jpg',
    contentType: 'image/jpeg',
    totalBytes: 1024,
    status: status.name,
    progress: progress,
    errorMessage: errorMessage,
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    uploadedBytes: 0,
    uploadSessionId: null,
  );
}
