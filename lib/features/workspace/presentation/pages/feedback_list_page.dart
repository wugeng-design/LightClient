import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/domain/repositories/feedback_repository.dart';
import '../../domain/entities/feedback_item.dart';
import '../../domain/repositories/teaching_feedback_repository.dart';

/// 教学反馈列表状态
class FeedbackListState {
  const FeedbackListState({
    this.feedbacks = const [],
    this.isLoading = false,
    this.error,
    this.total = 0,
    this.page = 1,
    this.pageSize = 20,
  });

  final List<FeedbackItem> feedbacks;
  final bool isLoading;
  final String? error;
  final int total;
  final int page;
  final int pageSize;

  bool get hasMore => feedbacks.length < total;

  FeedbackListState copyWith({
    List<FeedbackItem>? feedbacks,
    bool? isLoading,
    String? error,
    int? total,
    int? page,
    int? pageSize,
  }) {
    return FeedbackListState(
      feedbacks: feedbacks ?? this.feedbacks,
      isLoading: isLoading ?? this.isLoading,
      error: error,
      total: total ?? this.total,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
    );
  }
}

/// 教学反馈列表 Notifier
class FeedbackListNotifier extends StateNotifier<FeedbackListState> {
  FeedbackListNotifier(this._repository) : super(const FeedbackListState());

  final TeachingFeedbackRepository _repository;

