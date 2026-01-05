import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/core.dart';
import '../../../../shared/domain/repositories/feedback_repository.dart';
import '../../domain/entities/feedback_item.dart';
import '../../domain/repositories/teaching_feedback_repository.dart';

/// 查看反馈列表页面
///
/// 功能：管理员和大使查看所有用户提交的反馈
class FeedbackListPage extends ConsumerStatefulWidget {
  const FeedbackListPage({super.key});

  @override
  ConsumerState<FeedbackListPage> createState() => _FeedbackListPageState();
}

class _FeedbackListPageState extends ConsumerState<FeedbackListPage> {
  // 模拟数据 - 等待后端接口
  final List<FeedbackItem> _mockFeedbacks = [
    FeedbackItem(
      id: 1,
      teachingType: TeachingFeedbackType.courseContent,
      description: '希望课程内容能够更加深入一些，特别是关于Flutter状态管理的部分，建议增加更多实战案例。',
      submitterName: '张三',
      submittedAt: DateTime.now().subtract(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
      images: [],
      status: FeedbackStatus.pending,
    ),
    FeedbackItem(
      id: 2,
      teachingType: TeachingFeedbackType.teacherAndTeaching,
      description: '老师讲解很清晰，但是课程节奏有点快，希望能够在关键知识点处放慢速度。',
      submitterName: '李四',
      submittedAt: DateTime.now().subtract(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
      images: ['https://example.com/image1.jpg'],
      status: FeedbackStatus.processing,
    ),
    FeedbackItem(
      id: 3,
      teachingType: TeachingFeedbackType.learningEffect,
      description: '通过这门课程学到了很多实用的技能，现在可以独立开发简单的应用了，非常感谢！',
      submitterName: '王五',
      submittedAt: DateTime.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch ~/ 1000,
      images: [],
      status: FeedbackStatus.completed,
    ),
    FeedbackItem(
      id: 4,
      teachingType: TeachingFeedbackType.courseOperation,
      description: '课程视频播放有时候会卡顿，希望能够优化一下视频加载速度。',
      submitterName: '赵六',
      submittedAt: DateTime.now().subtract(const Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
      images: [],
      status: FeedbackStatus.processing,
    ),
    FeedbackItem(
      id: 5,
      teachingType: TeachingFeedbackType.serviceAndSupport,
      description: '客服响应很及时，遇到问题都能快速解决，服务态度很好！',
      submitterName: '孙七',
      submittedAt: DateTime.now().subtract(const Duration(days: 5)).millisecondsSinceEpoch ~/ 1000,
      images: [],
      status: FeedbackStatus.completed,
    ),
    FeedbackItem(
      id: 6,
      teachingType: TeachingFeedbackType.otherSuggestion,
      description: '建议增加课程配套的练习题，这样可以更好地巩固所学知识。',
      submitterName: '周八',
      submittedAt: DateTime.now().subtract(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000,
      images: [],
      status: FeedbackStatus.pending,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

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
      body: _mockFeedbacks.isEmpty
          ? _buildEmptyState(theme, l10n)
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _mockFeedbacks.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final feedback = _mockFeedbacks[index];
                return _buildFeedbackItem(context, feedback, theme, l10n);
              },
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
            // 标题行：类型 + 状态
            Row(
              children: [
                _buildTypeChip(feedback, theme, l10n),
                const SizedBox(width: 8),
                _buildStatusChip(feedback.status, theme),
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
            // 底部：提交人 + 图片数量
            Row(
              children: [
                Icon(
                  Icons.person_outline,
                  size: 14,
                  color: theme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  feedback.submitterName,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.textSecondary,
                  ),
                ),
                if (feedback.images.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  Icon(
                    Icons.image_outlined,
                    size: 14,
                    color: theme.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${feedback.images.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.textSecondary,
                    ),
                  ),
                ],
                if (feedback.logUrl != null) ...[
                  const SizedBox(width: 12),
                  Icon(
                    Icons.bug_report_outlined,
                    size: 14,
                    color: theme.textSecondary,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeChip(FeedbackItem feedback, AppThemeExtension theme, AppLocalizations l10n) {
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

  Widget _buildStatusChip(FeedbackStatus status, AppThemeExtension theme) {
    String label;
    Color color;
    switch (status) {
      case FeedbackStatus.pending:
        label = '待处理';
        color = const Color(0xFFFAAD14);
        break;
      case FeedbackStatus.processing:
        label = '处理中';
        color = const Color(0xFF1890FF);
        break;
      case FeedbackStatus.completed:
        label = '已完成';
        color = const Color(0xFF52C41A);
        break;
      case FeedbackStatus.closed:
        label = '已关闭';
        color = const Color(0xFF8C8C8C);
        break;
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
              // 标题行
              Row(
                children: [
                  _buildTypeChip(feedback, theme, l10n),
                  const SizedBox(width: 8),
                  _buildStatusChip(feedback.status, theme),
                ],
              ),
              const SizedBox(height: 16),
              // 提交人和时间
              Row(
                children: [
                  Icon(Icons.person_outline, size: 16, color: theme.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    feedback.submitterName,
                    style: TextStyle(fontSize: 14, color: theme.textSecondary),
                  ),
                  const SizedBox(width: 16),
                  Icon(Icons.access_time, size: 16, color: theme.textSecondary),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('yyyy-MM-dd HH:mm').format(
                      DateTime.fromMillisecondsSinceEpoch(feedback.submittedAt * 1000),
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
                '问题描述',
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
              // 图片（如果有）
              if (feedback.images.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  '相关图片',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: theme.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: feedback.images.map((url) {
                    return Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: theme.divider,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.image),
                    );
                  }).toList(),
                ),
              ],
              // 日志（如果有）
              if (feedback.logUrl != null) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(Icons.bug_report_outlined, size: 16, color: theme.textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      '已附带日志文件',
                      style: TextStyle(fontSize: 14, color: theme.textSecondary),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
