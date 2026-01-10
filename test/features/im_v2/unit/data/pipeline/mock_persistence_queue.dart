/// Mock PersistenceQueue for testing
///
/// 收集所有入队的操作，但不实际执行数据库操作
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';

/// Mock PersistenceQueue
///
/// 用于测试，不需要真实数据库
class MockPersistenceQueue implements PersistenceQueue {
  /// 收集的操作列表
  final List<PersistenceAction> enqueuedActions = [];

  /// 是否已调用 flush
  bool flushed = false;

  @override
  Future<void> enqueue(List<PersistenceAction> actions) async {
    enqueuedActions.addAll(actions);
  }

  @override
  void enqueueAsync(List<PersistenceAction> actions) {
    enqueuedActions.addAll(actions);
  }

  @override
  Future<void> flush() async {
    flushed = true;
  }

  @override
  int get pendingCount => 0;

  @override
  bool get isProcessing => false;

  @override
  int get queueLength => enqueuedActions.length;

  @override
  bool get isDatabaseAvailable => true;

  @override
  void resetDatabaseAvailability() {
    // no-op in mock
  }

  @override
  void dispose() {
    // no-op in mock
  }

  /// 清空收集的操作
  void clear() {
    enqueuedActions.clear();
    flushed = false;
  }
}
