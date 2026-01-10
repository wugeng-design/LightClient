/// 消息搜索 Provider - Phase 16.2 + 群聊功能增强
///
/// 提供消息搜索功能的状态管理
/// 支持全局搜索和会话内搜索
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
final messageSearchResultsProvider =
    FutureProvider<List<MessageSearchResult>>((ref) async {
  final query = ref.watch(messageSearchQueryProvider);
  final conversationBareJid = ref.watch(messageSearchConversationJidProvider);

  if (query.trim().isEmpty) {
    return [];
  }

  // 复用 UseCase Provider，避免每次搜索都创建新实例
  final useCase = ref.watch(searchMessagesUseCaseProvider);
  return useCase.execute(
    keyword: query,
    conversationBareJid: conversationBareJid,
  );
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
