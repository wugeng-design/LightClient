/// MessagesDao 消息重试功能测试
///
/// 测试 getRetryableFailedMessages 方法的过滤逻辑：
/// - 基本查询：状态为 failed、自己发送、未删除
/// - 撤回过滤：isRetracted = true 的不重试
/// - 媒体过滤：媒体消息且 fileUrl 为空的不重试
/// - 重试次数：超过 maxRetryCount 的不重试
/// - 过期过滤：超过 expireHours 的不重试

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/daos/messages_dao.dart';

void main() {
  group('MessagesDao - getRetryableFailedMessages', () {
    late AppDatabase database;
    late MessagesDao messagesDao;

    setUp(() {
      database = AppDatabase.forTesting(NativeDatabase.memory());
      messagesDao = MessagesDao(database);
    });

    tearDown(() async {
      await database.close();
    });

    // =========================================================================
    // 辅助方法
    // =========================================================================

    /// 插入测试消息
    Future<void> insertMessage({
      required String id,
      String status = 'failed',
      bool isSentByMe = true,
      bool isDeleted = false,
      bool isRetracted = false,
      String contentType = 'text',
      String? fileUrl,
      int retryCount = 0,
      int? timestampMs,
    }) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await messagesDao.insertMessage(
        MessagesCompanion.insert(
          id: id,
          fromJid: 'me@example.com',
          toJid: 'you@example.com',
          body: 'Test message $id',
          timestamp: timestampMs ?? now,
          status: Value(status),
          isSentByMe: Value(isSentByMe),
          isDeleted: Value(isDeleted),
          isRetracted: Value(isRetracted),
          contentType: Value(contentType),
          fileUrl: Value(fileUrl),
          retryCount: Value(retryCount),
        ),
      );
    }

    // =========================================================================
    // 基本查询测试
    // =========================================================================

    test('应该查询到状态为 failed 且自己发送的消息', () async {
      // 准备：插入一条失败消息
      await insertMessage(id: 'msg1', status: 'failed', isSentByMe: true);

      // 执行
      final results = await messagesDao.getRetryableFailedMessages();

      // 验证
      expect(results.length, 1);
      expect(results.first.id, 'msg1');
    });

    test('不应该查询到状态为 sent 的消息', () async {
      await insertMessage(id: 'msg1', status: 'sent');

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    test('不应该查询到不是自己发送的消息', () async {
      await insertMessage(id: 'msg1', isSentByMe: false);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    test('不应该查询到已删除的消息', () async {
      await insertMessage(id: 'msg1', isDeleted: true);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    // =========================================================================
    // 撤回过滤测试
    // =========================================================================

    test('不应该查询到已撤回的消息', () async {
      await insertMessage(id: 'msg1', isRetracted: true);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    test('未撤回的消息应该可以查询到', () async {
      await insertMessage(id: 'msg1', isRetracted: false);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 1);
    });

    // =========================================================================
    // 媒体消息过滤测试
    // =========================================================================

    test('纯文本消息应该可以查询到', () async {
      await insertMessage(id: 'msg1', contentType: 'text', fileUrl: null);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 1);
    });

    test('图片消息且有 fileUrl 应该可以查询到', () async {
      await insertMessage(
        id: 'msg1',
        contentType: 'image',
        fileUrl: 'https://example.com/image.jpg',
      );

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 1);
    });

    test('图片消息但 fileUrl 为空，不应该查询到（资源未上传）', () async {
      await insertMessage(id: 'msg1', contentType: 'image', fileUrl: null);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    test('文件消息但 fileUrl 为空，不应该查询到', () async {
      await insertMessage(id: 'msg1', contentType: 'file', fileUrl: null);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    test('视频消息但 fileUrl 为空，不应该查询到', () async {
      await insertMessage(id: 'msg1', contentType: 'video', fileUrl: null);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 0);
    });

    test('音频消息且有 fileUrl 应该可以查询到', () async {
      await insertMessage(
        id: 'msg1',
        contentType: 'audio',
        fileUrl: 'https://example.com/audio.mp3',
      );

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 1);
    });

    // =========================================================================
    // 重试次数过滤测试
    // =========================================================================

    test('重试次数未达上限应该可以查询到', () async {
      await insertMessage(id: 'msg1', retryCount: 2);

      final results = await messagesDao.getRetryableFailedMessages(
        maxRetryCount: 3,
      );

      expect(results.length, 1);
    });

    test('重试次数已达上限不应该查询到', () async {
      await insertMessage(id: 'msg1', retryCount: 3);

      final results = await messagesDao.getRetryableFailedMessages(
        maxRetryCount: 3,
      );

      expect(results.length, 0);
    });

    test('重试次数超过上限不应该查询到', () async {
      await insertMessage(id: 'msg1', retryCount: 5);

      final results = await messagesDao.getRetryableFailedMessages(
        maxRetryCount: 3,
      );

      expect(results.length, 0);
    });

    // =========================================================================
    // 过期过滤测试
    // =========================================================================

    test('未过期的消息应该可以查询到', () async {
      // 1小时前的消息
      final oneHourAgo = DateTime.now()
          .subtract(const Duration(hours: 1))
          .millisecondsSinceEpoch;
      await insertMessage(id: 'msg1', timestampMs: oneHourAgo);

      final results = await messagesDao.getRetryableFailedMessages(
        expireHours: 24,
      );

      expect(results.length, 1);
    });

    test('已过期的消息不应该查询到', () async {
      // 25小时前的消息
      final expired = DateTime.now()
          .subtract(const Duration(hours: 25))
          .millisecondsSinceEpoch;
      await insertMessage(id: 'msg1', timestampMs: expired);

      final results = await messagesDao.getRetryableFailedMessages(
        expireHours: 24,
      );

      expect(results.length, 0);
    });

    // =========================================================================
    // 综合测试
    // =========================================================================

    test('混合场景：只返回符合所有条件的消息', () async {
      // 符合条件的消息
      await insertMessage(id: 'valid1');
      await insertMessage(
        id: 'valid2',
        contentType: 'image',
        fileUrl: 'https://example.com/img.jpg',
      );

      // 不符合条件的消息
      await insertMessage(id: 'invalid1', isRetracted: true); // 撤回
      await insertMessage(
          id: 'invalid2', contentType: 'image', fileUrl: null); // 资源未上传
      await insertMessage(id: 'invalid3', retryCount: 3); // 达到重试上限
      await insertMessage(id: 'invalid4', isDeleted: true); // 已删除
      await insertMessage(id: 'invalid5', status: 'sent'); // 已发送成功

      final results = await messagesDao.getRetryableFailedMessages(
        maxRetryCount: 3,
      );

      expect(results.length, 2);
      final ids = results.map((m) => m.id).toSet();
      expect(ids.contains('valid1'), true);
      expect(ids.contains('valid2'), true);
    });

    test('结果应按时间升序排列（先发送的先重试）', () async {
      final now = DateTime.now().millisecondsSinceEpoch;
      await insertMessage(id: 'msg3', timestampMs: now);
      await insertMessage(id: 'msg1', timestampMs: now - 2000);
      await insertMessage(id: 'msg2', timestampMs: now - 1000);

      final results = await messagesDao.getRetryableFailedMessages();

      expect(results.length, 3);
      expect(results[0].id, 'msg1');
      expect(results[1].id, 'msg2');
      expect(results[2].id, 'msg3');
    });

    test('limit 参数应该限制返回数量', () async {
      for (int i = 0; i < 10; i++) {
        await insertMessage(id: 'msg$i');
      }

      final results = await messagesDao.getRetryableFailedMessages(limit: 5);

      expect(results.length, 5);
    });

    // =========================================================================
    // incrementRetryCount 和 resetRetryCount 测试
    // =========================================================================

    test('incrementRetryCount 应该增加重试次数', () async {
      await insertMessage(id: 'msg1', retryCount: 0);

      await messagesDao.incrementRetryCount('msg1');
      var msg = await messagesDao.getById('msg1');
      expect(msg?.retryCount, 1);

      await messagesDao.incrementRetryCount('msg1');
      msg = await messagesDao.getById('msg1');
      expect(msg?.retryCount, 2);
    });

    test('resetRetryCount 应该重置重试次数为0', () async {
      await insertMessage(id: 'msg1', retryCount: 3);

      await messagesDao.resetRetryCount('msg1');
      final msg = await messagesDao.getById('msg1');

      expect(msg?.retryCount, 0);
    });
  });
}
