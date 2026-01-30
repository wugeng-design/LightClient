import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../profile/presentation/widgets/feedback/feedback_form_fields.dart';
import '../../domain/repositories/teaching_feedback_repository.dart';

/// 教学反馈页面
///
/// 功能：提交教学反馈，支持选择反馈类型、输入描述、上传截图
class TeachingFeedbackPage extends ConsumerStatefulWidget {
  const TeachingFeedbackPage({super.key});

  @override
  ConsumerState<TeachingFeedbackPage> createState() => _TeachingFeedbackPageState();
}

class _TeachingFeedbackPageState extends ConsumerState<TeachingFeedbackPage> {
  TeachingFeedbackType? _selectedType;
  int? _selectedTypeIndex;
  final _descriptionController = TextEditingController();
  final List<String> _images = []; // 保留用于 API 提交，但暂时不使用
  static const int _maxDescriptionLength = 500;

  bool _isSubmitting = false;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _selectedType != null && _descriptionController.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: theme.background,
      appBar: _buildAppBar(theme, l10n),
      body: SingleChildScrollView(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewPadding.bottom),
        child: Container(
          color: theme.surface,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 反馈类型
              FeedbackFormLabel(
                text: l10n.feedbackType,
                theme: theme,
                isRequired: true,
              ),
              const SizedBox(height: 2),
              FeedbackTypeSelector(
                selectedType: _selectedTypeIndex != null
                    ? [
                        l10n.teachingFeedbackTypeCourseContent,
                        l10n.teachingFeedbackTypeTeacherAndTeaching,
                        l10n.teachingFeedbackTypeLearningEffect,
                        l10n.teachingFeedbackTypeCourseOperation,
                        l10n.teachingFeedbackTypeServiceAndSupport,
                        l10n.teachingFeedbackTypeOtherSuggestion,
                      ][_selectedTypeIndex!]
                    : null,
                placeholder: l10n.pleaseSelect,
                types: [
                  l10n.teachingFeedbackTypeCourseContent,
                  l10n.teachingFeedbackTypeTeacherAndTeaching,
                  l10n.teachingFeedbackTypeLearningEffect,
                  l10n.teachingFeedbackTypeCourseOperation,
                  l10n.teachingFeedbackTypeServiceAndSupport,
                  l10n.teachingFeedbackTypeOtherSuggestion,
                ],
                onTypeSelected: (type) {
                  final types = [
                    l10n.teachingFeedbackTypeCourseContent,
                    l10n.teachingFeedbackTypeTeacherAndTeaching,
                    l10n.teachingFeedbackTypeLearningEffect,
                    l10n.teachingFeedbackTypeCourseOperation,
                    l10n.teachingFeedbackTypeServiceAndSupport,
                    l10n.teachingFeedbackTypeOtherSuggestion,
                  ];
                  final index = types.indexOf(type);
                  setState(() {
                    _selectedTypeIndex = index;
                    _selectedType = TeachingFeedbackType.values[index];
                  });
                },
                theme: theme,
              ),
              const SizedBox(height: 10),

              // 反馈描述
              FeedbackFormLabel(
                text: l10n.feedbackDescription,
                theme: theme,
                isRequired: true,
              ),
              const SizedBox(height: 8),
              _buildDescriptionInput(theme, l10n),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(AppThemeExtension theme, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: theme.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, size: 20, color: theme.textPrimary),
        onPressed: () => context.pop(),
      ),
      centerTitle: true,
      title: Text(
        l10n.teachingFeedbackTitle,
        style: AppTypography.titleMedium.copyWith(
          color: theme.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _canSubmit && !_isSubmitting
              ? _handleSubmit
              : null,
          child: _isSubmitting
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.primary,
                  ),
                )
              : Text(
                  l10n.submit,
                  style: AppTypography.bodyMedium.copyWith(
                    color: _canSubmit && !_isSubmitting
                        ? theme.primary
                        : theme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDescriptionInput(AppThemeExtension theme, AppLocalizations l10n) {
    return Container(
      height: 290,
      decoration: BoxDecoration(
        border: Border.all(color: theme.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Expanded(
            child: TextField(
              controller: _descriptionController,
              maxLines: null,
              maxLength: _maxDescriptionLength,
              decoration: InputDecoration(
                hintText: l10n.teachingFeedbackPlaceholder,
                hintStyle: AppTypography.bodyMedium.copyWith(
                  color: theme.textSecondary,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.all(12),
                counterText: '',
              ),
              style: AppTypography.bodyMedium.copyWith(
                color: theme.textPrimary,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),

          // 底部字数统计
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '${_descriptionController.text.length}/$_maxDescriptionLength',
                  style: AppTypography.labelSmall.copyWith(
                    color: theme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleSubmit() async {
    if (!_canSubmit || _isSubmitting) return;
    final l10n = AppLocalizations.of(context);

    setState(() => _isSubmitting = true);

    try {
      final request = TeachingFeedbackRequest(
        type: _selectedType!,
        description: _descriptionController.text.trim(),
        images: _images,
        logUrl: null,
      );

      // 调用 API 提交教学反馈
      final repository = ref.read(teachingFeedbackRepositoryProvider);
      await repository.submitTeachingFeedback(request);

      if (mounted) {
        AppToast.success(context, l10n.feedbackSubmitSuccess);
        context.pop();
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