  /// 加载反馈列表
  Future<void> loadFeedbacks({bool refresh = false}) async {
    if (state.isLoading) return;

    final page = refresh ? 1 : state.page;

    state = state.copyWith(isLoading: true, error: null);

    try {
      final response = await _repository.getTeachingFeedbacks(
        page: page,
        pageSize: state.pageSize,
      );

      final feedbacks = response.feedbacks.cast<FeedbackItem>();

      state = state.copyWith(
        feedbacks: refresh ? feedbacks : [...state.feedbacks, ...feedbacks],
        isLoading: false,
        total: response.total,
        page: page + 1,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// 刷新列表
  Future<void> refresh() => loadFeedbacks(refresh: true);
}

/// 教学反馈列表 Provider
final feedbackListProvider =
    StateNotifierProvider.autoDispose<FeedbackListNotifier, FeedbackListState>(
        (ref) {
  final repository = ref.watch(teachingFeedbackRepositoryProvider);
  return FeedbackListNotifier(repository);
});

/// 查看反馈列表页面
///
/// 功能：管理员和大使查看所有用户提交的反馈
class FeedbackListPage extends ConsumerStatefulWidget {
  const FeedbackListPage({super.key});

  @override
  ConsumerState<FeedbackListPage> createState() => _FeedbackListPageState();
}

class _FeedbackListPageState extends ConsumerState<FeedbackListPage> {
  @override
  void initState() {
    super.initState();
    // 初始加载
    Future.microtask(
        () => ref.read(feedbackListProvider.notifier).loadFeedbacks());
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(feedbackListProvider);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        title: Text(
          l10n.workspaceViewFeedback,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: theme.textPrimary,
          ),
        ),
        backgroundColor: theme.surface,
        foregroundColor: theme.textPrimary,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: theme.divider,
          ),
        ),
      ),
      body: _buildBody(state, theme, l10n),
    );
  }

  Widget _buildBody(
    FeedbackListState state,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    // 初始加载中
    if (state.isLoading && state.feedbacks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // 加载错误
    if (state.error != null && state.feedbacks.isEmpty) {
      return _buildErrorState(state.error!, theme);
    }

    // 空状态
    if (state.feedbacks.isEmpty) {
      return _buildEmptyState(theme, l10n);
    }

    // 反馈列表
    return RefreshIndicator(
      onRefresh: () => ref.read(feedbackListProvider.notifier).refresh(),
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: state.feedbacks.length + (state.hasMore ? 1 : 0),
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          // 加载更多指示器
          if (index == state.feedbacks.length) {
            // 触发加载更多
            Future.microtask(
                () => ref.read(feedbackListProvider.notifier).loadFeedbacks());
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(),
              ),
            );
          }

          final feedback = state.feedbacks[index];
          return _buildFeedbackItem(context, feedback, theme, l10n);
        },
      ),
    );
  }

  Widget _buildErrorState(String error, AppThemeExtension theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: 64,
              color: theme.textSecondary,
            ),
            const SizedBox(height: 16),
            Text(
              '加载失败',
              style: TextStyle(
                fontSize: 16,
                color: theme.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error,
              style: TextStyle(
                fontSize: 14,
                color: theme.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () =>
                  ref.read(feedbackListProvider.notifier).loadFeedbacks(),
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(AppThemeExtension theme, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 64,
            color: theme.textSecondary,
          ),
          const SizedBox(height: 16),
          Text(
            '暂无反馈',
            style: TextStyle(
              fontSize: 16,
              color: theme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedbackItem(
    BuildContext context,
    FeedbackItem feedback,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    return GestureDetector(
      onTap: () => _showFeedbackDetail(context, feedback, theme, l10n),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 标题行：类型 + 时间
            Row(
              children: [
                _buildTypeChip(feedback, theme, l10n),
                const Spacer(),
                Text(
                  _formatTime(feedback.submittedAt),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 描述（最多2行）
            Text(
              feedback.description,
              style: TextStyle(
                fontSize: 14,
                color: theme.textPrimary,
                height: 1.5,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            // 底部：提交人 + 邮箱
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 14,
                  color: theme.textSecondary,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    feedback.submitterEmail != null
                        ? '${feedback.submitterName} (${feedback.submitterEmail})'
                        : feedback.submitterName,
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeChip(
      FeedbackItem feedback, AppThemeExtension theme, AppLocalizations l10n) {
    String label;
    Color color;

    // 判断是问题反馈还是教学反馈
    if (feedback.teachingType != null) {
      switch (feedback.teachingType!) {
        case TeachingFeedbackType.courseContent:
          label = l10n.teachingFeedbackTypeCourseContent;
          color = const Color(0xFF1890FF);
          break;
        case TeachingFeedbackType.teacherAndTeaching:
          label = l10n.teachingFeedbackTypeTeacherAndTeaching;
          color = const Color(0xFF52C41A);
          break;
        case TeachingFeedbackType.learningEffect:
          label = l10n.teachingFeedbackTypeLearningEffect;
          color = const Color(0xFF722ED1);
          break;
        case TeachingFeedbackType.courseOperation:
          label = l10n.teachingFeedbackTypeCourseOperation;
          color = const Color(0xFFFAAD14);
          break;
        case TeachingFeedbackType.serviceAndSupport:
          label = l10n.teachingFeedbackTypeServiceAndSupport;
          color = const Color(0xFF13C2C2);
          break;
        case TeachingFeedbackType.otherSuggestion:
          label = l10n.teachingFeedbackTypeOtherSuggestion;
          color = const Color(0xFF8C8C8C);
          break;
      }
    } else if (feedback.type != null) {
      switch (feedback.type!) {
        case FeedbackType.bugReport:
          label = l10n.feedbackTypeBug;
          color = const Color(0xFFFF4D4F);
          break;
        case FeedbackType.suggestion:
          label = l10n.feedbackTypeSuggestion;
          color = const Color(0xFF52C41A);
          break;
        case FeedbackType.other:
          label = l10n.feedbackTypeOther;
          color = const Color(0xFF8C8C8C);
          break;
      }
    } else {
      label = '未知类型';
      color = const Color(0xFF8C8C8C);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  String _formatTime(int timestamp) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return '刚刚';
    } else if (difference.inHours < 1) {
      return '${difference.inMinutes}分钟前';
    } else if (difference.inDays < 1) {
      return '${difference.inHours}小时前';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}天前';
    } else {
      return DateFormat('yyyy-MM-dd').format(dateTime);
    }
  }

  void _showFeedbackDetail(
    BuildContext context,
    FeedbackItem feedback,
    AppThemeExtension theme,
    AppLocalizations l10n,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 拖拽指示器
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: theme.divider,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // 标题行：反馈类型
              _buildTypeChip(feedback, theme, l10n),
              const SizedBox(height: 16),
              // 提交人信息
              Row(
                children: [
                  Icon(Icons.person_outline,
                      size: 16, color: theme.textSecondary),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      feedback.submitterEmail != null
                          ? '${feedback.submitterName} (${feedback.submitterEmail})'
                          : feedback.submitterName,
                      style:
                          TextStyle(fontSize: 14, color: theme.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // 提交时间
              Row(
                children: [
                  Icon(Icons.access_time, size: 16, color: theme.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('yyyy-MM-dd HH:mm').format(
                      DateTime.fromMillisecondsSinceEpoch(
                          feedback.submittedAt * 1000),
                    ),
                    style: TextStyle(fontSize: 14, color: theme.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 16),
              // 描述
              Text(
                '反馈内容',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: theme.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                feedback.description,
                style: TextStyle(
                  fontSize: 14,
                  color: theme.textPrimary,
                  height: 1.6,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
