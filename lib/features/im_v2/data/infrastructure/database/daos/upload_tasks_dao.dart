/// 上传任务DAO
///
/// 提供媒体上传任务的CRUD操作
/// 用于实现媒体消息的乐观更新

import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables.dart';

part 'upload_tasks_dao.g.dart';

/// 上传任务状态枚举
enum UploadTaskStatus {
  /// 等待处理（刚创建）
  pending,
  /// 处理中（压缩/转码）
  processing,
  /// 上传中
  uploading,
  /// 已完成（即将删除）
  completed,
  /// 失败（等待重试）
  failed,
}

/// 上传任务DAO
@DriftAccessor(tables: [UploadTasks])
class UploadTasksDao extends DatabaseAccessor<AppDatabase>
    with _$UploadTasksDaoMixin {
  UploadTasksDao(super.db);

  /// 创建上传任务
  Future<void> insert(UploadTasksCompanion task) async {
    await into(uploadTasks).insert(task, mode: InsertMode.replace);
  }

  /// 删除上传任务
  Future<int> deleteByMessageId(String messageId) async {
    return await (delete(uploadTasks)
          ..where((t) => t.messageId.equals(messageId)))
        .go();
  }

  /// 根据消息 ID 查询单个任务
  Future<UploadTask?> getByMessageId(String messageId) async {
    return await (select(uploadTasks)
          ..where((t) => t.messageId.equals(messageId)))
        .getSingleOrNull();
  }

  /// 查询待处理/失败的任务（用于应用启动恢复）
  Future<List<UploadTask>> getPendingTasks() async {
    return await (select(uploadTasks)
          ..where((t) =>
              t.status.equals(UploadTaskStatus.pending.name) |
              t.status.equals(UploadTaskStatus.processing.name) |
              t.status.equals(UploadTaskStatus.uploading.name) |
              t.status.equals(UploadTaskStatus.failed.name))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
  }

  /// 更新任务状态
  Future<int> updateStatus(
    String messageId,
    UploadTaskStatus status, {
    String? errorMessage,
  }) async {
    return await (update(uploadTasks)
          ..where((t) => t.messageId.equals(messageId)))
        .write(
      UploadTasksCompanion(
        status: Value(status.name),
        errorMessage: Value(errorMessage),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// 更新上传进度
  Future<int> updateProgress(String messageId, double progress) async {
    return await (update(uploadTasks)
          ..where((t) => t.messageId.equals(messageId)))
        .write(
      UploadTasksCompanion(
        progress: Value(progress),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// 监听单个任务状态变化
  Stream<UploadTask?> watchByMessageId(String messageId) {
    return (select(uploadTasks)
          ..where((t) => t.messageId.equals(messageId)))
        .watchSingleOrNull();
  }

  /// 监听所有活跃任务（非 completed）
  Stream<List<UploadTask>> watchActiveTasks() {
    return (select(uploadTasks)
          ..where((t) => t.status.isNotValue(UploadTaskStatus.completed.name))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  /// 清理已完成的任务
  Future<int> deleteCompletedTasks() async {
    return await (delete(uploadTasks)
          ..where((t) => t.status.equals(UploadTaskStatus.completed.name)))
        .go();
  }

  /// 标记任务为失败
  Future<int> markAsFailed(String messageId, String errorMessage) async {
    return await updateStatus(
      messageId,
      UploadTaskStatus.failed,
      errorMessage: errorMessage,
    );
  }

  /// 重置失败任务为待处理（用于重试）
  Future<int> resetForRetry(String messageId) async {
    return await (update(uploadTasks)
          ..where((t) => t.messageId.equals(messageId)))
        .write(
      UploadTasksCompanion(
        status: Value(UploadTaskStatus.pending.name),
        progress: const Value(0.0),
        errorMessage: const Value(null),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}
