/// 数据源对比调试 Provider
///
/// 为对比调试页面提供 XMPP 本地数据和 API 原始数据的对比。
/// - XMPP 数据：从本地 ConversationRepository 获取的原始数据
/// - API 数据：直接从 API 接口获取的原始数据
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/jid_helper.dart';
import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart'
    show conversationApiDatasourceProvider;
import '../../providers/conversation/conversation_provider.dart';
import 'comparison_models.dart';

// =============================================================================
// XMPP 本地数据 Provider
// =============================================================================

/// XMPP 本地数据 Provider
///
/// 直接从 ConversationRepository 获取本地存储的会话数据。
/// 数据来源：XMPP Bookmarks + 本地消息记录。
final xmppComparisonConversationsProvider =
    StreamProvider<List<ConversationDto>>((ref) {
  final conversationRepository = ref.watch(conversationRepositoryProvider);

  return conversationRepository.watchConversations().map((conversations) {
    // 将 Conversation 转换为 ConversationDto
    return conversations.map((conv) {
      final isGroup = JidHelper.isGroupJid(conv.id);

      return ConversationDto(
        id: 0, // XMPP 数据无业务 ID
        communityId: null,
        name: conv.name,
        type: isGroup
            ? ConversationType.normalGroup.value
            : ConversationType.singleChat.value,
        sourceId: null,
        avatar: conv.avatarUrl,
        memberCount: null,
        memberVersion: null,
        roomBareJid: conv.id,
        muteAll: false,
        myRole: 0,
        myMuted: conv.isMuted,
        lastMessage: conv.lastMessage,
        lastMessageTime: conv.lastMessageTime,
        unreadCount: conv.unreadCount,
        isPinned: conv.isPinned,
        draft: conv.draft,
      );
    }).toList();
  });
});

// =============================================================================
// API 原始数据 Provider
// =============================================================================

/// API 原始数据 Provider
///
/// 直接从 API 接口获取会话列表，不做本地数据合并。
/// 仅展示 API 返回的原始业务数据。
final apiComparisonConversationsProvider =
    FutureProvider<List<ConversationDto>>((ref) async {
  final apiDatasource = ref.watch(conversationApiDatasourceProvider);

  // 分页获取所有会话
  final allConversations = <ConversationDto>[];
  int page = 1;
  const pageSize = 50;
  bool hasMore = true;

  while (hasMore) {
    final response = await apiDatasource.getConversations(
      page: page,
      pageSize: pageSize,
    );

    if (!response.isSuccess) {
      throw Exception('API error: ${response.message}');
    }

    allConversations.addAll(response.data);
    hasMore = response.hasMore;
    page++;

    // 安全限制：最多 20 页
    if (page > 20) break;
  }

  return allConversations;
});

// =============================================================================
// 对比指标 Provider
// =============================================================================

/// 数据源对比指标 Provider
///
/// 聚合 XMPP 和 API 数据源的状态和一致性分析结果
final comparisonMetricsProvider = Provider<ComparisonMetrics>((ref) {
  final xmppAsync = ref.watch(xmppComparisonConversationsProvider);
  final apiAsync = ref.watch(apiComparisonConversationsProvider);

  // 构建数据源状态
  final xmppState = DataSourceState(
    name: 'XMPP',
    conversations: xmppAsync,
  );

  final apiState = DataSourceState(
    name: 'API',
    conversations: apiAsync,
  );

  // 分析一致性问题
  List<ConsistencyIssue> issues = [];
  if (xmppAsync.hasValue && apiAsync.hasValue) {
    final analyzer = ComparisonAnalyzer();
    issues = analyzer.analyze(
      xmppList: xmppAsync.value!,
      apiList: apiAsync.value!,
    );
  }

  return ComparisonMetrics(
    xmpp: xmppState,
    api: apiState,
    issues: issues,
    comparedAt: DateTime.now(),
  );
});

// =============================================================================
// 刷新控制 Provider
// =============================================================================

/// 强制刷新所有数据源
///
/// 调用后会触发两个数据源重新获取数据
final comparisonRefreshProvider = FutureProvider<void>((ref) async {
  // 刷新两个 Provider
  ref.invalidate(xmppComparisonConversationsProvider);
  ref.invalidate(apiComparisonConversationsProvider);
});
