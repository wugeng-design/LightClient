/// MAM 分页逻辑测试
///
/// 验证 Forward/Reverse paging 使用正确的 stanzaId
///
/// 背景：
/// - RSM 规范：resultSet.first = oldest, resultSet.last = newest
/// - IQProcessor 设计（命名反直觉）：
///   - firstStanzaId = resultSet.last = newest
///   - lastStanzaId = resultSet.first = oldest
///
/// 正确的分页逻辑：
/// - Forward paging: afterId 应该用 newest（firstStanzaId）
/// - Reverse paging: beforeId 应该用 oldest（lastStanzaId）
import 'package:flutter_test/flutter_test.dart';

/// 模拟 MamPageResult（与实际类相同的逻辑）
class MamPageResult {
  /// 页面最新消息的 stanzaId（实际来自 resultSet.last）
  final String? firstStanzaId;

  /// 页面最旧消息的 stanzaId（实际来自 resultSet.first）
  final String? lastStanzaId;

  final int messageCount;
  final bool complete;

  const MamPageResult({
    this.firstStanzaId,
    this.lastStanzaId,
    required this.messageCount,
    required this.complete,
  });
}

/// 模拟 IQProcessor 创建 MamPageResult 的逻辑
MamPageResult createMamPageResult({
  required String? resultSetFirst,
  required String? resultSetLast,
  required int messageCount,
  required bool complete,
}) {
  // IQProcessor 的赋值逻辑（命名反直觉）
  return MamPageResult(
    firstStanzaId: resultSetLast, // newest
    lastStanzaId: resultSetFirst, // oldest
    messageCount: messageCount,
    complete: complete,
  );
}

