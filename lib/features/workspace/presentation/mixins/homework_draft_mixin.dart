import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../core/core.dart';
import '../../../../shared/services/homework_draft_service.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../../shared/widgets/upload/attachment_upload_widget.dart';

/// 作业草稿管理 Mixin
///
/// 提供作业草稿的加载、保存、恢复功能
/// 需要实现类提供以下接口：
/// - [draftService] 草稿服务
/// - [mounted] 组件是否挂载
/// - [context] 构建上下文
/// - [setState] 状态更新方法
/// - 表单数据的 getter/setter
mixin HomeworkDraftMixin<T extends StatefulWidget> on State<T> {
  /// 子类必须提供草稿服务
  HomeworkDraftService get draftService;

  /// 子类必须提供表单数据访问器
  TextEditingController get nameController;
  String get content;
  set content(String value);
  List<AttachmentInfo> get attachments;
  set attachments(List<AttachmentInfo> value);

  int? get classId;
  set classId(int? value);
  String? get className;
  set className(String? value);
  int? get courseId;
  set courseId(int? value);
  String? get courseName;
  set courseName(String? value);
  int? get chapterId;
  set chapterId(int? value);
  String? get chapterName;
  set chapterName(String? value);
  String? get timezone;
  set timezone(String? value);
  DateTime? get startTime;
  set startTime(DateTime? value);
  DateTime? get endTime;
  set endTime(DateTime? value);
  int? get teacherId;
  set teacherId(int? value);
  String? get teacherName;
  set teacherName(String? value);

  /// 子类需要实现：加载班级相关数据
  void loadClassData(int classId);

  // ========== 草稿管理方法 ==========

  /// 检查并加载草稿
  Future<void> checkAndLoadDraft() async {
    final hasDraft = await draftService.hasHomeworkDraft();
    if (!hasDraft || !mounted) return;

    final useDraft = await _showDraftConfirmDialog();
    if (!mounted) return;

    if (useDraft == true) {
      await loadDraft();
    } else if (useDraft == false) {
      await draftService.clearHomeworkDraft();
    }
  }

  /// 显示草稿确认对话框
  Future<bool?> _showDraftConfirmDialog() async {
    final l10n = AppLocalizations.of(context);
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40),
        child: SizedBox(
          width: 284,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                Text(
                  l10n.draftFound,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 内容
                Text(
                  l10n.draftFoundMessage,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    // 不使用草稿按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(dialogContext).pop(false),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            l10n.dontUseDraft,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 使用草稿按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.of(dialogContext).pop(true),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            l10n.useDraft,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 加载草稿数据
  Future<void> loadDraft() async {
    final draft = await draftService.getHomeworkDraft();
    if (draft == null || !mounted) return;

    setState(() {
      nameController.text = draft.name;
      content = draft.content;
      classId = draft.classId;
      className = draft.className;
      courseId = draft.courseId;
      courseName = draft.courseName;
      chapterId = draft.chapterId;
      chapterName = draft.chapterName;
      timezone = draft.timezone;
      startTime = draft.startTime != null
          ? DateTime.fromMillisecondsSinceEpoch(draft.startTime! * 1000)
          : null;
      endTime = draft.endTime != null
          ? DateTime.fromMillisecondsSinceEpoch(draft.endTime! * 1000)
          : null;
      teacherId = draft.teacherId;
      teacherName = draft.teacherName;
    });

    // 恢复附件
    if (draft.attachments.isNotEmpty) {
      await _restoreAttachments(draft.attachments);
    }

    // 如果有班级数据，加载班级相关的课程和老师
    if (classId != null) {
      loadClassData(classId!);
    }

    if (mounted) {
      AppToast.info(context, AppLocalizations.of(context).draftRestored);
    }
  }

  /// 恢复附件
  Future<void> _restoreAttachments(List<DraftAttachment> draftAttachments) async {
    final validAttachments = <AttachmentInfo>[];

    for (final attachment in draftAttachments) {
      if (attachment.fullpath.isEmpty) continue;

      final isValid = await _checkAttachmentUrl(attachment.fullpath);
      if (isValid) {
        validAttachments.add(AttachmentInfo(
          name: attachment.filename,
          size: attachment.size,
          isUploading: false,
          isUploaded: true,
          uploadedUrl: attachment.fullpath,
          md5: attachment.md5,
        ));
      }
    }

    if (mounted && validAttachments.isNotEmpty) {
      setState(() => attachments = validAttachments);
    }
  }

  /// 检查附件 URL 是否有效
  Future<bool> _checkAttachmentUrl(String url) async {
    try {
      final response = await Dio().head(
        url,
        options: Options(
          sendTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 5),
        ),
      );
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  /// 保存草稿
  Future<void> saveDraft() async {
    final draftAttachments = attachments
        .where((a) => a.isUploaded && a.uploadedUrl != null)
        .map((a) => DraftAttachment(
              filename: a.name,
              fullpath: a.uploadedUrl!,
              size: a.size,
              md5: a.md5,
            ))
        .toList();

    await draftService.saveHomeworkDraft(
      name: nameController.text.trim(),
      content: content,
      classId: classId,
      className: className,
      courseId: courseId,
      courseName: courseName,
      chapterId: chapterId,
      chapterName: chapterName,
      timezone: timezone,
      startTime: startTime != null ? startTime!.millisecondsSinceEpoch ~/ 1000 : null,
      endTime: endTime != null ? endTime!.millisecondsSinceEpoch ~/ 1000 : null,
      teacherId: teacherId,
      teacherName: teacherName,
      attachments: draftAttachments,
    );

    if (mounted) {
      AppToast.success(context, AppLocalizations.of(context).draftSavedSuccess);
    }
  }

  /// 清除草稿
  Future<void> clearDraft() async {
    await draftService.clearHomeworkDraft();
  }
}
