/// 消息搜索 Provider - Phase 16.2 + 群聊功能增强
///
/// 提供消息搜索功能的状态管理
/// 支持全局搜索和会话内搜索
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/jid_helper.dart';
import '../../../data/features/groups/datasources/group_info_data_source_provider.dart'
    show groupInfoDataSourceProvider;
import '../../../domain/usecases/message/search_messages_usecase.dart';
import '../usecase_providers.dart';

/// 搜索关键词 Provider
final messageSearchQueryProvider = StateProvider<String>((ref) => '');

/// 会话过滤 Provider（可选）
///
/// 如果设置，则只搜索该会话内的消息
/// 如果为 null，则搜索所有会话
final messageSearchConversationJidProvider = StateProvider<String?>((ref) => null);

/// 搜索结果 Provider
///
/// 当搜索关键词或会话过滤变化时自动执行搜索
/// 使用 searchMessagesUseCaseProvider 避免重复创建 UseCase 实例
///
/// 过滤规则：
/// - 群聊：过滤掉已解散（status='hidden'）或不存在的群
/// - 单聊：保持显示
final messageSearchResultsProvider =
    FutureProvider<List<MessageSearchResult>>((ref) async {
  final query = ref.watch(messageSearchQueryProvider);
  final conversationBareJid = ref.watch(messageSearchConversationJidProvider);

  if (query.trim().isEmpty) {
    return [];
  }

  // 复用 UseCase Provider，避免每次搜索都创建新实例
  final useCase = ref.watch(searchMessagesUseCaseProvider);
  final results = await useCase.execute(
    keyword: query,
    conversationBareJid: conversationBareJid,
  );

  // 过滤掉已解散群或无效的群消息
  final groupInfoSource = ref.read(groupInfoDataSourceProvider);

  // 收集所有群聊 JID
  final groupJids = results
      .where((r) => JidHelper.isGroupJid(r.conversationBareJid))
      .map((r) => r.conversationBareJid)
      .toSet()
      .toList();

  // 批量获取群信息
  final groupInfoMap = await groupInfoSource.getGroupInfoBatch(groupJids);

  // 过滤结果
  return results.where((result) {
    // 单聊：保持显示
    if (!JidHelper.isGroupJid(result.conversationBareJid)) {
      return true;
    }

    // 群聊：检查群是否有效
    final groupInfo = groupInfoMap[result.conversationBareJid];

    // 群信息不存在：过滤掉（可能是已解散或从未加入的群）
    if (groupInfo == null) {
      return false;
    }

    // 群状态为 hidden：过滤掉（已解散）
    if (groupInfo.status == 'hidden') {
      return false;
    }

    return true;
  }).toList();
});

/// 正在搜索 Provider
final isSearchingProvider = Provider<bool>((ref) {
  final resultsAsync = ref.watch(messageSearchResultsProvider);
  return resultsAsync.isLoading;
});

/// 搜索 UseCase Provider
final searchMessagesUseCaseProvider = Provider<SearchMessagesUseCase>((ref) {
  final repository = ref.watch(messageRepositoryProvider);
  return SearchMessagesUseCase(messageRepository: repository);
});
