import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/core.dart';
import '../../../../shared/di/shared_dependency_injection.dart';
import '../../../../shared/utils/file_utils.dart';
import '../../../../shared/widgets/common/file_type_icon.dart';
import '../../../../shared/widgets/content/html_content_widget.dart';
import '../../../../shared/widgets/media/attachment_viewer_page.dart';
import '../../../../shared/widgets/upload/attachment_upload_widget.dart';
import '../../../im_v2/presentation/services/im_navigation_service.dart';

/// 作业详情页面
///
/// 基于 Figma 设计稿 (1432:2400)
///
/// 两种使用场景：
/// 1. 预览模式（isPreviewMode=true）：新建作业时的预览，底部按钮不可点击
/// 2. 详情模式（isPreviewMode=false）：学生查看作业详情，可交作业
///
/// 使用示例：
/// ```dart
/// // 预览模式 - 从新建作业页跳转
/// HomeworkDetailPage.preview(
///   title: '作业名称',
///   courseName: '课程名',
///   // ...
/// )
///
/// // 详情模式 - 从作业列表跳转（推荐使用 classBareJid 自动跳转群聊）
/// HomeworkDetailPage(
///   title: '作业名称',
///   courseName: '课程名',
///   classBareJid: lesson.classBareJid,
///   className: lesson.className,
///   // ...
/// )
/// ```
class HomeworkDetailPage extends ConsumerWidget {
  const HomeworkDetailPage({
    super.key,
    required this.title,
    this.courseName,
    this.chapter,
    this.content,
    this.teachers,
    this.startTime,
    this.endTime,
    this.attachments = const [],
    this.isPreviewMode = false,
    this.showAllCoursesButton = true,
    this.classBareJid,
    this.className,
    this.onSubmitHomework,
    this.showSubmitButton = true,
  });

  /// 预览模式构造器 - 用于新建作业预览
  const HomeworkDetailPage.preview({
    super.key,
    required this.title,
    this.courseName,
    this.chapter,
    this.content,
    this.teachers,
    this.startTime,
    this.endTime,
    this.attachments = const [],
  })  : isPreviewMode = true,
        showAllCoursesButton = false,
        showSubmitButton = false,
        classBareJid = null,
        className = null,
        onSubmitHomework = null;

  /// 作业标题
  final String title;

  /// 课程名称
  final String? courseName;

  /// 所属章节
  final String? chapter;

  /// 课程内容（HTML 或纯文本）
  final String? content;

  /// 老师列表
  final String? teachers;

  /// 开始时间
  final DateTime? startTime;

  /// 结束时间
  final DateTime? endTime;

  /// 附件列表
  final List<AttachmentInfo> attachments;

  /// 是否为预览模式（预览模式下交作业按钮不可点击）
  final bool isPreviewMode;

  /// 是否显示"全部课程"按钮
  final bool showAllCoursesButton;

  /// 班级 XMPP bareJid（用于跳转群聊）
  final String? classBareJid;

  /// 班级名称
  final String? className;

  /// 交作业回调（可选，如果不提供且有 classBareJid 则自动跳转群聊）
  final VoidCallback? onSubmitHomework;

  /// 是否显示"交作业"按钮（默认 true，设为 false 时只显示提示文字）
  final bool showSubmitButton;

