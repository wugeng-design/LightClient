import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/app_constants.dart';
import '../../../../core/config/app_settings.dart';
import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/utils/timezone_utils.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../../shared/widgets/upload/attachment_upload_widget.dart';
import '../../../../shared/services/upload_service.dart';
import '../../../../shared/services/homework_draft_service.dart';
import '../mixins/homework_draft_mixin.dart';
import '../widgets/homework_form_widgets.dart';
import '../widgets/homework_pickers.dart';
import '../widgets/class_selector_panel.dart';
import 'fullscreen_editor_page.dart';
import 'homework_detail_page.dart';

/// 新建作业页面
///
/// 基于 Figma 设计稿 (1295:13868)
class CreateHomeworkPage extends ConsumerStatefulWidget {
  const CreateHomeworkPage({super.key});

  @override
  ConsumerState<CreateHomeworkPage> createState() => _CreateHomeworkPageState();
}

class _CreateHomeworkPageState extends ConsumerState<CreateHomeworkPage>
    with HomeworkDraftMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  String _content = '';
  List<AttachmentInfo> _attachments = [];
  late final UploadService _uploadService;
  late final HomeworkDraftService _draftService;

  // 表单数据 - 只存储 ID 和显示名称
  int? _classId;
  String? _className;
  int? _courseId;
  String? _courseName;
  int? _chapterId;
  String? _chapterName;
  String? _timezone; // 时区 ID (如 Asia/Shanghai)
  String? _timezoneDisplayName; // 时区显示名称 (如 UTC+8 北京/上海)
  DateTime? _startTime;
  DateTime? _endTime;
  int? _teacherId;
  String? _teacherName;

  // 动态数据（从 API 获取）
  List<Course> _courses = [];
  List<Chapter> _chapters = [];
  List<MemberInfo> _teachers = [];

  bool _isLoading = false;

  // ========== HomeworkDraftMixin 接口实现 ==========

  @override
  HomeworkDraftService get draftService => _draftService;

  @override
  TextEditingController get nameController => _nameController;

  @override
  String get content => _content;
  @override
  set content(String value) => _content = value;

  @override
  List<AttachmentInfo> get attachments => _attachments;
  @override
  set attachments(List<AttachmentInfo> value) => _attachments = value;

  @override
  int? get classId => _classId;
  @override
  set classId(int? value) => _classId = value;

  @override
  String? get className => _className;
  @override
  set className(String? value) => _className = value;

  @override
  int? get courseId => _courseId;
  @override
  set courseId(int? value) => _courseId = value;

  @override
  String? get courseName => _courseName;
  @override
  set courseName(String? value) => _courseName = value;

  @override
  int? get chapterId => _chapterId;
  @override
  set chapterId(int? value) => _chapterId = value;

  @override
  String? get chapterName => _chapterName;
  @override
  set chapterName(String? value) => _chapterName = value;

  @override
  String? get timezone => _timezone;
  @override
  set timezone(String? value) => _timezone = value;

  @override
  DateTime? get startTime => _startTime;
  @override
  set startTime(DateTime? value) => _startTime = value;

  @override
  DateTime? get endTime => _endTime;
  @override
  set endTime(DateTime? value) => _endTime = value;

  @override
  int? get teacherId => _teacherId;
  @override
  set teacherId(int? value) => _teacherId = value;

  @override
  String? get teacherName => _teacherName;
  @override
  set teacherName(String? value) => _teacherName = value;

  @override
  void loadClassData(int classId) => _loadClassData(classId);

  // ========== 生命周期 ==========

  @override
  void initState() {
    super.initState();
    _uploadService = UploadService(
      dio: ref.read(dioProvider),
      baseUrl: AppSettings.uploadServiceBaseUrl,
      allowSelfSignedCert: !kReleaseMode, // 非 Release 模式允许自签名证书
    );
    _draftService = ref.read(homeworkDraftServiceProvider);
    // 延迟初始化，等待 context 可用
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // 自动设置用户默认时区（需要 context 获取本地化）
      final l10n = AppLocalizations.of(context);
      final currentTimezone = TimezoneUtils.getCurrentTimezone(l10n);
      setState(() {
        _timezone = currentTimezone.id;
        _timezoneDisplayName = currentTimezone.displayName;
      });
      checkAndLoadDraft(); // 使用 mixin 提供的方法
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // ========== 数据加载 ==========

  Future<void> _loadClassData(int classId) async {
    debugPrint('🔍 [CreateHomework] _loadClassData 开始加载 classId=$classId');
    try {
      final classRepo = ref.read(classRepositoryProvider);
      final results = await Future.wait([
        classRepo.getClassCourses(classId: classId),
        classRepo.getClassMembers(classId: classId),
      ]);

      final courses = results[0] as List<Course>;
      final members = results[1] as ClassMembers;

      debugPrint('🔍 [CreateHomework] API 返回: courses=${courses.length}个, teachers=${members.seniorTeachers.length + members.teachers.length}个');
      for (final course in courses) {
        debugPrint('  📚 课程: id=${course.id}, name=${course.name}');
      }

      if (mounted) {
        setState(() {
          _courses = courses;
          _teachers = [...members.seniorTeachers, ...members.teachers];
        });
        debugPrint('🔍 [CreateHomework] setState 完成, _courses.length=${_courses.length}');
      }
    } catch (e, stack) {
      debugPrint('❌ [CreateHomework] 加载班级数据失败: $e');
      debugPrint('$stack');
      if (mounted) {
        AppToast.error(context, AppLocalizations.of(context).loadClassDataFailed);
      }
    }
  }

  Future<void> _loadCourseChapters(int courseId) async {
    try {
      final courseRepo = ref.read(courseRepositoryProvider);
      final courseDetail = await courseRepo.getCourseDetail(courseId: courseId);

      if (mounted) {
        setState(() => _chapters = courseDetail.chapters ?? []);
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, AppLocalizations.of(context).loadChaptersFailed);
      }
    }
  }

  // ========== 选择器操作 ==========

  Future<void> _selectClass() async {
    final result = await ClassSelectorPanel.show(
      context,
      selectedClassId: _classId,
    );

    if (result != null && result.id != _classId) {
      setState(() {
        _classId = result.id;
        _className = result.name;
        // 清空依赖班级的数据
        _courseId = null;
        _courseName = null;
        _chapterId = null;
        _chapterName = null;
        _teacherId = null;
        _teacherName = null;
        _courses = [];
        _chapters = [];
        _teachers = [];
      });
      _loadClassData(result.id);
    }
  }

  void _selectCourse() {
    final l10n = AppLocalizations.of(context);
    debugPrint('🔍 [CreateHomework] _selectCourse 被调用, _classId=$_classId, _courses.length=${_courses.length}');
    if (_classId == null) {
      AppToast.warning(context, l10n.pleaseSelectClassFirst);
      return;
    }
    if (_courses.isEmpty) {
      debugPrint('⚠️ [CreateHomework] _courses 为空，显示警告');
      AppToast.warning(context, l10n.noCoursesInClass);
      return;
    }

    HomeworkPickerHelper.showCoursePicker(
      context: context,
      courses: _courses,
      selectedId: _courseId,
      onSelect: (course) {
        setState(() {
          _courseId = course.id;
          _courseName = course.name;
          _chapterId = null;
          _chapterName = null;
          _chapters = [];
        });
        Navigator.pop(context);
        _loadCourseChapters(course.id);
      },
    );
  }

  void _selectChapter() {
    final l10n = AppLocalizations.of(context);
    if (_courseId == null) {
      AppToast.warning(context, l10n.pleaseSelectCourseFirst);
      return;
    }
    if (_chapters.isEmpty) {
      AppToast.warning(context, l10n.noChaptersInCourse);
      return;
    }

    HomeworkPickerHelper.showChapterPicker(
      context: context,
      chapters: _chapters,
      selectedId: _chapterId,
      onSelect: (chapter) {
        setState(() {
          _chapterId = chapter.id;
          _chapterName = chapter.name;
        });
        Navigator.pop(context);
      },
    );
  }


  void _selectTeacher() {
    final l10n = AppLocalizations.of(context);
    if (_classId == null) {
      AppToast.warning(context, l10n.pleaseSelectClassFirst);
      return;
    }
    if (_teachers.isEmpty) {
      AppToast.warning(context, l10n.noTeachersInClass);
      return;
    }

    HomeworkPickerHelper.showTeacherPicker(
      context: context,
      teachers: _teachers,
      selectedId: _teacherId,
      onSelect: (teacher) {
        setState(() {
          _teacherId = teacher.id;
          _teacherName = teacher.nickname;
        });
        Navigator.pop(context);
      },
    );
  }

  void _selectTimezone() {
    final l10n = AppLocalizations.of(context);
    final timezones = TimezoneUtils.getCommonTimezones(l10n);

    HomeworkPickerHelper.showTimezonePicker(
      context: context,
      title: l10n.selectTimezone,
      timezones: timezones,
      selectedId: _timezone,
      onSelect: (timezone) {
        setState(() {
          _timezone = timezone.id;
          _timezoneDisplayName = timezone.displayName;
        });
        Navigator.pop(context);
      },
    );
  }

  Future<void> _selectDateTime({required bool isStart}) async {
    final result = await HomeworkPickerHelper.selectDateTime(
      context: context,
      initialDateTime: isStart ? _startTime : _endTime,
    );

    if (result != null && mounted) {
      setState(() {
        if (isStart) {
          _startTime = result;
        } else {
          _endTime = result;
        }
      });
    }
  }

  Future<void> _openContentEditor() async {
    final l10n = AppLocalizations.of(context);
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => FullscreenEditorPage(
          title: l10n.courseContent,
          uploadBizType: UploadBizType.homework,
          initialContent: _content,
          hint: l10n.enterCourseContent,
        ),
      ),
    );
    if (result != null) {
      setState(() => _content = result);
    }
  }

  // ========== 提交操作 ==========

  void _preview() {
    final l10n = AppLocalizations.of(context);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HomeworkDetailPage.preview(
          title: _nameController.text.trim().isNotEmpty
              ? _nameController.text.trim()
              : l10n.untitledAssignment,
          courseName: _courseName,
          chapter: _chapterName,
          content: _content,
          teachers: _teacherName,
          startTime: _startTime,
          endTime: _endTime,
          attachments: _attachments,
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    // 验证必填字段
    final validationError = _validateForm();
    if (validationError != null) {
      AppToast.warning(context, validationError);
      return;
    }

    if (_attachments.any((a) => a.isUploading)) {
      final l10n = AppLocalizations.of(context);
      AppToast.warning(context, l10n.waitForUpload);
      return;
    }

    setState(() => _isLoading = true);

    try {
      final attachments = _attachments
          .where((a) => a.isUploaded && a.uploadedUrl != null)
          .map((a) => Attachment(
                filename: a.name,
                fullpath: a.uploadedUrl!,
                size: a.size,
                md5: a.md5 ?? '',
              ))
          .toList();

      final lessonRepo = ref.read(lessonRepositoryProvider);
      await lessonRepo.createAssignment(
        classId: _classId!,
        courseId: _courseId!,
        name: _nameController.text.trim(),
        chapterId: _chapterId!,
        content: _content,
        // 根据用户选择的时区转换为 UTC 秒级时间戳
        startTime: TimezoneUtils.convertToUtcSeconds(_startTime!, _timezone!),
        endTime: TimezoneUtils.convertToUtcSeconds(_endTime!, _timezone!),
        teacherId: _teacherId!,
        attachments: attachments.isNotEmpty ? attachments : null,
      );

      await clearDraft(); // 使用 mixin 提供的方法

      if (!mounted) return;

      final l10n = AppLocalizations.of(context);
      AppToast.success(context, l10n.homeworkCreateSuccess);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        final errorMsg = e.toString().replaceFirst('Exception: ', '');
        AppToast.error(context, l10n.homeworkCreateFailed(errorMsg));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String? _validateForm() {
    final l10n = AppLocalizations.of(context);
    if (_classId == null) return l10n.pleaseSelectClass;
    if (_courseId == null) return l10n.pleaseSelectCourse;
    if (_chapterId == null) return l10n.pleaseSelectChapter;
    if (_timezone == null) return l10n.pleaseSelectTimezone;
    if (_startTime == null || _endTime == null) return l10n.pleaseSelectCourseTime;
    if (_teacherId == null) return l10n.pleaseSelectTeacher;
    return null;
  }

  // ========== UI 构建 ==========

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: HomeworkFormColors.background,
      appBar: _buildAppBar(l10n),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(child: _buildFormContent(l10n)),
            _buildBottomButtons(l10n),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(AppLocalizations l10n) {
    return AppBar(
      title: Text(
        l10n.workspaceNewHomework,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w500,
          color: HomeworkFormColors.textDark,
        ),
      ),
      backgroundColor: Colors.white,
      foregroundColor: HomeworkFormColors.textDark,
      elevation: 0,
      centerTitle: true,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios, size: 20),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        TextButton(
          onPressed: saveDraft,
          child: Text(
            l10n.saveDraft,
            style: const TextStyle(fontSize: 15, color: HomeworkFormColors.primaryBlue),
          ),
        ),
      ],
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: HomeworkFormColors.dividerColor),
      ),
    );
  }

  Widget _buildFormContent(AppLocalizations l10n) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              HomeworkFormSelectorRow(
                label: l10n.relatedClass,
                value: _className,
                placeholder: l10n.pleaseSelect,
                onTap: _selectClass,
                isRequired: true,
                showDivider: true,
              ),
              HomeworkFormSelectorRow(
                label: l10n.relatedCourse,
                value: _courseName,
                placeholder: l10n.pleaseSelect,
                onTap: _selectCourse,
                isRequired: true,
                showDivider: true,
              ),
              HomeworkFormInputRow(
                label: l10n.assignmentName,
                controller: _nameController,
                placeholder: l10n.enterAssignmentName,
                isRequired: true,
                showDivider: true,
              ),
              HomeworkFormSelectorRow(
                label: l10n.relatedChapter,
                value: _chapterName,
                placeholder: l10n.pleaseSelect,
                onTap: _selectChapter,
                isRequired: true,
                showDivider: true,
              ),
              HomeworkFormSelectorRow(
                label: l10n.courseContent,
                value: _content.isNotEmpty ? l10n.edited : null,
                placeholder: l10n.enterCourseContent,
                onTap: _openContentEditor,
                showDivider: true,
              ),
              HomeworkFormSelectorRow(
                label: l10n.timezone,
                value: _timezoneDisplayName,
                placeholder: l10n.pleaseSelect,
                onTap: _selectTimezone,
                isRequired: true,
                showDivider: true,
              ),
              HomeworkFormTimeRow(
                label: l10n.courseTime,
                startTime: _startTime,
                endTime: _endTime,
                onStartTap: () => _selectDateTime(isStart: true),
                onEndTap: () => _selectDateTime(isStart: false),
                isRequired: true,
                showDivider: true,
              ),
              HomeworkFormSelectorRow(
                label: l10n.selectTeacher,
                value: _teacherName,
                placeholder: l10n.pleaseSelect,
                onTap: _selectTeacher,
                showDivider: true,
              ),
              HomeworkFormAttachmentRow(
                label: l10n.homeworkAttachments,
                uploadService: _uploadService,
                maxFiles: AppLimits.maxHomeworkAttachments,
                onFilesChanged: (files) => setState(() => _attachments = files),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _buildBottomButtons(AppLocalizations l10n) {
    // 获取底部安全区域高度
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomPadding),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: HomeworkFormColors.dividerColor)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _preview,
              style: OutlinedButton.styleFrom(
                foregroundColor: HomeworkFormColors.primaryBlue,
                side: const BorderSide(color: HomeworkFormColors.primaryBlue),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: Text(
                l10n.preview,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton(
              onPressed: _isLoading ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: HomeworkFormColors.primaryBlue,
                foregroundColor: Colors.white,
                disabledBackgroundColor: HomeworkFormColors.primaryBlue.withValues(alpha: 0.6),
                padding: const EdgeInsets.symmetric(vertical: 14),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      l10n.save,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