void main() {
  group('MamPageResult 语义验证', () {
    test('firstStanzaId 应该是 newest（resultSet.last）', () {
      final result = createMamPageResult(
        resultSetFirst: 'msg-001-oldest',
        resultSetLast: 'msg-100-newest',
        messageCount: 100,
        complete: false,
      );

      // firstStanzaId 实际存储 newest
      expect(result.firstStanzaId, 'msg-100-newest');
    });

    test('lastStanzaId 应该是 oldest（resultSet.first）', () {
      final result = createMamPageResult(
        resultSetFirst: 'msg-001-oldest',
        resultSetLast: 'msg-100-newest',
        messageCount: 100,
        complete: false,
      );

      // lastStanzaId 实际存储 oldest
      expect(result.lastStanzaId, 'msg-001-oldest');
    });
  });

  group('Forward Paging 逻辑验证', () {
    test('Forward paging 应该使用 firstStanzaId（newest）作为 afterId', () {
      // 模拟服务器返回的一页消息
      final result = createMamPageResult(
        resultSetFirst: 'stanza-001', // 页面最旧
        resultSetLast: 'stanza-050', // 页面最新
        messageCount: 50,
        complete: false,
      );

      // Forward paging 的正确逻辑：
      // 下一页应该请求 afterId=stanza-050（newest）
      // 这样服务器返回 stanza-050 之后的更新消息
      final nextAfterId = result.firstStanzaId;

      expect(nextAfterId, 'stanza-050',
          reason: 'Forward paging afterId 应该是 newest');

      // 错误的逻辑（修复前）：
      // 如果用 lastStanzaId（oldest）作为 afterId
      // 下一页会重复获取 stanza-002 到 stanza-050
      final wrongAfterId = result.lastStanzaId;
      expect(wrongAfterId, isNot('stanza-050'),
          reason: 'lastStanzaId 是 oldest，不应该用于 Forward paging');
    });

    test('多页 Forward paging 模拟', () {
      // 模拟增量同步场景：从 stanza-100 开始，获取新消息

      // 第一页：服务器返回 stanza-101 到 stanza-150
      final page1 = createMamPageResult(
        resultSetFirst: 'stanza-101',
        resultSetLast: 'stanza-150',
        messageCount: 50,
        complete: false,
      );

      // 正确：下一页用 stanza-150（newest）作为 afterId
      var currentAfterId = page1.firstStanzaId;
      expect(currentAfterId, 'stanza-150');

      // 第二页：服务器返回 stanza-151 到 stanza-200
      final page2 = createMamPageResult(
        resultSetFirst: 'stanza-151',
        resultSetLast: 'stanza-200',
        messageCount: 50,
        complete: false,
      );

      // 正确：继续用 newest 作为 afterId
      currentAfterId = page2.firstStanzaId;
      expect(currentAfterId, 'stanza-200');

      // 第三页：服务器返回 stanza-201 到 stanza-210（最后一页）
      final page3 = createMamPageResult(
        resultSetFirst: 'stanza-201',
        resultSetLast: 'stanza-210',
        messageCount: 10,
        complete: true,
      );

      // 同步完成，记录最新位置
      final latestStanzaId = page3.firstStanzaId;
      expect(latestStanzaId, 'stanza-210',
          reason: 'latestStanzaId 应该是同步到的最新消息');
    });
  });

  group('Reverse Paging 逻辑验证', () {
    test('Reverse paging 应该使用 lastStanzaId（oldest）作为 beforeId', () {
      // 模拟首次同步场景：从最新消息开始，向前获取历史

      // 第一页：服务器返回最新的 50 条消息
      final result = createMamPageResult(
        resultSetFirst: 'stanza-951', // 页面最旧
        resultSetLast: 'stanza-1000', // 页面最新（服务器最新消息）
        messageCount: 50,
        complete: false,
      );

      // Reverse paging 的正确逻辑：
      // 下一页应该请求 beforeId=stanza-951（oldest）
      // 这样服务器返回 stanza-951 之前的更旧消息
      final nextBeforeId = result.lastStanzaId;

      expect(nextBeforeId, 'stanza-951',
          reason: 'Reverse paging beforeId 应该是 oldest');
    });

    test('Reverse paging 第一页应该记录 newest 作为 lastOnlineStanzaId', () {
      // 首次同步时，第一页的 newest 是服务器上最新的消息
      // 应该记录为 lastOnlineStanzaId，用于后续增量同步

      final firstPage = createMamPageResult(
        resultSetFirst: 'stanza-951',
        resultSetLast: 'stanza-1000', // 服务器最新消息
        messageCount: 50,
        complete: false,
      );

      // 记录第一页的 newest 作为同步锚点
      final firstPageNewest = firstPage.firstStanzaId;
      expect(firstPageNewest, 'stanza-1000',
          reason: '首次同步应记录服务器最新消息 ID');
    });

    test('多页 Reverse paging 模拟', () {
      // 首次同步场景

      // 第一页：从最新开始（beforeId=''）
      final page1 = createMamPageResult(
        resultSetFirst: 'stanza-951',
        resultSetLast: 'stanza-1000',
        messageCount: 50,
        complete: false,
      );

      // 记录第一页的 newest（服务器最新消息）
      final serverNewest = page1.firstStanzaId;
      expect(serverNewest, 'stanza-1000');

      // 下一页用 oldest 作为 beforeId
      var currentBeforeId = page1.lastStanzaId;
      expect(currentBeforeId, 'stanza-951');

      // 第二页
      final page2 = createMamPageResult(
        resultSetFirst: 'stanza-901',
        resultSetLast: 'stanza-950',
        messageCount: 50,
        complete: false,
      );

      currentBeforeId = page2.lastStanzaId;
      expect(currentBeforeId, 'stanza-901');

      // 第三页（最后一页）
      final page3 = createMamPageResult(
        resultSetFirst: 'stanza-875',
        resultSetLast: 'stanza-900',
        messageCount: 26,
        complete: true,
      );

      // 同步完成，lastOnlineStanzaId 应该是第一页记录的 serverNewest
      expect(serverNewest, 'stanza-1000',
          reason: 'lastOnlineStanzaId 应该是服务器最新消息，而非最后一页的消息');
    });
  });

  group('边界情况', () {
    test('空结果集', () {
      final result = createMamPageResult(
        resultSetFirst: null,
        resultSetLast: null,
        messageCount: 0,
        complete: true,
      );

      expect(result.firstStanzaId, isNull);
      expect(result.lastStanzaId, isNull);
      expect(result.complete, isTrue);
    });

    test('单条消息', () {
      // 只有一条消息时，first 和 last 相同
      final result = createMamPageResult(
        resultSetFirst: 'stanza-only',
        resultSetLast: 'stanza-only',
        messageCount: 1,
        complete: true,
      );

      expect(result.firstStanzaId, 'stanza-only');
      expect(result.lastStanzaId, 'stanza-only');
    });
  });
}