  // Figma 设计稿颜色 (1432:2400)
  static const _textDark = Color(0xFF222222);
  static const _textSecondary = Color(0xFF999999);
  static const _primaryBlue = Color(0xFF166FFF);
  static const _purple = Color(0xFF9216FF);
  static const _background = Color(0xFFF6F7FB);
  static const _dividerColor = Color(0xFFF2F2F2);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w500,
            color: _textDark,
          ),
        ),
        backgroundColor: Colors.white,
        foregroundColor: _textDark,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (showAllCoursesButton)
            TextButton(
              onPressed: () {
                // TODO: 跳转到全部课程
              },
              child: Text(
                AppLocalizations.of(context).allCourses,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  color: _primaryBlue,
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _dividerColor),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  // 作业信息卡片
                  _buildInfoCard(context),
                  const SizedBox(height: 16),
                  // 附件列表
                  if (attachments.isNotEmpty) _buildAttachmentList(context, ref),
                ],
              ),
            ),
          ),
          // 底部提示和按钮
          _buildBottomSection(context, ref),
        ],
      ),
    );
  }

  /// 作业信息卡片
  Widget _buildInfoCard(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行：标签 + 作业名称
          _buildTitleRow(context),
          const SizedBox(height: 8),
          // 时间范围
          _buildDateRange(),
          const SizedBox(height: 16),
          // 分隔线
          Container(height: 1, color: _dividerColor),
          const SizedBox(height: 16),
          // 课程名称 + 所属章节
          _buildCourseAndChapter(l10n),
          const SizedBox(height: 16),
          // 课程内容
          _buildContentSection(l10n),
          const SizedBox(height: 16),
          // 老师
          _buildTeacherSection(l10n),
        ],
      ),
    );
  }

  /// 标题行
  Widget _buildTitleRow(BuildContext context) {
    return Row(
      children: [
        // 紫色标签
        Container(
          width: 48,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: const BoxDecoration(
            color: _purple,
            borderRadius: BorderRadius.only(
              topRight: Radius.circular(6),
              bottomLeft: Radius.circular(6),
            ),
          ),
          child: Text(
            AppLocalizations.of(context).lessonTypeAssignment,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(width: 8),
        // 作业名称
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: _textDark,
            ),
          ),
        ),
      ],
    );
  }

  /// 时间范围
  Widget _buildDateRange() {
    String formatDate(DateTime? date) {
      if (date == null) return '-';
      return '${date.year}年${date.month}月${date.day}日';
    }

    return Text(
      '${formatDate(startTime)} - ${formatDate(endTime)}',
      style: const TextStyle(
        fontSize: 13,
        color: _textSecondary,
      ),
    );
  }

  /// 课程名称 + 所属章节
  Widget _buildCourseAndChapter(AppLocalizations l10n) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 课程名称
        Expanded(
          child: _buildInfoItem(l10n.courseName, courseName ?? '-'),
        ),
        // 所属章节
        Expanded(
          child: _buildInfoItem(l10n.relatedChapter, chapter ?? '-'),
        ),
      ],
    );
  }

  /// 课程内容
  Widget _buildContentSection(AppLocalizations l10n) {
    final hasContent = content != null && content!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.courseContent,
          style: const TextStyle(
            fontSize: 12,
            color: _textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        if (hasContent)
          HtmlContentWidget(content: content!)
        else
          const Text(
            '-',
            style: TextStyle(
              fontSize: 13,
              color: _textDark,
              height: 1.5,
            ),
          ),
      ],
    );
  }

  /// 老师
  Widget _buildTeacherSection(AppLocalizations l10n) {
    return _buildInfoItem(l10n.teacher, teachers ?? '-');
  }

  /// 信息项
  Widget _buildInfoItem(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            color: _textDark,
          ),
        ),
      ],
    );
  }

  /// 附件列表
  Widget _buildAttachmentList(BuildContext context, WidgetRef ref) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < attachments.length; i++) ...[
            _buildAttachmentItem(context, ref, attachments[i]),
            if (i < attachments.length - 1)
              Container(height: 1, color: _dividerColor),
          ],
        ],
      ),
    );
  }

  /// 附件项
  Widget _buildAttachmentItem(BuildContext context, WidgetRef ref, AttachmentInfo attachment) {
    return InkWell(
      onTap: () => _openAttachment(context, ref, attachment),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              // 文件图标
              _buildFileIcon(attachment.name),
              const SizedBox(width: 12),
              // 文件信息
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      attachment.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: _textDark,
                        height: 1.6,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      formatFileSize(attachment.size),
                      style: const TextStyle(
                        fontSize: 13,
                        color: _textSecondary,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              // 箭头
              const Icon(
                Icons.chevron_right,
                color: Color(0xFF666666),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 文件图标
  Widget _buildFileIcon(String fileName) {
    return FileTypeIcon.fromFileName(fileName, size: 28);
  }

  /// 底部区域
  ///
  /// 角色判断：
  /// - 老师/管理员：不显示提示文字和按钮
  /// - 学员：显示提示文字和按钮
  /// - 预览模式：显示但按钮禁用
  Widget _buildBottomSection(BuildContext context, WidgetRef ref) {
    // 角色判断：老师/管理员/大使不显示底部区域
    final user = ref.watch(currentUserProvider);
    final isTeacherOrAdmin =
        (user?.isTeacher ?? false) || (user?.isAdmin ?? false) || (user?.isSeniorTeacher ?? false);

    // 老师/管理员不显示底部提示和按钮
    if (isTeacherOrAdmin && !isPreviewMode) {
      return const SizedBox.shrink();
    }

    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(30, 16, 30, 16 + bottomPadding),
      color: _background,
      child: Column(
        children: [
          // 提示文字
          Text(
            l10n.goToChatToSubmit,
            style: const TextStyle(
              fontSize: 12,
              color: _textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          // 交作业按钮
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: isPreviewMode
                  ? null
                  : () => _handleSubmitHomework(context, ref),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primaryBlue,
                disabledBackgroundColor: const Color(0xFFCCCCCC),
                disabledForegroundColor: Colors.white,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              child: Text(
                l10n.submitAssignment,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 打开附件
  Future<void> _openAttachment(BuildContext context, WidgetRef ref, AttachmentInfo attachment) async {
    // 显示加载对话框
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    final l10n = AppLocalizations.of(context);
    try {
      final md5 = attachment.md5;
      if (md5 == null || md5.isEmpty) {
        throw Exception(l10n.fileInfoIncomplete);
      }

      // 使用 provider 获取 service，预先验证能获取到 access-url
      final fileAccessService = ref.read(fileAccessServiceProvider);
      await fileAccessService.getAccessUrl(
        attachment.uploadedUrl ?? '',
        md5: md5,
      );

      // 关闭加载对话框
      if (context.mounted) Navigator.pop(context);

      // 获取到 access-url 后直接进入预览页面
      // 注意：不使用 HEAD 请求验证，因为 presigned URL 的签名是针对 GET 方法的
      if (context.mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AttachmentViewerPage(
              url: attachment.uploadedUrl ?? '',
              filename: attachment.name,
              fileSize: attachment.size,
              md5: attachment.md5,
            ),
          ),
        );
      }
    } catch (e) {
      // 关闭加载对话框
      if (context.mounted) Navigator.pop(context);

      // 显示错误提示
      if (context.mounted) {
        String errorMsg = l10n.loadFailed;
        if (e.toString().contains('thumbnail processing') ||
            e.toString().contains('please wait')) {
          errorMsg = l10n.fileProcessing;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(errorMsg)),
        );
      }
    }
  }

  /// 处理交作业操作
  Future<void> _handleSubmitHomework(BuildContext context, WidgetRef ref) async {
    // 优先使用自定义回调
    if (onSubmitHomework != null) {
      onSubmitHomework!();
      return;
    }

    // 否则跳转到班级群聊
    final l10n = AppLocalizations.of(context);
    await ImNavigationService.openGroupChat(
      context: context,
      ref: ref,
      groupBareJid: classBareJid,
      groupName: className ?? courseName ?? l10n.classGroupChat,
    );
  }

}
