import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../core/core.dart';
import '../../../../core/logging/talker_logger_adapter.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../../shared/domain/repositories/feedback_repository.dart';
import '../../../../shared/services/upload_service.dart';
import '../widgets/feedback/feedback_form_fields.dart';
import '../widgets/feedback/feedback_image_picker.dart';

/// 问题反馈页面
///
/// Figma: node-id=1282-10322
/// 功能：提交问题反馈，支持选择问题类型、输入描述、上传截图
class FeedbackPage extends ConsumerStatefulWidget {
  const FeedbackPage({super.key});

  @override
  ConsumerState<FeedbackPage> createState() => _FeedbackPageState();
}

class _FeedbackPageState extends ConsumerState<FeedbackPage> {
  FeedbackType? _selectedType;
  int? _selectedTypeIndex;
  final _descriptionController = TextEditingController();
  final List<String> _images = [];
  static const int _maxImages = 4;
  static const int _maxDescriptionLength = 500;

  bool _isUploading = false;
  bool _isSubmitting = false;
  bool _includeLog = false;
  String? _logUrl;
  UploadService? _uploadService;

  UploadService get uploadService {
    _uploadService ??= UploadService(
      dio: ref.read(dioProvider),
      baseUrl: AppSettings.uploadServiceBaseUrl,
      allowSelfSignedCert: !kReleaseMode,
    );
    return _uploadService!;
  }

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
              // 问题类型
              FeedbackFormLabel(
                text: l10n.feedbackType,
                theme: theme,
                isRequired: true,
              ),
              const SizedBox(height: 2),
              FeedbackTypeSelector(
                selectedType: _selectedTypeIndex != null
                    ? [
                        l10n.feedbackTypeBug,
                        l10n.feedbackTypeSuggestion,
                        l10n.feedbackTypeOther,
                      ][_selectedTypeIndex!]
                    : null,
                placeholder: l10n.pleaseSelect,
                types: [
                  l10n.feedbackTypeBug,
                  l10n.feedbackTypeSuggestion,
                  l10n.feedbackTypeOther,
                ],
                onTypeSelected: (type) {
                  final types = [
                    l10n.feedbackTypeBug,
                    l10n.feedbackTypeSuggestion,
                    l10n.feedbackTypeOther,
                  ];
                  final index = types.indexOf(type);
                  setState(() {
                    _selectedTypeIndex = index;
                    _selectedType = FeedbackType.values[index];
                  });
                },
                theme: theme,
              ),
              const SizedBox(height: 10),

              // 问题描述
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
        l10n.feedbackTitle,
        style: AppTypography.titleMedium.copyWith(
          color: theme.textPrimary,
          fontWeight: FontWeight.w500,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _canSubmit && !_isUploading && !_isSubmitting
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
                    color: _canSubmit && !_isUploading && !_isSubmitting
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
                hintText: l10n.feedbackPlaceholder,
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

          // 图片上传区域
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FeedbackImagePicker(
                  images: _images,
                  maxImages: _maxImages,
                  isUploading: _isUploading,
                  onPickImage: _pickImage,
                  onRemoveImage: (url) => setState(() => _images.remove(url)),
                  theme: theme,
                ),
                const SizedBox(height: 8),

                FeedbackLogOption(
                  includeLog: _includeLog,
                  onChanged: (value) => setState(() => _includeLog = value),
                  labelText: l10n.feedbackIncludeLog,
                  theme: theme,
                ),
                const SizedBox(height: 8),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_images.length}/$_maxImages',
                      style: AppTypography.labelSmall.copyWith(
                        color: theme.textSecondary,
                      ),
                    ),
                    Text(
                      '${_descriptionController.text.length}/$_maxDescriptionLength',
                      style: AppTypography.labelSmall.copyWith(
                        color: theme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    if (_isUploading) return;
    final l10n = AppLocalizations.of(context);

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) return;

      final file = File(result.files.first.path!);
      setState(() => _isUploading = true);

      final uploadResult = await uploadService.uploadImage(file);

      if (uploadResult.success) {
        setState(() => _images.add(uploadResult.url));
        if (mounted) {
          AppToast.success(context, l10n.imageUploadSuccess);
        }
      } else {
        if (mounted) {
          AppToast.error(context, uploadResult.error ?? l10n.imageUploadFailed);
        }
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _collectAndUploadLog() async {
    final l10n = AppLocalizations.of(context);
    try {
      if (mounted) {
        AppToast.info(context, l10n.exportingLogs);
      }

      final zipPath = await TalkerLoggerAdapter.exportLogs();
      if (zipPath == null) throw Exception(l10n.logExportFailed);

      final logFile = File(zipPath);

      if (mounted) {
        AppToast.info(context, l10n.uploadingLogs);
      }

      final uploadResult = await uploadService.uploadLog(logFile);

      if (uploadResult.success) {
        setState(() => _logUrl = uploadResult.md5);
        if (mounted) {
          AppToast.success(context, l10n.logUploadSuccess);
        }
        try {
          await logFile.delete();
        } catch (e) {
          debugPrint('Failed to delete temp log file: $e');
        }
      } else {
        throw Exception(uploadResult.error ?? l10n.logUploadFailed);
      }
    } catch (e) {
      if (mounted) {
        AppToast.warning(context, e.toString().replaceFirst('Exception: ', ''));
      }
      setState(() => _includeLog = false);
    }
  }

  Future<void> _handleSubmit() async {
    if (!_canSubmit || _isSubmitting) return;
    final l10n = AppLocalizations.of(context);

    setState(() => _isSubmitting = true);

    try {
      if (_includeLog && _logUrl == null) {
        await _collectAndUploadLog();
      }

      final request = FeedbackRequest(
        type: _selectedType!,
        description: _descriptionController.text.trim(),
        images: _images,
        logUrl: _logUrl,
      );

      final feedbackRepository = ref.read(feedbackRepositoryProvider);
      await feedbackRepository.submitFeedback(request);
      debugPrint('Feedback submitted');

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
