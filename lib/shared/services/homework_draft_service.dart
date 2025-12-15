import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 草稿附件信息
class DraftAttachment {
  const DraftAttachment({
    required this.filename,
    required this.fullpath,
    required this.size,
    this.md5,
  });

  final String filename;
  final String fullpath;
  final int size;
  final String? md5;

  Map<String, dynamic> toJson() => {
        'filename': filename,
        'fullpath': fullpath,
        'size': size,
        'md5': md5,
      };

  factory DraftAttachment.fromJson(Map<String, dynamic> json) {
    return DraftAttachment(
      filename: json['filename'] as String? ?? '',
      fullpath: json['fullpath'] as String? ?? '',
      size: json['size'] as int? ?? 0,
      md5: json['md5'] as String?,
    );
  }
}

/// 作业草稿数据
///
/// 只存储用户选择的 ID 和输入的内容
/// 名称字段仅用于草稿页面显示，实际提交时用 ID
class HomeworkDraft {
  const HomeworkDraft({
    required this.name,
    required this.content,
    this.classId,
    this.className,
    this.courseId,
    this.courseName,
    this.chapterId,
    this.chapterName,
    this.timezone,
    this.startTime,
    this.endTime,
    this.teacherId,
    this.teacherName,
    this.attachments = const [],
    required this.savedAt,
  });

  /// 作业名称
  final String name;

  /// 作业内容（富文本）
  final String content;

  /// 班级 ID
  final int? classId;

  /// 班级名称（仅用于显示）
  final String? className;

  /// 课程 ID
  final int? courseId;

  /// 课程名称（仅用于显示）
  final String? courseName;

  /// 章节 ID
  final int? chapterId;

  /// 章节名称（仅用于显示）
  final String? chapterName;

  /// 时区
  final String? timezone;

  /// 开始时间（秒级时间戳）
  final int? startTime;

  /// 结束时间（秒级时间戳）
  final int? endTime;

  /// 老师 ID
  final int? teacherId;

  /// 老师名称（仅用于显示）
  final String? teacherName;

  /// 附件列表
  final List<DraftAttachment> attachments;

  /// 保存时间
  final int savedAt;

  Map<String, dynamic> toJson() => {
        'name': name,
        'content': content,
        'classId': classId,
        'className': className,
        'courseId': courseId,
        'courseName': courseName,
        'chapterId': chapterId,
        'chapterName': chapterName,
        'timezone': timezone,
        'startTime': startTime,
        'endTime': endTime,
        'teacherId': teacherId,
        'teacherName': teacherName,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'savedAt': savedAt,
      };

  factory HomeworkDraft.fromJson(Map<String, dynamic> json) {
    final attachmentsList = json['attachments'] as List<dynamic>? ?? [];
    return HomeworkDraft(
      name: json['name'] as String? ?? '',
      content: json['content'] as String? ?? '',
      classId: json['classId'] as int?,
      className: json['className'] as String?,
      courseId: json['courseId'] as int?,
      courseName: json['courseName'] as String?,
      chapterId: json['chapterId'] as int?,
      chapterName: json['chapterName'] as String?,
      timezone: json['timezone'] as String?,
      startTime: json['startTime'] as int?,
      endTime: json['endTime'] as int?,
      teacherId: json['teacherId'] as int?,
      teacherName: json['teacherName'] as String?,
      attachments: attachmentsList
          .map((a) => DraftAttachment.fromJson(a as Map<String, dynamic>))
          .toList(),
      savedAt: json['savedAt'] as int? ?? 0,
    );
  }

  /// 检查草稿是否为空（没有实质内容）
  bool get isEmpty =>
      name.isEmpty &&
      content.isEmpty &&
      classId == null &&
      chapterId == null &&
      timezone == null &&
      startTime == null &&
      endTime == null &&
      teacherId == null &&
      attachments.isEmpty;
}

/// 作业草稿服务
///
/// 使用 SharedPreferences 存储作业草稿数据
class HomeworkDraftService {
  static const _homeworkDraftKey = 'homework_draft_v3';

  /// 保存作业草稿
  Future<void> saveHomeworkDraft({
    required String name,
    required String content,
    int? classId,
    String? className,
    int? courseId,
    String? courseName,
    int? chapterId,
    String? chapterName,
    String? timezone,
    int? startTime,
    int? endTime,
    int? teacherId,
    String? teacherName,
    List<DraftAttachment> attachments = const [],
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final draft = HomeworkDraft(
      name: name,
      content: content,
      classId: classId,
      className: className,
      courseId: courseId,
      courseName: courseName,
      chapterId: chapterId,
      chapterName: chapterName,
      timezone: timezone,
      startTime: startTime,
      endTime: endTime,
      teacherId: teacherId,
      teacherName: teacherName,
      attachments: attachments,
      savedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await prefs.setString(_homeworkDraftKey, jsonEncode(draft.toJson()));
    debugPrint('[HomeworkDraftService] Saved homework draft: ${draft.name}');
  }

  /// 获取作业草稿
  Future<HomeworkDraft?> getHomeworkDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString(_homeworkDraftKey);
    if (jsonStr == null) return null;

    try {
      final json = jsonDecode(jsonStr) as Map<String, dynamic>;
      final draft = HomeworkDraft.fromJson(json);
      // 如果草稿为空，返回 null
      if (draft.isEmpty) return null;
      return draft;
    } catch (e) {
      debugPrint('[HomeworkDraftService] Failed to parse draft: $e');
      return null;
    }
  }

  /// 清除作业草稿
  Future<void> clearHomeworkDraft() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_homeworkDraftKey);
    debugPrint('[HomeworkDraftService] Cleared homework draft');
  }

  /// 检查是否有草稿
  Future<bool> hasHomeworkDraft() async {
    final draft = await getHomeworkDraft();
    return draft != null && !draft.isEmpty;
  }
}
