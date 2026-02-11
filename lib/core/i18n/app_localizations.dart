import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';

/// 应用本地化配置
class AppLocalizations {
  AppLocalizations(this.locale);

  final Locale locale;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    FlutterQuillLocalizations.delegate, // flutter_quill 本地化
  ];

  static const List<Locale> supportedLocales = [
    Locale('zh', 'CN'), // 中文
    Locale('en', 'US'), // 英文
  ];

  // 应用信息
  String get appName =>
      _localizedValues[locale.languageCode]?['appName'] ?? 'Light';
  String get appVersion =>
      _localizedValues[locale.languageCode]?['appVersion'] ?? '1.0.0';

  // 闪屏页
  String get splashAppName =>
      _localizedValues[locale.languageCode]?['splashAppName'] ?? '光遇Light';
  String get splashSlogan =>
      _localizedValues[locale.languageCode]?['splashSlogan'] ?? '让陪伴 更有温度';

  // Tab导航标签
  String get tabHome =>
      _localizedValues[locale.languageCode]?['tabHome'] ?? '首页';
  String get tabWorkspace =>
      _localizedValues[locale.languageCode]?['tabWorkspace'] ?? '工作台';
  String get tabMessages =>
      _localizedValues[locale.languageCode]?['tabMessages'] ?? '消息';
  String get tabProfile =>
      _localizedValues[locale.languageCode]?['tabProfile'] ?? '我的';
  String get tabStudy =>
      _localizedValues[locale.languageCode]?['tabStudy'] ?? '学习';

  // 首页
  String get homeWelcome =>
      _localizedValues[locale.languageCode]?['homeWelcome'] ?? '欢迎使用';
  String homeGreeting(String name) =>
      (_localizedValues[locale.languageCode]?['homeGreeting'] ?? 'Hi，{name}')
          .replaceAll('{name}', name);
  String get homeGreetingSubtitle =>
      _localizedValues[locale.languageCode]?['homeGreetingSubtitle'] ??
      '继续您的学习之旅~';

  /// 教师/管理员版本的欢迎语副标题
  String get homeGreetingSubtitleTeaching =>
      _localizedValues[locale.languageCode]?['homeGreetingSubtitleTeaching'] ??
      '继续您的教学之旅~';
  String get greetingMorning =>
      _localizedValues[locale.languageCode]?['greetingMorning'] ?? '早上好';
  String get greetingAfternoon =>
      _localizedValues[locale.languageCode]?['greetingAfternoon'] ?? '下午好';
  String get greetingEvening =>
      _localizedValues[locale.languageCode]?['greetingEvening'] ?? '晚上好';
  String get greetingNight =>
      _localizedValues[locale.languageCode]?['greetingNight'] ?? '夜深了';
  String get allCourses =>
      _localizedValues[locale.languageCode]?['allCourses'] ?? '全部课程';
  String get courseDetail =>
      _localizedValues[locale.languageCode]?['courseDetail'] ?? '课程详情';
  String get lessonDetail =>
      _localizedValues[locale.languageCode]?['lessonDetail'] ?? '小节详情';
  String get homeViewAllCourses =>
      _localizedValues[locale.languageCode]?['homeViewAllCourses'] ?? '查看';
  String get homeAllCourses =>
      _localizedValues[locale.languageCode]?['homeAllCourses'] ?? '全部课程';
  String get homeViewAllCoursesSuffix =>
      _localizedValues[locale.languageCode]?['homeViewAllCoursesSuffix'] ?? '~';
  String get defaultUserName =>
      _localizedValues[locale.languageCode]?['defaultUserName'] ?? '用户';
  String get notLoggedIn =>
      _localizedValues[locale.languageCode]?['notLoggedIn'] ?? '未登录';

  // 工作台
  String get workspaceTitle =>
      _localizedValues[locale.languageCode]?['workspaceTitle'] ?? '工作台';
  String get workspaceTools =>
      _localizedValues[locale.languageCode]?['workspaceTools'] ?? '常用工具';
  String get workspaceEmpty =>
      _localizedValues[locale.languageCode]?['workspaceEmpty'] ?? '暂无功能';
  String get workspaceLearningStats =>
      _localizedValues[locale.languageCode]?['workspaceLearningStats'] ??
      '学习统计';
  String get workspaceHomeworkGroup =>
      _localizedValues[locale.languageCode]?['workspaceHomeworkGroup'] ?? '作业';
  String get workspaceCourseList =>
      _localizedValues[locale.languageCode]?['workspaceCourseList'] ?? '课程列表';
  String get workspaceNewHomework =>
      _localizedValues[locale.languageCode]?['workspaceNewHomework'] ?? '新建作业';
  String get workspaceHomeworkList =>
      _localizedValues[locale.languageCode]?['workspaceHomeworkList'] ?? '作业列表';
  String get workspaceTeachingFeedback =>
      _localizedValues[locale.languageCode]?['workspaceTeachingFeedback'] ?? '教学反馈';
  String get workspaceViewFeedback =>
      _localizedValues[locale.languageCode]?['workspaceViewFeedback'] ?? '查看反馈';
  String get workspaceResourceCenter =>
      _localizedValues[locale.languageCode]?['workspaceResourceCenter'] ?? '资料中心';
  String get workspaceCourseListDesc =>
      _localizedValues[locale.languageCode]?['workspaceCourseListDesc'] ?? '查看所有课程和章节';
  String get workspaceNewHomeworkDesc =>
      _localizedValues[locale.languageCode]?['workspaceNewHomeworkDesc'] ?? '创建新的作业任务';
  String get workspaceHomeworkListDesc =>
      _localizedValues[locale.languageCode]?['workspaceHomeworkListDesc'] ?? '查看已发布的作业';
  String get studyComingSoon =>
      _localizedValues[locale.languageCode]?['studyComingSoon'] ?? '学习功能即将上线';

  // 课程表相关
  String get mySchedule =>
      _localizedValues[locale.languageCode]?['mySchedule'] ?? '我的课程表';
  String get teacherSchedule =>
      _localizedValues[locale.languageCode]?['teacherSchedule'] ?? '教师课程表';
  String get classCourseList =>
      _localizedValues[locale.languageCode]?['classCourseList'] ?? '班级课程列表';
  String get classSchedule =>
      _localizedValues[locale.languageCode]?['classSchedule'] ?? '班级课表';
  String get classList =>
      _localizedValues[locale.languageCode]?['classList'] ?? '班级列表';
  String get noTeachingLessons =>
      _localizedValues[locale.languageCode]?['noTeachingLessons'] ?? '你没有授课的课节';
  String get noTeachingLessonsOther =>
      _localizedValues[locale.languageCode]?['noTeachingLessonsOther'] ?? '没有授课的课节';
  String get noTeachingStaff =>
      _localizedValues[locale.languageCode]?['noTeachingStaff'] ?? '暂无数据';
  String get noCourses =>
      _localizedValues[locale.languageCode]?['noCourses'] ?? '暂无课程';
  String get roleAdminTeaching =>
      _localizedValues[locale.languageCode]?['roleAdminTeaching'] ?? '大使长';
  String get roleSeniorTeacher =>
      _localizedValues[locale.languageCode]?['roleSeniorTeacher'] ?? '大使';

  // 小节类型
  String get lessonTypeLive =>
      _localizedValues[locale.languageCode]?['lessonTypeLive'] ?? '直播课';
  String get lessonTypeVideo =>
      _localizedValues[locale.languageCode]?['lessonTypeVideo'] ?? '录播课';
  String get lessonTypeText =>
      _localizedValues[locale.languageCode]?['lessonTypeText'] ?? '图文课';
  String get lessonTypeDiscussion =>
      _localizedValues[locale.languageCode]?['lessonTypeDiscussion'] ?? '讨论课';
  String get lessonTypeAssignment =>
      _localizedValues[locale.languageCode]?['lessonTypeAssignment'] ?? '作业';

  // 小节状态
  String get lessonStatusNotStarted =>
      _localizedValues[locale.languageCode]?['lessonStatusNotStarted'] ?? '未开始';
  String get lessonStatusInProgress =>
      _localizedValues[locale.languageCode]?['lessonStatusInProgress'] ?? '进行中';
  String get lessonStatusCompleted =>
      _localizedValues[locale.languageCode]?['lessonStatusCompleted'] ?? '已完成';

  // 小节操作
  String get lessonActionExpired =>
      _localizedValues[locale.languageCode]?['lessonActionExpired'] ?? '已过期';
  String get lessonActionStudy =>
      _localizedValues[locale.languageCode]?['lessonActionStudy'] ?? '去学习';
  String get lessonActionLearn =>
      _localizedValues[locale.languageCode]?['lessonActionLearn'] ?? '学习';
  String get lessonActionEnterLive =>
      _localizedValues[locale.languageCode]?['lessonActionEnterLive'] ?? '进入直播';
  String get lessonActionJoinDiscussion =>
      _localizedValues[locale.languageCode]?['lessonActionJoinDiscussion'] ?? '参与讨论';
  String get lessonActionLiveEnded =>
      _localizedValues[locale.languageCode]?['lessonActionLiveEnded'] ?? '直播已结束';
  String get lessonActionDiscussionEnded =>
      _localizedValues[locale.languageCode]?['lessonActionDiscussionEnded'] ?? '讨论已结束';
  String get lessonHintLiveZoom =>
      _localizedValues[locale.languageCode]?['lessonHintLiveZoom'] ?? '将前往zoom参加直播课';
  String get lessonHintDiscussionChat =>
      _localizedValues[locale.languageCode]?['lessonHintDiscussionChat'] ?? '进入群聊参与讨论';
  String get lessonHintAssignmentSubmit =>
      _localizedValues[locale.languageCode]?['lessonHintAssignmentSubmit'] ?? '请前往班级群聊上传作业';
  String get liveLinkUnavailable =>
      _localizedValues[locale.languageCode]?['liveLinkUnavailable'] ?? '直播链接不可用';
  String get cannotOpenLiveLink =>
      _localizedValues[locale.languageCode]?['cannotOpenLiveLink'] ??
      '无法打开直播链接，请检查是否安装了相应的应用';
  String get openLiveFailed =>
      _localizedValues[locale.languageCode]?['openLiveFailed'] ?? '打开直播失败';
  String get otherCourses =>
      _localizedValues[locale.languageCode]?['otherCourses'] ?? '其他课程';

  // 学习统计
  String get myLearningStatistics =>
      _localizedValues[locale.languageCode]?['myLearningStatistics'] ?? '我的学习统计';
  String get showingClassesYouTeach =>
      _localizedValues[locale.languageCode]?['showingClassesYouTeach'] ?? '以下显示您任教的班级';
  String get classLearningStatistics =>
      _localizedValues[locale.languageCode]?['classLearningStatistics'] ?? '班级学习统计';
  String get myLearningStatisticsDesc =>
      _localizedValues[locale.languageCode]?['myLearningStatisticsDesc'] ?? '查看自己的学习进度和未完成课节';
  String get selectClassToView =>
      _localizedValues[locale.languageCode]?['selectClassToView'] ?? '请选择要查看的班级';
  String get classLearningStatisticsDesc =>
      _localizedValues[locale.languageCode]?['classLearningStatisticsDesc'] ?? '查看班级学员的学习完成情况';
  String get overdueLessons =>
      _localizedValues[locale.languageCode]?['overdueLessons'] ?? '已逾期课程';
  String get incompleteLessons =>
      _localizedValues[locale.languageCode]?['incompleteLessons'] ?? '未完成课程';
  String get overdueTag =>
      _localizedValues[locale.languageCode]?['overdueTag'] ?? '已逾期';
  String completedPercent(int percent) =>
      (_localizedValues[locale.languageCode]?['completedPercent'] ?? '完成{percent}%')
          .replaceAll('{percent}', percent.toString());
  String deadlineAt(String datetime) =>
      (_localizedValues[locale.languageCode]?['deadlineAt'] ?? '截止于 {datetime}')
          .replaceAll('{datetime}', datetime);
  String get learner =>
      _localizedValues[locale.languageCode]?['learner'] ?? '学员';
  String get completionRate =>
      _localizedValues[locale.languageCode]?['completionRate'] ?? '完成度';
  String overdueCount(int count) =>
      (_localizedValues[locale.languageCode]?['overdueCount'] ?? '逾期 {count}')
          .replaceAll('{count}', count.toString());
  String get noLearners =>
      _localizedValues[locale.languageCode]?['noLearners'] ?? '暂无学员';

  /// 格式化月份标签（如：第一个月）
  String formatMonth(int month) {
    final key = 'month$month';
    return _localizedValues[locale.languageCode]?[key] ?? '第${month}个月';
  }

  /// 格式化可进入日期（如：11月1日 可进入）
  String formatAvailableDate(String date) {
    final template = _localizedValues[locale.languageCode]?['lessonAvailableOnTemplate'] ?? '{date} 可进入';
    return template.replaceAll('{date}', date);
  }

  // 角色
  String get roleTeacher =>
      _localizedValues[locale.languageCode]?['roleTeacher'] ?? '老师';
  String get roleStudent =>
      _localizedValues[locale.languageCode]?['roleStudent'] ?? '学生';
  String get roleAdmin =>
      _localizedValues[locale.languageCode]?['roleAdmin'] ?? '管理员';

  // 课节教学职责（用于显示在课节卡片中，与系统用户角色不同）
  String get lessonRoleSeniorTeacher =>
      _localizedValues[locale.languageCode]?['lessonRoleSeniorTeacher'] ?? '大使';
  String get lessonRoleTeacher =>
      _localizedValues[locale.languageCode]?['lessonRoleTeacher'] ?? '教师';
  String get lessonRoleAssistant =>
      _localizedValues[locale.languageCode]?['lessonRoleAssistant'] ?? '助教';

  // 产品反馈
  String get feedbackTitle =>
      _localizedValues[locale.languageCode]?['feedbackTitle'] ?? '产品反馈';
  String get feedbackType =>
      _localizedValues[locale.languageCode]?['feedbackType'] ?? '问题类型';
  String get feedbackDescription =>
      _localizedValues[locale.languageCode]?['feedbackDescription'] ?? '问题描述';
  String get feedbackImages =>
      _localizedValues[locale.languageCode]?['feedbackImages'] ?? '上传截图';
  String get feedbackSubmitSuccess =>
      _localizedValues[locale.languageCode]?['feedbackSubmitSuccess'] ??
      '反馈提交成功，感谢您的反馈！';

  // 作业
  String get homeworkTitle =>
      _localizedValues[locale.languageCode]?['homeworkTitle'] ?? '作业标题';
  String get homeworkDescription =>
      _localizedValues[locale.languageCode]?['homeworkDescription'] ?? '作业要求';
  String get courseContent =>
      _localizedValues[locale.languageCode]?['courseContent'] ?? '课程内容';
  String get homeworkDeadline =>
      _localizedValues[locale.languageCode]?['homeworkDeadline'] ?? '截止时间';
  String get homeworkAttachments =>
      _localizedValues[locale.languageCode]?['homeworkAttachments'] ?? '附件';
  String get homeworkSaveDraft =>
      _localizedValues[locale.languageCode]?['homeworkSaveDraft'] ?? '保存草稿';
  String get homeworkPublish =>
      _localizedValues[locale.languageCode]?['homeworkPublish'] ?? '发布作业';
  String get draftFound =>
      _localizedValues[locale.languageCode]?['draftFound'] ?? '发现草稿';
  String get draftFoundMessage =>
      _localizedValues[locale.languageCode]?['draftFoundMessage'] ?? '检测到上次保存的草稿，是否继续编辑？';
  String get useDraft =>
      _localizedValues[locale.languageCode]?['useDraft'] ?? '使用草稿';
  String get dontUseDraft =>
      _localizedValues[locale.languageCode]?['dontUseDraft'] ?? '不使用';
  String get draftRestored =>
      _localizedValues[locale.languageCode]?['draftRestored'] ?? '已恢复草稿';
  String get homeworkEmpty =>
      _localizedValues[locale.languageCode]?['homeworkEmpty'] ?? '暂无作业';

  // 班级和作业表单
  String get selectClass =>
      _localizedValues[locale.languageCode]?['selectClass'] ?? '选择班级';
  String get relatedClass =>
      _localizedValues[locale.languageCode]?['relatedClass'] ?? '关联班级';
  String get assignmentName =>
      _localizedValues[locale.languageCode]?['assignmentName'] ?? '作业名称';
  String get relatedChapter =>
      _localizedValues[locale.languageCode]?['relatedChapter'] ?? '所属章节';
  String get timezone =>
      _localizedValues[locale.languageCode]?['timezone'] ?? '时区';
  String get selectTimezone =>
      _localizedValues[locale.languageCode]?['selectTimezone'] ?? '选择时区';

  // 时区城市名称
  String get timezoneCityBeijingShanghai =>
      _localizedValues[locale.languageCode]?['timezoneCityBeijingShanghai'] ?? '北京/上海';
  String get timezoneCityHongKong =>
      _localizedValues[locale.languageCode]?['timezoneCityHongKong'] ?? '香港';
  String get timezoneCityTaipei =>
      _localizedValues[locale.languageCode]?['timezoneCityTaipei'] ?? '台北';
  String get timezoneCitySingapore =>
      _localizedValues[locale.languageCode]?['timezoneCitySingapore'] ?? '新加坡';
  String get timezoneCityTokyo =>
      _localizedValues[locale.languageCode]?['timezoneCityTokyo'] ?? '东京';
  String get timezoneCitySeoul =>
      _localizedValues[locale.languageCode]?['timezoneCitySeoul'] ?? '首尔';
  String get timezoneCityBangkok =>
      _localizedValues[locale.languageCode]?['timezoneCityBangkok'] ?? '曼谷';
  String get timezoneCityDubai =>
      _localizedValues[locale.languageCode]?['timezoneCityDubai'] ?? '迪拜';
  String get timezoneCityMumbai =>
      _localizedValues[locale.languageCode]?['timezoneCityMumbai'] ?? '孟买';
  String get timezoneCityLondon =>
      _localizedValues[locale.languageCode]?['timezoneCityLondon'] ?? '伦敦';
  String get timezoneCityParis =>
      _localizedValues[locale.languageCode]?['timezoneCityParis'] ?? '巴黎';
  String get timezoneCityBerlin =>
      _localizedValues[locale.languageCode]?['timezoneCityBerlin'] ?? '柏林';
  String get timezoneCityMoscow =>
      _localizedValues[locale.languageCode]?['timezoneCityMoscow'] ?? '莫斯科';
  String get timezoneCityNewYork =>
      _localizedValues[locale.languageCode]?['timezoneCityNewYork'] ?? '纽约';
  String get timezoneCityChicago =>
      _localizedValues[locale.languageCode]?['timezoneCityChicago'] ?? '芝加哥';
  String get timezoneCityDenver =>
      _localizedValues[locale.languageCode]?['timezoneCityDenver'] ?? '丹佛';
  String get timezoneCityLosAngeles =>
      _localizedValues[locale.languageCode]?['timezoneCityLosAngeles'] ?? '洛杉矶';
  String get timezoneCityVancouver =>
      _localizedValues[locale.languageCode]?['timezoneCityVancouver'] ?? '温哥华';
  String get timezoneCityToronto =>
      _localizedValues[locale.languageCode]?['timezoneCityToronto'] ?? '多伦多';
  String get timezoneCitySaoPaulo =>
      _localizedValues[locale.languageCode]?['timezoneCitySaoPaulo'] ?? '圣保罗';
  String get timezoneCitySydney =>
      _localizedValues[locale.languageCode]?['timezoneCitySydney'] ?? '悉尼';
  String get timezoneCityMelbourne =>
      _localizedValues[locale.languageCode]?['timezoneCityMelbourne'] ?? '墨尔本';
  String get timezoneCityAuckland =>
      _localizedValues[locale.languageCode]?['timezoneCityAuckland'] ?? '奥克兰';

  /// 根据时区ID获取本地化城市名称
  String getTimezoneCityName(String timezoneId) {
    switch (timezoneId) {
      case 'Asia/Shanghai':
        return timezoneCityBeijingShanghai;
      case 'Asia/Hong_Kong':
        return timezoneCityHongKong;
      case 'Asia/Taipei':
        return timezoneCityTaipei;
      case 'Asia/Singapore':
        return timezoneCitySingapore;
      case 'Asia/Tokyo':
        return timezoneCityTokyo;
      case 'Asia/Seoul':
        return timezoneCitySeoul;
      case 'Asia/Bangkok':
        return timezoneCityBangkok;
      case 'Asia/Dubai':
        return timezoneCityDubai;
      case 'Asia/Kolkata':
        return timezoneCityMumbai;
      case 'Europe/London':
        return timezoneCityLondon;
      case 'Europe/Paris':
        return timezoneCityParis;
      case 'Europe/Berlin':
        return timezoneCityBerlin;
      case 'Europe/Moscow':
        return timezoneCityMoscow;
      case 'America/New_York':
        return timezoneCityNewYork;
      case 'America/Chicago':
        return timezoneCityChicago;
      case 'America/Denver':
        return timezoneCityDenver;
      case 'America/Los_Angeles':
        return timezoneCityLosAngeles;
      case 'America/Vancouver':
        return timezoneCityVancouver;
      case 'America/Toronto':
        return timezoneCityToronto;
      case 'America/Sao_Paulo':
        return timezoneCitySaoPaulo;
      case 'Australia/Sydney':
        return timezoneCitySydney;
      case 'Australia/Melbourne':
        return timezoneCityMelbourne;
      case 'Pacific/Auckland':
        return timezoneCityAuckland;
      default:
        return timezoneId;
    }
  }

  String get courseTime =>
      _localizedValues[locale.languageCode]?['courseTime'] ?? '课程时间';
  String get selectTeacher =>
      _localizedValues[locale.languageCode]?['selectTeacher'] ?? '老师';
  String get preview =>
      _localizedValues[locale.languageCode]?['preview'] ?? '预览';
  String get submitAssignment =>
      _localizedValues[locale.languageCode]?['submitAssignment'] ?? '交作业';
  String get goToChatToSubmit =>
      _localizedValues[locale.languageCode]?['goToChatToSubmit'] ?? '请前往班级群聊上传作业';
  String get homeworkCreateSuccess =>
      _localizedValues[locale.languageCode]?['homeworkCreateSuccess'] ?? '作业创建成功！';
  String homeworkCreateFailed(String error) =>
      (_localizedValues[locale.languageCode]?['homeworkCreateFailed'] ??
              '创建作业失败：{error}')
          .replaceAll('{error}', error);
  String get waitForUpload =>
      _localizedValues[locale.languageCode]?['waitForUpload'] ?? '请等待附件上传完成';

  // 作业表单
  String get saveDraft =>
      _localizedValues[locale.languageCode]?['saveDraft'] ?? '存草稿';
  String get draftSavedSuccess =>
      _localizedValues[locale.languageCode]?['draftSavedSuccess'] ?? '草稿保存成功';
  String get relatedCourse =>
      _localizedValues[locale.languageCode]?['relatedCourse'] ?? '关联课程';
  String get enterAssignmentName =>
      _localizedValues[locale.languageCode]?['enterAssignmentName'] ?? '请输入作业名称';
  String get enterCourseContent =>
      _localizedValues[locale.languageCode]?['enterCourseContent'] ?? '请输入课程内容';
  String get untitledAssignment =>
      _localizedValues[locale.languageCode]?['untitledAssignment'] ?? '未命名作业';
  String get loadClassDataFailed =>
      _localizedValues[locale.languageCode]?['loadClassDataFailed'] ?? '加载班级数据失败';
  String get loadChaptersFailed =>
      _localizedValues[locale.languageCode]?['loadChaptersFailed'] ?? '加载章节失败';
  String get pleaseSelectClassFirst =>
      _localizedValues[locale.languageCode]?['pleaseSelectClassFirst'] ?? '请先选择班级';
  String get noCoursesInClass =>
      _localizedValues[locale.languageCode]?['noCoursesInClass'] ?? '该班级暂无课程';
  String get pleaseSelectCourseFirst =>
      _localizedValues[locale.languageCode]?['pleaseSelectCourseFirst'] ?? '请先选择课程';
  String get noChaptersInCourse =>
      _localizedValues[locale.languageCode]?['noChaptersInCourse'] ?? '该课程暂无章节';
  String get noTeachersInClass =>
      _localizedValues[locale.languageCode]?['noTeachersInClass'] ?? '该班级暂无老师';
  String get pleaseSelectClass =>
      _localizedValues[locale.languageCode]?['pleaseSelectClass'] ?? '请选择班级';
  String get pleaseSelectCourse =>
      _localizedValues[locale.languageCode]?['pleaseSelectCourse'] ?? '请选择课程';
  String get pleaseSelectChapter =>
      _localizedValues[locale.languageCode]?['pleaseSelectChapter'] ?? '请选择章节';
  String get pleaseSelectTimezone =>
      _localizedValues[locale.languageCode]?['pleaseSelectTimezone'] ?? '请选择时区';
  String get pleaseSelectCourseTime =>
      _localizedValues[locale.languageCode]?['pleaseSelectCourseTime'] ?? '请选择课程时间';
  String get pleaseSelectTeacher =>
      _localizedValues[locale.languageCode]?['pleaseSelectTeacher'] ?? '请选择老师';
  String get uploadAttachment =>
      _localizedValues[locale.languageCode]?['uploadAttachment'] ?? '上传附件';

  // 作业表单扩展
  String pleaseEnterLabel(String label) =>
      (_localizedValues[locale.languageCode]?['pleaseEnterLabel'] ?? '请输入{label}')
          .replaceAll('{label}', label);
  String get attachmentFormatHint =>
      _localizedValues[locale.languageCode]?['attachmentFormatHint'] ?? '支持pdf、ppt、png、jpeg格式文件，大小不超过20mb';
  String maxFilesExceeded(int maxFiles) =>
      (_localizedValues[locale.languageCode]?['maxFilesExceeded'] ?? '最多只能上传 {maxFiles} 个文件')
          .replaceAll('{maxFiles}', maxFiles.toString());
  String fileSizeExceeded(String sizeMB) =>
      (_localizedValues[locale.languageCode]?['fileSizeExceeded'] ?? '文件大小 {sizeMB}MB 超过限制（最大 20MB）')
          .replaceAll('{sizeMB}', sizeMB);
  String pickFileFailed(String error) =>
      (_localizedValues[locale.languageCode]?['pickFileFailed'] ?? '选择文件失败: {error}')
          .replaceAll('{error}', error);
  String get uploadFailed =>
      _localizedValues[locale.languageCode]?['uploadFailed'] ?? '上传失败';
  String get selectCourse =>
      _localizedValues[locale.languageCode]?['selectCourse'] ?? '选择课程';
  String get selectChapter =>
      _localizedValues[locale.languageCode]?['selectChapter'] ?? '选择章节';
  String get selectTeacherTitle =>
      _localizedValues[locale.languageCode]?['selectTeacherTitle'] ?? '选择老师';
  String get courseName =>
      _localizedValues[locale.languageCode]?['courseName'] ?? '课程名称';
  String get fileInfoIncomplete =>
      _localizedValues[locale.languageCode]?['fileInfoIncomplete'] ?? '文件信息不完整';
  String get fileProcessing =>
      _localizedValues[locale.languageCode]?['fileProcessing'] ?? '文件正在处理中，请稍后重试';
  String get noLessons =>
      _localizedValues[locale.languageCode]?['noLessons'] ?? '暂无课节';
  String get lessonStatusEnded =>
      _localizedValues[locale.languageCode]?['lessonStatusEnded'] ?? '已结束';
  String get recordedVideo =>
      _localizedValues[locale.languageCode]?['recordedVideo'] ?? '录播视频';
  String get teachingNotes =>
      _localizedValues[locale.languageCode]?['teachingNotes'] ?? '教学备注';
  String get discussionGroup =>
      _localizedValues[locale.languageCode]?['discussionGroup'] ?? '讨论群';
  String get classGroupChat =>
      _localizedValues[locale.languageCode]?['classGroupChat'] ?? '班级群聊';
  String monthDayWeekday(int month, int day, String weekday) =>
      (_localizedValues[locale.languageCode]?['monthDayWeekday'] ?? '{month}月{day}日 {weekday}')
          .replaceAll('{month}', month.toString())
          .replaceAll('{day}', day.toString())
          .replaceAll('{weekday}', weekday);

  // 消息
  String get messagesTitle =>
      _localizedValues[locale.languageCode]?['messagesTitle'] ?? '消息中心';
  String get messagesChat =>
      _localizedValues[locale.languageCode]?['messagesChat'] ?? '聊天';

  // IM 会话列表状态
  String get imNoConversations =>
      _localizedValues[locale.languageCode]?['imNoConversations'] ?? '暂无会话';
  String get imStartNewChat =>
      _localizedValues[locale.languageCode]?['imStartNewChat'] ?? '发起新对话开始聊天';
  String get imLoadFailed =>
      _localizedValues[locale.languageCode]?['imLoadFailed'] ?? '加载失败';
  String get imConnecting =>
      _localizedValues[locale.languageCode]?['imConnecting'] ?? '正在连接...';
  String get imPleaseConnectFirst =>
      _localizedValues[locale.languageCode]?['imPleaseConnectFirst'] ?? '请先连接 IM';
  String get imReload =>
      _localizedValues[locale.languageCode]?['imReload'] ?? '重新加载';

  // IM 群组
  String get groupDetail =>
      _localizedValues[locale.languageCode]?['groupDetail'] ?? '群聊详情';
  String get groupMembers =>
      _localizedValues[locale.languageCode]?['groupMembers'] ?? '群成员';
  String get viewAllGroupMembers =>
      _localizedValues[locale.languageCode]?['viewAllGroupMembers'] ?? '查看全部群成员';
  String groupMembersCount(int count) =>
      (_localizedValues[locale.languageCode]?['groupMembersCount'] ?? '{count} 人')
          .replaceAll('{count}', count.toString());
  String viewAllMembers(int count) =>
      (_localizedValues[locale.languageCode]?['viewAllMembers'] ?? '查看全部 {count} 人')
          .replaceAll('{count}', count.toString());
  String get leaveGroup =>
      _localizedValues[locale.languageCode]?['leaveGroup'] ?? '退出群聊';
  String get leaveGroupConfirm =>
      _localizedValues[locale.languageCode]?['leaveGroupConfirm'] ?? '确定要退出该群聊吗？';
  String get leftGroup =>
      _localizedValues[locale.languageCode]?['leftGroup'] ?? '已退出群聊';
  String get leaveFailed =>
      _localizedValues[locale.languageCode]?['leaveFailed'] ?? '退出失败';
  String get groupOwner =>
      _localizedValues[locale.languageCode]?['groupOwner'] ?? '群主';
  String get groupAdmin =>
      _localizedValues[locale.languageCode]?['groupAdmin'] ?? '管理员';
  String get anonymous =>
      _localizedValues[locale.languageCode]?['anonymous'] ?? '匿名';
  String get anonymousMember =>
      _localizedValues[locale.languageCode]?['anonymousMember'] ?? '匿名成员';
  String get setAdmin =>
      _localizedValues[locale.languageCode]?['setAdmin'] ?? '设为管理员';
  String get removeAdmin =>
      _localizedValues[locale.languageCode]?['removeAdmin'] ?? '取消管理员';
  String get transferOwner =>
      _localizedValues[locale.languageCode]?['transferOwner'] ?? '转让群主';
  String get transferOwnerConfirm =>
      _localizedValues[locale.languageCode]?['transferOwnerConfirm'] ??
      '确定要将群主转让给该成员吗？转让后您将成为管理员。';
  String get transferOwnerSuccess =>
      _localizedValues[locale.languageCode]?['transferOwnerSuccess'] ?? '群主已转让';
  String get disbandGroup =>
      _localizedValues[locale.languageCode]?['disbandGroup'] ?? '解散群聊';
  String get disbandGroupConfirm =>
      _localizedValues[locale.languageCode]?['disbandGroupConfirm'] ??
      '确定要解散该群聊吗？解散后所有成员将被移出，且无法恢复。';
  String get disbandGroupSuccess =>
      _localizedValues[locale.languageCode]?['disbandGroupSuccess'] ?? '群聊已解散';
  String get inviteMembers =>
      _localizedValues[locale.languageCode]?['inviteMembers'] ?? '邀请成员';
  String get removeMember =>
      _localizedValues[locale.languageCode]?['removeMember'] ?? '移出群聊';
  String get removeMemberConfirm =>
      _localizedValues[locale.languageCode]?['removeMemberConfirm'] ??
      '确定要将该成员移出群聊吗？';
  String get removeMemberSuccess =>
      _localizedValues[locale.languageCode]?['removeMemberSuccess'] ?? '成员已移出';
  String get operationFailed =>
      _localizedValues[locale.languageCode]?['operationFailed'] ?? '操作失败';
  String get groupAnnouncement =>
      _localizedValues[locale.languageCode]?['groupAnnouncement'] ?? '群公告';
  String get noAnnouncement =>
      _localizedValues[locale.languageCode]?['noAnnouncement'] ?? '暂无公告';
  String get announcement =>
      _localizedValues[locale.languageCode]?['announcement'] ?? '公告';
  String get searchMembers =>
      _localizedValues[locale.languageCode]?['searchMembers'] ?? '搜索成员';
  String get noMembersFound =>
      _localizedValues[locale.languageCode]?['noMembersFound'] ?? '未找到相关成员';
  String get noMembers =>
      _localizedValues[locale.languageCode]?['noMembers'] ?? '暂无成员';
  String get noMembersToRemove =>
      _localizedValues[locale.languageCode]?['noMembersToRemove'] ?? '没有可移除的成员';
  String get confirmRemove =>
      _localizedValues[locale.languageCode]?['confirmRemove'] ?? '确认移除';
  String removeMembersConfirm(int count) =>
      _localizedValues[locale.languageCode]?['removeMembersConfirm']
          ?.replaceAll('{count}', count.toString()) ??
      '确定要将 $count 名成员移出群聊吗？';
  String removeMembersSuccess(int count) =>
      _localizedValues[locale.languageCode]?['removeMembersSuccess']
          ?.replaceAll('{count}', count.toString()) ??
      '成功移除 $count 名成员';
  String removeMembersPartial(int success, int fail) =>
      _localizedValues[locale.languageCode]?['removeMembersPartial']
          ?.replaceAll('{success}', success.toString())
          .replaceAll('{fail}', fail.toString()) ??
      '成功移除 $success 名，$fail 名失败';
  String get loadFailed =>
      _localizedValues[locale.languageCode]?['loadFailed'] ?? '加载失败';
  String get viewClassMembers =>
      _localizedValues[locale.languageCode]?['viewClassMembers'] ?? '查看班级成员';
  String get all =>
      _localizedValues[locale.languageCode]?['all'] ?? '全部';
  String get students =>
      _localizedValues[locale.languageCode]?['students'] ?? '学生';
  String get teachers =>
      _localizedValues[locale.languageCode]?['teachers'] ?? '教师';
  String get teacher =>
      _localizedValues[locale.languageCode]?['teacher'] ?? '教师';

  // 单聊设置
  String get chatSettings =>
      _localizedValues[locale.languageCode]?['chatSettings'] ?? '聊天设置';
  String get muteNotifications =>
      _localizedValues[locale.languageCode]?['muteNotifications'] ?? '消息免打扰';
  String get pinChat =>
      _localizedValues[locale.languageCode]?['pinChat'] ?? '置顶聊天';
  String get searchChatHistory =>
      _localizedValues[locale.languageCode]?['searchChatHistory'] ?? '查找聊天内容';
  String get searchMessages =>
      _localizedValues[locale.languageCode]?['searchMessages'] ?? '搜索消息';
  String get clearChatHistory =>
      _localizedValues[locale.languageCode]?['clearChatHistory'] ?? '清空聊天记录';
  String get clearChatHistoryConfirm =>
      _localizedValues[locale.languageCode]?['clearChatHistoryConfirm'] ??
      '确定要清空与该联系人的聊天记录吗？';
  String get clear =>
      _localizedValues[locale.languageCode]?['clear'] ?? '清空';
  String get chatHistoryCleared =>
      _localizedValues[locale.languageCode]?['chatHistoryCleared'] ?? '聊天记录已清空';
  String get mediaFiles =>
      _localizedValues[locale.languageCode]?['mediaFiles'] ?? '媒体文件';
  String get allMedia =>
      _localizedValues[locale.languageCode]?['allMedia'] ?? '全部';
  String get images =>
      _localizedValues[locale.languageCode]?['images'] ?? '图片';
  String get files =>
      _localizedValues[locale.languageCode]?['files'] ?? '文件';
  String get audioVideo =>
      _localizedValues[locale.languageCode]?['audioVideo'] ?? '音视频';
  String get noMediaFiles =>
      _localizedValues[locale.languageCode]?['noMediaFiles'] ?? '暂无媒体文件';

  // 群聊设置
  String get saveToContacts =>
      _localizedValues[locale.languageCode]?['saveToContacts'] ?? '保存到通讯录';
  String get saveToContactsFailed =>
      _localizedValues[locale.languageCode]?['saveToContactsFailed'] ?? '保存失败';
  String get removeFromContactsFailed =>
      _localizedValues[locale.languageCode]?['removeFromContactsFailed'] ?? '移除失败';
  String get clearGroupChatHistoryConfirm =>
      _localizedValues[locale.languageCode]?['clearGroupChatHistoryConfirm'] ??
      '确定要清空该群的聊天记录吗？清空后将无法恢复。';

  // 订阅管理
  String get presenceSubscription =>
      _localizedValues[locale.languageCode]?['presenceSubscription'] ?? '在线状态订阅';
  String get currentStatus =>
      _localizedValues[locale.languageCode]?['currentStatus'] ?? '当前状态';
  String get subscriptionBoth =>
      _localizedValues[locale.languageCode]?['subscriptionBoth'] ?? '互相订阅';
  String get subscriptionTo =>
      _localizedValues[locale.languageCode]?['subscriptionTo'] ?? '已订阅对方';
  String get subscriptionFrom =>
      _localizedValues[locale.languageCode]?['subscriptionFrom'] ?? '对方已订阅你';
  String get subscriptionNone =>
      _localizedValues[locale.languageCode]?['subscriptionNone'] ?? '未订阅';
  String get subscribePresence =>
      _localizedValues[locale.languageCode]?['subscribePresence'] ?? '订阅对方状态';
  String get unsubscribePresence =>
      _localizedValues[locale.languageCode]?['unsubscribePresence'] ?? '取消订阅';
  String get subscriptionRequestSent =>
      _localizedValues[locale.languageCode]?['subscriptionRequestSent'] ?? '订阅请求已发送';
  String get unsubscribeConfirm =>
      _localizedValues[locale.languageCode]?['unsubscribeConfirm'] ??
      '取消订阅后，你将无法看到对方的在线状态。确定取消吗？';
  String get unsubscribed =>
      _localizedValues[locale.languageCode]?['unsubscribed'] ?? '已取消订阅';

  // 通用文本
  String get loading =>
      _localizedValues[locale.languageCode]?['loading'] ?? '加载中...';
  String get refresh =>
      _localizedValues[locale.languageCode]?['refresh'] ?? '刷新';
  String get loadMore =>
      _localizedValues[locale.languageCode]?['loadMore'] ?? '加载更多';
  String get noData =>
      _localizedValues[locale.languageCode]?['noData'] ?? '暂无数据';
  String get noClasses =>
      _localizedValues[locale.languageCode]?['noClasses'] ?? '暂无班级';
  String get networkError =>
      _localizedValues[locale.languageCode]?['networkError'] ?? '网络连接异常';
  String get serverError =>
      _localizedValues[locale.languageCode]?['serverError'] ?? '服务器错误，请稍后重试';
  String get sessionExpired =>
      _localizedValues[locale.languageCode]?['sessionExpired'] ?? '登录凭证已过期';
  String get pleaseLoginAgain =>
      _localizedValues[locale.languageCode]?['pleaseLoginAgain'] ?? '请重新登录';
  String get accountConflict =>
      _localizedValues[locale.languageCode]?['accountConflict'] ?? '账号在其他设备登录';
  String get connectionUnstable =>
      _localizedValues[locale.languageCode]?['connectionUnstable'] ?? '连接不稳定';
  String get loginInvalidCredentials =>
      _localizedValues[locale.languageCode]?['loginInvalidCredentials'] ??
      '邮箱或密码错误';
  String get retry => _localizedValues[locale.languageCode]?['retry'] ?? '重试';
  String get confirm =>
      _localizedValues[locale.languageCode]?['confirm'] ?? '确认';
  String get cancel => _localizedValues[locale.languageCode]?['cancel'] ?? '取消';
  String get skip => _localizedValues[locale.languageCode]?['skip'] ?? '跳过';
  String get save => _localizedValues[locale.languageCode]?['save'] ?? '保存';
  String get submit => _localizedValues[locale.languageCode]?['submit'] ?? '提交';
  String get edit => _localizedValues[locale.languageCode]?['edit'] ?? '编辑';
  String get delete => _localizedValues[locale.languageCode]?['delete'] ?? '删除';
  String get search => _localizedValues[locale.languageCode]?['search'] ?? '搜索';

  // 个人中心
  String get profileTitle =>
      _localizedValues[locale.languageCode]?['profileTitle'] ?? '个人中心';
  String get profileInfo =>
      _localizedValues[locale.languageCode]?['profileInfo'] ?? '个人信息';
  String get profileSettings =>
      _localizedValues[locale.languageCode]?['profileSettings'] ?? '设置';
  String get profileLogout =>
      _localizedValues[locale.languageCode]?['profileLogout'] ?? '退出登录';

  // 语言设置
  String get languageSettings =>
      _localizedValues[locale.languageCode]?['languageSettings'] ?? '语言设置';
  String get languageSettingsSubtitle =>
      _localizedValues[locale.languageCode]?['languageSettingsSubtitle'] ??
      'Language Settings';
  String get selectLanguage =>
      _localizedValues[locale.languageCode]?['selectLanguage'] ?? '选择语言';
  String get languageChinese =>
      _localizedValues[locale.languageCode]?['languageChinese'] ?? '简体中文';
  String get languageEnglish =>
      _localizedValues[locale.languageCode]?['languageEnglish'] ?? 'English';

  // 主题设置
  String get themeSettings =>
      _localizedValues[locale.languageCode]?['themeSettings'] ?? '主题设置';
  String get selectTheme =>
      _localizedValues[locale.languageCode]?['selectTheme'] ?? '选择主题';
  String get themeLight =>
      _localizedValues[locale.languageCode]?['themeLight'] ?? '浅色模式';
  String get themeDark =>
      _localizedValues[locale.languageCode]?['themeDark'] ?? '深色模式';
  String get themeSystem =>
      _localizedValues[locale.languageCode]?['themeSystem'] ?? '跟随系统';

  // 缓存清理
  String get clearCache =>
      _localizedValues[locale.languageCode]?['clearCache'] ?? '清理缓存';
  String get clearCacheMessage =>
      _localizedValues[locale.languageCode]?['clearCacheMessage'] ?? '清理缓存将释放存储空间，不会影响您的账号数据和聊天记录。';
  String get cacheCleared =>
      _localizedValues[locale.languageCode]?['cacheCleared'] ?? '缓存已清理';
  String get clearCacheFailed =>
      _localizedValues[locale.languageCode]?['clearCacheFailed'] ?? '清理失败';
  String get cacheCalculationFailed =>
      _localizedValues[locale.languageCode]?['cacheCalculationFailed'] ?? '无法计算缓存大小';
  String get userCache =>
      _localizedValues[locale.languageCode]?['userCache'] ?? '用户缓存';
  String get imCache =>
      _localizedValues[locale.languageCode]?['imCache'] ?? '消息缓存';
  String get otherCache =>
      _localizedValues[locale.languageCode]?['otherCache'] ?? '其他缓存';
  String get totalCache =>
      _localizedValues[locale.languageCode]?['totalCache'] ?? '总计';

  // 调试选项（仅 Debug 模式）
  String get debugOptions =>
      _localizedValues[locale.languageCode]?['debugOptions'] ?? '调试选项';
  String get clearAllData =>
      _localizedValues[locale.languageCode]?['clearAllData'] ?? '清除所有数据';
  String get clearAllDataMessage =>
      _localizedValues[locale.languageCode]?['clearAllDataMessage'] ??
      '⚠️ 警告：这将删除所有本地数据，包括：\n\n• 用户数据和数据库\n• 消息和聊天记录\n• 所有缓存文件\n\n删除后需要重新登录！';
  String get allDataCleared =>
      _localizedValues[locale.languageCode]?['allDataCleared'] ?? '所有数据已清除，请重启应用';

  // 更多设置
  String get accountSecurity =>
      _localizedValues[locale.languageCode]?['accountSecurity'] ?? '账号安全';
  String get changePassword =>
      _localizedValues[locale.languageCode]?['changePassword'] ?? '修改密码';
  String get deleteAccount =>
      _localizedValues[locale.languageCode]?['deleteAccount'] ?? '删除账号';
  String get deleteAccountTitle =>
      _localizedValues[locale.languageCode]?['deleteAccountTitle'] ?? '删除账号';
  String get deleteAccountWarning =>
      _localizedValues[locale.languageCode]?['deleteAccountWarning'] ??
      '删除账号将永久清除您的所有数据，包括：\n\n• 个人信息\n• 学习记录\n• 聊天消息\n• 收藏内容\n\n此操作不可撤销！';
  String get deleteAccountConfirm =>
      _localizedValues[locale.languageCode]?['deleteAccountConfirm'] ?? '确认删除';
  String get deleteAccountInputHint =>
      _localizedValues[locale.languageCode]?['deleteAccountInputHint'] ?? '请输入"删除"确认';
  String get deleteAccountSuccess =>
      _localizedValues[locale.languageCode]?['deleteAccountSuccess'] ?? '账号已删除';
  String get deleteAccountFailed =>
      _localizedValues[locale.languageCode]?['deleteAccountFailed'] ?? '删除账号失败';
  String get deleteAccountInputMismatch =>
      _localizedValues[locale.languageCode]?['deleteAccountInputMismatch'] ?? '输入不匹配';
  String get deleteAccountConfirmWord =>
      _localizedValues[locale.languageCode]?['deleteAccountConfirmWord'] ?? '删除';
  String get more =>
      _localizedValues[locale.languageCode]?['more'] ?? '更多';
  String get other =>
      _localizedValues[locale.languageCode]?['other'] ?? '其他';
  String get information =>
      _localizedValues[locale.languageCode]?['information'] ?? '信息';
  String get account =>
      _localizedValues[locale.languageCode]?['account'] ?? '账号';
  String get helpFeedback =>
      _localizedValues[locale.languageCode]?['helpFeedback'] ?? '帮助与反馈';
  String get aboutUs =>
      _localizedValues[locale.languageCode]?['aboutUs'] ?? '关于我们';

  // 关于我们页面 - 功能介绍
  String get featureOnlineCourses =>
      _localizedValues[locale.languageCode]?['featureOnlineCourses'] ?? '在线课程';
  String get featureOnlineCoursesDesc =>
      _localizedValues[locale.languageCode]?['featureOnlineCoursesDesc'] ?? '丰富的课程资源，随时随地学习';
  String get featureInstantMessaging =>
      _localizedValues[locale.languageCode]?['featureInstantMessaging'] ?? '即时通讯';
  String get featureInstantMessagingDesc =>
      _localizedValues[locale.languageCode]?['featureInstantMessagingDesc'] ?? '与老师、同学实时交流互动';
  String get featureLearningSpace =>
      _localizedValues[locale.languageCode]?['featureLearningSpace'] ?? '学习空间';
  String get featureLearningSpaceDesc =>
      _localizedValues[locale.languageCode]?['featureLearningSpaceDesc'] ?? '个性化的学习管理和进度追踪';

  // 关于我们页面 - 核心优势
  String get coreAdvantages =>
      _localizedValues[locale.languageCode]?['coreAdvantages'] ?? '核心优势';
  String get coreAdvantage1 =>
      _localizedValues[locale.languageCode]?['coreAdvantage1'] ?? '构建了"教-学-管-评"的闭环生态，全面覆盖教学过程的各个环节';
  String get coreAdvantage2 =>
      _localizedValues[locale.languageCode]?['coreAdvantage2'] ?? '通过资源中心的权限管控，保护核心知识产权，防止教学内容外泄';
  String get coreAdvantage3 =>
      _localizedValues[locale.languageCode]?['coreAdvantage3'] ?? '依托自动化流程，运营效率实现指数级提升，大幅降低人工成本';
  String get coreAdvantage4 =>
      _localizedValues[locale.languageCode]?['coreAdvantage4'] ?? '沉淀可追溯的教学过程数据，为决策优化提供科学支撑';

  // 环境切换
  String get envSwitch =>
      _localizedValues[locale.languageCode]?['envSwitch'] ?? '环境切换';

  String get privacyPolicy =>
      _localizedValues[locale.languageCode]?['privacyPolicy'] ?? '隐私政策';
  String get userAgreement =>
      _localizedValues[locale.languageCode]?['userAgreement'] ?? '用户协议';
  String get agreementLoading =>
      _localizedValues[locale.languageCode]?['agreementLoading'] ?? '加载中...';
  String get agreementLoadFailed =>
      _localizedValues[locale.languageCode]?['agreementLoadFailed'] ?? '加载失败';
  String get agreementRetry =>
      _localizedValues[locale.languageCode]?['agreementRetry'] ?? '重试';
  String get openInBrowser =>
      _localizedValues[locale.languageCode]?['openInBrowser'] ?? '在浏览器中打开';
  String get featureInDevelopment =>
      _localizedValues[locale.languageCode]?['featureInDevelopment'] ?? '功能开发中';

  // 协议弹窗
  String get agreementDialogTitle =>
      _localizedValues[locale.languageCode]?['agreementDialogTitle'] ?? '服务协议和隐私政策';
  String get agreementDialogContent =>
      _localizedValues[locale.languageCode]?['agreementDialogContent'] ??
      '请您仔细阅读并同意《用户协议》和《隐私政策》后，方可使用本应用。';
  String get agreementDialogAgree =>
      _localizedValues[locale.languageCode]?['agreementDialogAgree'] ?? '同意并继续';
  String get agreementDialogDisagree =>
      _localizedValues[locale.languageCode]?['agreementDialogDisagree'] ?? '不同意';
  String get agreementDialogExit =>
      _localizedValues[locale.languageCode]?['agreementDialogExit'] ?? '退出应用';
  String get agreementDialogMustAgree =>
      _localizedValues[locale.languageCode]?['agreementDialogMustAgree'] ?? '您需要同意协议才能使用本应用';
  String get agreementDialogAnd =>
      _localizedValues[locale.languageCode]?['agreementDialogAnd'] ?? '和';

  // 个人中心编辑页面
  String get editProfileTitle =>
      _localizedValues[locale.languageCode]?['editProfileTitle'] ?? '个人中心';
  String get avatar =>
      _localizedValues[locale.languageCode]?['avatar'] ?? '头像';

  // 问题反馈页面扩展
  String get feedbackPlaceholder =>
      _localizedValues[locale.languageCode]?['feedbackPlaceholder'] ??
      '请描述问题发生的场景，并提供产品截图，以便我们更好的排查问题。';
  String get feedbackTypeBug =>
      _localizedValues[locale.languageCode]?['feedbackTypeBug'] ?? '功能异常';
  String get feedbackTypeSuggestion =>
      _localizedValues[locale.languageCode]?['feedbackTypeSuggestion'] ?? '产品建议';
  String get feedbackTypeOther =>
      _localizedValues[locale.languageCode]?['feedbackTypeOther'] ?? '其他问题';

  // 教学反馈类型
  String get teachingFeedbackTitle =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTitle'] ?? '教学反馈';
  String get teachingFeedbackTypeCourseContent =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTypeCourseContent'] ?? '课程内容类';
  String get teachingFeedbackTypeTeacherAndTeaching =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTypeTeacherAndTeaching'] ?? '教师与教学类';
  String get teachingFeedbackTypeLearningEffect =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTypeLearningEffect'] ?? '学习效果类';
  String get teachingFeedbackTypeCourseOperation =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTypeCourseOperation'] ?? '课程运营与体验类';
  String get teachingFeedbackTypeServiceAndSupport =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTypeServiceAndSupport'] ?? '服务与支持类';
  String get teachingFeedbackTypeOtherSuggestion =>
      _localizedValues[locale.languageCode]?['teachingFeedbackTypeOtherSuggestion'] ?? '其他建议';
  String get teachingFeedbackPlaceholder =>
      _localizedValues[locale.languageCode]?['teachingFeedbackPlaceholder'] ??
      '请描述您对课程、教学、学习效果等方面的反馈和建议。';

  String get pleaseSelect =>
      _localizedValues[locale.languageCode]?['pleaseSelect'] ?? '请选择';
  String get feedbackIncludeLog =>
      _localizedValues[locale.languageCode]?['feedbackIncludeLog'] ??
      '附带日志文件（帮助我们更快定位问题）';
  String get imageUploadSuccess =>
      _localizedValues[locale.languageCode]?['imageUploadSuccess'] ?? '图片上传成功';
  String get imageUploadFailed =>
      _localizedValues[locale.languageCode]?['imageUploadFailed'] ?? '图片上传失败';
  String get exportingLogs =>
      _localizedValues[locale.languageCode]?['exportingLogs'] ?? '正在导出日志...';
  String get logExportFailed =>
      _localizedValues[locale.languageCode]?['logExportFailed'] ?? '日志导出失败';
  String get uploadingLogs =>
      _localizedValues[locale.languageCode]?['uploadingLogs'] ?? '正在上传日志...';
  String get logUploadSuccess =>
      _localizedValues[locale.languageCode]?['logUploadSuccess'] ?? '日志上传成功';
  String get logUploadFailed =>
      _localizedValues[locale.languageCode]?['logUploadFailed'] ?? '日志上传失败';
  String get submitFailed =>
      _localizedValues[locale.languageCode]?['submitFailed'] ?? '提交失败';

  // 登录相关
  String get login => _localizedValues[locale.languageCode]?['login'] ?? '登录';
  String get loginWelcome =>
      _localizedValues[locale.languageCode]?['loginWelcome'] ?? 'Hi，欢迎来到Light';
  String get loginSubtitle =>
      _localizedValues[locale.languageCode]?['loginSubtitle'] ?? '欢迎回来，请登录您的账户';
  String get forgotPassword =>
      _localizedValues[locale.languageCode]?['forgotPassword'] ?? '忘记密码?';
  String get loginFailed =>
      _localizedValues[locale.languageCode]?['loginFailed'] ?? '登录失败';
  String get firstLoginChangePassword =>
      _localizedValues[locale.languageCode]?['firstLoginChangePassword'] ?? '首次登录，请修改密码';
  String get testAccounts =>
      _localizedValues[locale.languageCode]?['testAccounts'] ?? '测试账号';
  String get email => _localizedValues[locale.languageCode]?['email'] ?? '邮箱';
  String get website =>
      _localizedValues[locale.languageCode]?['website'] ?? '官网';
  String get phone => _localizedValues[locale.languageCode]?['phone'] ?? '电话';
  String get contactUs =>
      _localizedValues[locale.languageCode]?['contactUs'] ?? '联系我们';
  String get emailHint =>
      _localizedValues[locale.languageCode]?['emailHint'] ?? '请输入邮箱地址';
  String get emailRequired =>
      _localizedValues[locale.languageCode]?['emailRequired'] ?? '请输入邮箱地址';
  String get emailInvalid =>
      _localizedValues[locale.languageCode]?['emailInvalid'] ?? '请输入有效的邮箱地址';
  String get password =>
      _localizedValues[locale.languageCode]?['password'] ?? '密码';
  String get passwordHint =>
      _localizedValues[locale.languageCode]?['passwordHint'] ?? '请输入密码';
  String get passwordRequired =>
      _localizedValues[locale.languageCode]?['passwordRequired'] ?? '请输入密码';
  String get passwordTooShort =>
      _localizedValues[locale.languageCode]?['passwordTooShort'] ?? '密码至少6位';
  String get currentPassword =>
      _localizedValues[locale.languageCode]?['currentPassword'] ?? '当前密码';
  String get enterCurrentPassword =>
      _localizedValues[locale.languageCode]?['enterCurrentPassword'] ?? '请输入当前密码';
  String get newPassword =>
      _localizedValues[locale.languageCode]?['newPassword'] ?? '新密码';
  String get enterNewPassword =>
      _localizedValues[locale.languageCode]?['enterNewPassword'] ?? '请输入新密码';
  String get passwordMinLength =>
      _localizedValues[locale.languageCode]?['passwordMinLength'] ?? '密码长度不能少于8位';
  String get passwordLengthRequirement =>
      _localizedValues[locale.languageCode]?['passwordLengthRequirement'] ?? '密码长度必须在8-20个字符之间';
  String get passwordNeedNumber =>
      _localizedValues[locale.languageCode]?['passwordNeedNumber'] ?? '密码必须包含至少一个数字';
  String get passwordNeedLetter =>
      _localizedValues[locale.languageCode]?['passwordNeedLetter'] ?? '密码必须包含至少一个字母';
  String get passwordNeedSpecial =>
      _localizedValues[locale.languageCode]?['passwordNeedSpecial'] ?? '密码必须包含至少一个特殊字符';
  String get confirmNewPassword =>
      _localizedValues[locale.languageCode]?['confirmNewPassword'] ?? '确认新密码';
  String get pleaseConfirmPassword =>
      _localizedValues[locale.languageCode]?['pleaseConfirmPassword'] ?? '请确认新密码';
  String get passwordMismatch =>
      _localizedValues[locale.languageCode]?['passwordMismatch'] ?? '两次输入的密码不一致';
  String get passwordSameAsOld =>
      _localizedValues[locale.languageCode]?['passwordSameAsOld'] ?? '新密码不能与旧密码相同';
  String get passwordRequirements =>
      _localizedValues[locale.languageCode]?['passwordRequirements'] ?? '密码要求';
  String get passwordRequirementsList =>
      _localizedValues[locale.languageCode]?['passwordRequirementsList'] ?? '• 至少8位字符\n• 包含字母和数字\n• 包含特殊字符';
  String get passwordChangeSuccess =>
      _localizedValues[locale.languageCode]?['passwordChangeSuccess'] ?? '密码修改成功';
  String passwordChangeFailed(String error) =>
      (_localizedValues[locale.languageCode]?['passwordChangeFailed'] ?? '修改密码失败: {error}')
          .replaceAll('{error}', error);
  String get inviteOnlyNotice =>
      _localizedValues[locale.languageCode]?['inviteOnlyNotice'] ??
      '本系统采用邀请制，请联系管理员获取邀请码';

  // 重置密码相关
  String get resetPassword =>
      _localizedValues[locale.languageCode]?['resetPassword'] ?? '找回密码';
  String get verificationCode =>
      _localizedValues[locale.languageCode]?['verificationCode'] ?? '验证码';
  String get getVerificationCode =>
      _localizedValues[locale.languageCode]?['getVerificationCode'] ?? '获取验证码';
  String get verificationCodeRequired =>
      _localizedValues[locale.languageCode]?['verificationCodeRequired'] ?? '请输入验证码';
  String get verificationCodeSent =>
      _localizedValues[locale.languageCode]?['verificationCodeSent'] ?? '验证码已发送';
  String get sendVerificationCodeFailed =>
      _localizedValues[locale.languageCode]?['sendVerificationCodeFailed'] ?? '发送验证码失败';
  String get passwordResetSuccess =>
      _localizedValues[locale.languageCode]?['passwordResetSuccess'] ?? '密码重置成功，请使用新密码登录';
  String get passwordResetFailed =>
      _localizedValues[locale.languageCode]?['passwordResetFailed'] ?? '密码重置失败';

  // 对话框文本
  String get logoutTitle =>
      _localizedValues[locale.languageCode]?['logoutTitle'] ?? '退出登录';
  String get logoutMessage =>
      _localizedValues[locale.languageCode]?['logoutMessage'] ?? '确定要退出登录吗？';

  // 错误信息
  String get errorDefault =>
      _localizedValues[locale.languageCode]?['errorDefault'] ?? '操作失败，请重试';
  String get errorNetwork =>
      _localizedValues[locale.languageCode]?['errorNetwork'] ?? '网络连接失败';
  String get errorServer =>
      _localizedValues[locale.languageCode]?['errorServer'] ?? '服务器异常';
  String get errorAuth =>
      _localizedValues[locale.languageCode]?['errorAuth'] ?? '身份验证失败';

  // 联系人选择器
  String get selectContacts =>
      _localizedValues[locale.languageCode]?['selectContacts'] ?? '选择联系人';
  String get searchContacts =>
      _localizedValues[locale.languageCode]?['searchContacts'] ?? '搜索联系人';
  String get selected =>
      _localizedValues[locale.languageCode]?['selected'] ?? '已选';
  String get people =>
      _localizedValues[locale.languageCode]?['people'] ?? '人';
  String get clearSelection =>
      _localizedValues[locale.languageCode]?['clearSelection'] ?? '清除选择';
  String get noContactsToInvite =>
      _localizedValues[locale.languageCode]?['noContactsToInvite'] ?? '没有可邀请的联系人';
  String get maxSelectionReached =>
      _localizedValues[locale.languageCode]?['maxSelectionReached'] ?? '最多可选择';
  String get inviteSuccess =>
      _localizedValues[locale.languageCode]?['inviteSuccess'] ?? '邀请成功';

  // 群公告编辑
  String get editAnnouncement =>
      _localizedValues[locale.languageCode]?['editAnnouncement'] ?? '编辑公告';
  String get announcementHint =>
      _localizedValues[locale.languageCode]?['announcementHint'] ?? '请输入公告内容...';
  String get clearAnnouncement =>
      _localizedValues[locale.languageCode]?['clearAnnouncement'] ?? '清空公告';
  String get announcementSaved =>
      _localizedValues[locale.languageCode]?['announcementSaved'] ?? '公告已保存';

  String get announcementTitleHint =>
      _localizedValues[locale.languageCode]?['announcementTitleHint'] ??
      '请输入公告标题';

  String get announcementContentHint =>
      _localizedValues[locale.languageCode]?['announcementContentHint'] ??
      '请输入公告内容';

  String get announcementSent =>
      _localizedValues[locale.languageCode]?['announcementSent'] ?? '公告已发送';

  String get send =>
      _localizedValues[locale.languageCode]?['send'] ?? '发送';
  String get discardChanges =>
      _localizedValues[locale.languageCode]?['discardChanges'] ?? '放弃修改';
  String get discardChangesConfirm =>
      _localizedValues[locale.languageCode]?['discardChangesConfirm'] ?? '确定放弃当前的修改吗？';
  String get discard =>
      _localizedValues[locale.languageCode]?['discard'] ?? '放弃';

  // 设备管理
  String get deviceManagement =>
      _localizedValues[locale.languageCode]?['deviceManagement'] ?? '设备管理';
  String get currentDevice =>
      _localizedValues[locale.languageCode]?['currentDevice'] ?? '当前';
  String get loginTime =>
      _localizedValues[locale.languageCode]?['loginTime'] ?? '登录时间';
  String get noOtherDevices =>
      _localizedValues[locale.languageCode]?['noOtherDevices'] ?? '没有其他登录设备';
  String get logoutDevice =>
      _localizedValues[locale.languageCode]?['logoutDevice'] ?? '下线';
  String get logoutDeviceConfirm =>
      _localizedValues[locale.languageCode]?['logoutDeviceConfirm'] ?? '确定要将该设备下线吗？';
  String get logoutDeviceSuccess =>
      _localizedValues[locale.languageCode]?['logoutDeviceSuccess'] ?? '设备已下线';
  String get logoutDeviceFailed =>
      _localizedValues[locale.languageCode]?['logoutDeviceFailed'] ?? '下线失败';
  String get loadingDevices =>
      _localizedValues[locale.languageCode]?['loadingDevices'] ?? '加载设备列表...';
  String get loadDevicesFailed =>
      _localizedValues[locale.languageCode]?['loadDevicesFailed'] ?? '加载设备列表失败';
  String get unknownDevice =>
      _localizedValues[locale.languageCode]?['unknownDevice'] ?? '未知设备';
  String get unknownLocation =>
      _localizedValues[locale.languageCode]?['unknownLocation'] ?? '未知位置';
  String get unknownTime =>
      _localizedValues[locale.languageCode]?['unknownTime'] ?? '未知时间';

  // 群聊邀请
  String get groupInvitations =>
      _localizedValues[locale.languageCode]?['groupInvitations'] ?? '群聊邀请';
  String get noGroupInvitations =>
      _localizedValues[locale.languageCode]?['noGroupInvitations'] ?? '暂无群聊邀请';
  String get reject =>
      _localizedValues[locale.languageCode]?['reject'] ?? '拒绝';
  String get accept =>
      _localizedValues[locale.languageCode]?['accept'] ?? '接受';
  String get decline =>
      _localizedValues[locale.languageCode]?['decline'] ?? '拒绝';
  String get invitedBy =>
      _localizedValues[locale.languageCode]?['invitedBy'] ?? '邀请人';
  String inviter(String name) =>
      (_localizedValues[locale.languageCode]?['inviter'] ?? '邀请人: {name}')
          .replaceAll('{name}', name);
  String get inviteTime =>
      _localizedValues[locale.languageCode]?['inviteTime'] ?? '邀请时间';
  String get acceptSuccess =>
      _localizedValues[locale.languageCode]?['acceptSuccess'] ?? '已接受邀请';
  String get acceptFailed =>
      _localizedValues[locale.languageCode]?['acceptFailed'] ?? '接受失败';
  String get rejectSuccess =>
      _localizedValues[locale.languageCode]?['rejectSuccess'] ?? '已拒绝邀请';
  String get rejectFailed =>
      _localizedValues[locale.languageCode]?['rejectFailed'] ?? '拒绝失败';
  String get declineInvitation =>
      _localizedValues[locale.languageCode]?['declineInvitation'] ?? '拒绝邀请';
  String declineInvitationConfirm(String groupName) =>
      (_localizedValues[locale.languageCode]?['declineInvitationConfirm'] ?? '确定要拒绝加入"{groupName}"吗？')
          .replaceAll('{groupName}', groupName);
  String declinedInvitation(String groupName) =>
      (_localizedValues[locale.languageCode]?['declinedInvitation'] ?? '已拒绝"{groupName}"的邀请')
          .replaceAll('{groupName}', groupName);
  String get declineFailed =>
      _localizedValues[locale.languageCode]?['declineFailed'] ?? '拒绝失败';
  String get loadingInvitations =>
      _localizedValues[locale.languageCode]?['loadingInvitations'] ?? '加载邀请列表...';
  String get loadInvitationsFailed =>
      _localizedValues[locale.languageCode]?['loadInvitationsFailed'] ?? '加载邀请列表失败';
  String get invitesYouToJoin =>
      _localizedValues[locale.languageCode]?['invitesYouToJoin'] ?? '邀请你加入';
  String get setGroupNickname =>
      _localizedValues[locale.languageCode]?['setGroupNickname'] ?? '设置群昵称';
  String joinGroupConfirm(String groupName) =>
      (_localizedValues[locale.languageCode]?['joinGroupConfirm'] ?? '确定要加入"{groupName}"吗？')
          .replaceAll('{groupName}', groupName);
  String get groupNickname =>
      _localizedValues[locale.languageCode]?['groupNickname'] ?? '群昵称';
  String get enterGroupNickname =>
      _localizedValues[locale.languageCode]?['enterGroupNickname'] ?? '请输入群昵称';
  String get join =>
      _localizedValues[locale.languageCode]?['join'] ?? '加入';
  String joinedGroup(String groupName) =>
      (_localizedValues[locale.languageCode]?['joinedGroup'] ?? '已加入"{groupName}"')
          .replaceAll('{groupName}', groupName);
  String get joinFailed =>
      _localizedValues[locale.languageCode]?['joinFailed'] ?? '加入失败';

  // 通讯录
  String get contacts =>
      _localizedValues[locale.languageCode]?['contacts'] ?? '通讯录';
  String get noContactsFound =>
      _localizedValues[locale.languageCode]?['noContactsFound'] ?? '没有找到联系人';
  String get noContacts =>
      _localizedValues[locale.languageCode]?['noContacts'] ?? '暂无联系人';
  String get loadingContacts =>
      _localizedValues[locale.languageCode]?['loadingContacts'] ?? '加载联系人...';
  String get loadContactsFailed =>
      _localizedValues[locale.languageCode]?['loadContactsFailed'] ?? '加载联系人失败';
  String get groupByRole =>
      _localizedValues[locale.languageCode]?['groupByRole'] ?? '按角色';
  String get groupByClass =>
      _localizedValues[locale.languageCode]?['groupByClass'] ?? '按班级';
  String get groupByLetter =>
      _localizedValues[locale.languageCode]?['groupByLetter'] ?? '按字母';
  String get tryOtherSearch =>
      _localizedValues[locale.languageCode]?['tryOtherSearch'] ?? '试试其他关键词';
  String get contactsAddedAfterChat =>
      _localizedValues[locale.languageCode]?['contactsAddedAfterChat'] ?? '联系人会在聊天后添加';

  // 联系人详情
  String get contactInfo =>
      _localizedValues[locale.languageCode]?['contactInfo'] ?? '联系人信息';
  String get sendMessage =>
      _localizedValues[locale.languageCode]?['sendMessage'] ?? '发送消息';
  String get detailInfo =>
      _localizedValues[locale.languageCode]?['detailInfo'] ?? '详细信息';
  String get detailedInfo =>
      _localizedValues[locale.languageCode]?['detailedInfo'] ?? '详细信息';
  String get gender =>
      _localizedValues[locale.languageCode]?['gender'] ?? '性别';
  String get genderMale =>
      _localizedValues[locale.languageCode]?['genderMale'] ?? '男';
  String get genderFemale =>
      _localizedValues[locale.languageCode]?['genderFemale'] ?? '女';
  String get genderUnknown =>
      _localizedValues[locale.languageCode]?['genderUnknown'] ?? '未知';
  String get male =>
      _localizedValues[locale.languageCode]?['male'] ?? '男';
  String get female =>
      _localizedValues[locale.languageCode]?['female'] ?? '女';
  String get unknown =>
      _localizedValues[locale.languageCode]?['unknown'] ?? '未知';

  // 创建群聊
  String get createGroup =>
      _localizedValues[locale.languageCode]?['createGroup'] ?? '创建群聊';
  String get create =>
      _localizedValues[locale.languageCode]?['create'] ?? '创建';
  String get groupNameOptional =>
      _localizedValues[locale.languageCode]?['groupNameOptional'] ?? '群名称（可选）';
  String get groupNameRequired =>
      _localizedValues[locale.languageCode]?['groupNameRequired'] ?? '请输入群名称';
  String get groupNameRequiredHint =>
      _localizedValues[locale.languageCode]?['groupNameRequiredHint'] ?? '请先输入群名称';
  String get groupChatName =>
      _localizedValues[locale.languageCode]?['groupChatName'] ?? '群聊名称';
  String get createGroupSuccess =>
      _localizedValues[locale.languageCode]?['createGroupSuccess'] ?? '群聊创建成功';
  String get groupCreatedSuccess =>
      _localizedValues[locale.languageCode]?['groupCreatedSuccess'] ?? '群聊创建成功';
  String get createFailed =>
      _localizedValues[locale.languageCode]?['createFailed'] ?? '创建失败';
  String defaultGroupName(int count) =>
      (_localizedValues[locale.languageCode]?['defaultGroupName'] ?? '群聊({count}人)')
          .replaceAll('{count}', count.toString());

  // 消息多选操作
  String messagesCount(int count) =>
      (_localizedValues[locale.languageCode]?['messagesCount'] ?? '{count} 条消息')
          .replaceAll('{count}', count.toString());
  String get forwarded =>
      _localizedValues[locale.languageCode]?['forwarded'] ?? '已转发';
  String get deleteMessages =>
      _localizedValues[locale.languageCode]?['deleteMessages'] ?? '删除消息';
  String get messagesDeleted =>
      _localizedValues[locale.languageCode]?['messagesDeleted'] ?? '消息已删除';
  String get deleteFailed =>
      _localizedValues[locale.languageCode]?['deleteFailed'] ?? '删除失败';
  String get forwardMessages =>
      _localizedValues[locale.languageCode]?['forwardMessages'] ?? '转发消息';
  String get forwardFailed =>
      _localizedValues[locale.languageCode]?['forwardFailed'] ?? '转发失败';
  String get pleaseSelectMessages =>
      _localizedValues[locale.languageCode]?['pleaseSelectMessages'] ?? '请选择消息';
  String get copySuccess =>
      _localizedValues[locale.languageCode]?['copySuccess'] ?? '已复制';

  // 消息类型占位
  String get messageTypeImage =>
      _localizedValues[locale.languageCode]?['messageTypeImage'] ?? '[图片]';
  String get messageTypeFile =>
      _localizedValues[locale.languageCode]?['messageTypeFile'] ?? '[文件]';
  String get messageTypeAudio =>
      _localizedValues[locale.languageCode]?['messageTypeAudio'] ?? '[语音]';
  String get messageTypeVideo =>
      _localizedValues[locale.languageCode]?['messageTypeVideo'] ?? '[视频]';
  String get messageTypeLocation =>
      _localizedValues[locale.languageCode]?['messageTypeLocation'] ?? '[位置]';
  String get messageTypeSystem =>
      _localizedValues[locale.languageCode]?['messageTypeSystem'] ?? '[系统消息]';
  String get messageTypeUnknown =>
      _localizedValues[locale.languageCode]?['messageTypeUnknown'] ?? '[未知消息]';

  // 消息操作
  String get me =>
      _localizedValues[locale.languageCode]?['me'] ?? '我';
  String get viewMessage =>
      _localizedValues[locale.languageCode]?['viewMessage'] ?? '查看';
  String get copy =>
      _localizedValues[locale.languageCode]?['copy'] ?? '复制';
  String get forward =>
      _localizedValues[locale.languageCode]?['forward'] ?? '转发';
  String get reply =>
      _localizedValues[locale.languageCode]?['reply'] ?? '回复';
  String get multiSelect =>
      _localizedValues[locale.languageCode]?['multiSelect'] ?? '多选';
  String get recall =>
      _localizedValues[locale.languageCode]?['recall'] ?? '撤回';
  String get quote =>
      _localizedValues[locale.languageCode]?['quote'] ?? '引用';
  String get recallMessage =>
      _localizedValues[locale.languageCode]?['recallMessage'] ?? '撤回消息';
  String get recallSuccess =>
      _localizedValues[locale.languageCode]?['recallSuccess'] ?? '消息已撤回';
  String get recallFailed =>
      _localizedValues[locale.languageCode]?['recallFailed'] ?? '撤回失败';
  String get recallTimeout =>
      _localizedValues[locale.languageCode]?['recallTimeout'] ?? '超过2分钟的消息无法撤回';

  // 附件选择
  String get imagePickFailed =>
      _localizedValues[locale.languageCode]?['imagePickFailed'] ?? '图片选择失败';
  String get videoPickFailed =>
      _localizedValues[locale.languageCode]?['videoPickFailed'] ?? '视频选择失败';
  String get filePickFailed =>
      _localizedValues[locale.languageCode]?['filePickFailed'] ?? '文件选择失败';
  String get album =>
      _localizedValues[locale.languageCode]?['album'] ?? '相册';
  String get camera =>
      _localizedValues[locale.languageCode]?['camera'] ?? '拍照';
  String get video =>
      _localizedValues[locale.languageCode]?['video'] ?? '视频';
  String get file =>
      _localizedValues[locale.languageCode]?['file'] ?? '文件';

  // 转发消息
  String get forwardTo =>
      _localizedValues[locale.languageCode]?['forwardTo'] ?? '转发到';
  String get searchConversation =>
      _localizedValues[locale.languageCode]?['searchConversation'] ?? '搜索会话';
  String get noConversations =>
      _localizedValues[locale.languageCode]?['noConversations'] ?? '暂无会话';
  String get groupChat =>
      _localizedValues[locale.languageCode]?['groupChat'] ?? '群聊';

  // 社区类型
  String get communityTypeTraining =>
      _localizedValues[locale.languageCode]?['communityTypeTraining'] ?? '培训社区';
  String get communityTypeCooperation =>
      _localizedValues[locale.languageCode]?['communityTypeCooperation'] ?? '合作社区';
  String get communityTypeEmployee =>
      _localizedValues[locale.languageCode]?['communityTypeEmployee'] ?? '员工社区';

  /// 根据社区类型值获取国际化名称
  String getCommunityTypeName(int type) {
    switch (type) {
      case 1:
        return communityTypeTraining;
      case 2:
        return communityTypeCooperation;
      case 3:
        return communityTypeEmployee;
      default:
        return communityTypeTraining;
    }
  }

  // 消息编辑和回复
  String get editMessage =>
      _localizedValues[locale.languageCode]?['editMessage'] ?? '编辑消息';
  String replyTo(String name) =>
      (_localizedValues[locale.languageCode]?['replyTo'] ?? '回复 {name}')
          .replaceAll('{name}', name);
  String get edited =>
      _localizedValues[locale.languageCode]?['edited'] ?? '已编辑';
  String get imageMessage =>
      _localizedValues[locale.languageCode]?['imageMessage'] ?? '[图片]';
  String get fileMessage =>
      _localizedValues[locale.languageCode]?['fileMessage'] ?? '[文件]';
  String get audioMessage =>
      _localizedValues[locale.languageCode]?['audioMessage'] ?? '[语音]';
  String get videoMessage =>
      _localizedValues[locale.languageCode]?['videoMessage'] ?? '[视频]';
  String get messageText =>
      _localizedValues[locale.languageCode]?['messageText'] ?? '[消息]';
  String forwardedMessages(int count) =>
      (_localizedValues[locale.languageCode]?['forwardedMessages'] ?? '已转发 {count} 条消息')
          .replaceAll('{count}', count.toString());
  String forwardPartialSuccess(int success, int skipped) =>
      (_localizedValues[locale.languageCode]?['forwardPartialSuccess'] ??
              '已转发 {success} 条，{skipped} 条无法转发')
          .replaceAll('{success}', success.toString())
          .replaceAll('{skipped}', skipped.toString());
  String get forwardFailedMediaNotReady =>
      _localizedValues[locale.languageCode]?['forwardFailedMediaNotReady'] ??
      '媒体消息未准备好，请稍后重试';
  String deletedMessages(int count) =>
      (_localizedValues[locale.languageCode]?['deletedMessages'] ?? '已删除 {count} 条消息')
          .replaceAll('{count}', count.toString());
  String deleteMessagesConfirm(int count) =>
      (_localizedValues[locale.languageCode]?['deleteMessagesConfirmWithCount'] ?? '确定删除选中的 {count} 条消息吗？')
          .replaceAll('{count}', count.toString());
  String get view =>
      _localizedValues[locale.languageCode]?['view'] ?? '查看';

  // 消息搜索
  String get searchChatHistoryHint =>
      _localizedValues[locale.languageCode]?['searchChatHistoryHint'] ?? '输入关键词搜索聊天记录';
  String get noMessagesFound =>
      _localizedValues[locale.languageCode]?['noMessagesFound'] ?? '没有找到相关消息';
  String get tryOtherKeywords =>
      _localizedValues[locale.languageCode]?['tryOtherKeywords'] ?? '试试其他关键词';
  String get searching =>
      _localizedValues[locale.languageCode]?['searching'] ?? '搜索中...';
  String get searchFailed =>
      _localizedValues[locale.languageCode]?['searchFailed'] ?? '搜索失败';
  String get searchConversations =>
      _localizedValues[locale.languageCode]?['searchConversations'] ?? '搜索会话';

  // 消息状态
  String get tapToRetry =>
      _localizedValues[locale.languageCode]?['tapToRetry'] ?? '点击重试';
  String get sendFailedTapToRetry =>
      _localizedValues[locale.languageCode]?['sendFailedTapToRetry'] ?? '发送失败，点击重试';
  String get sendFailed =>
      _localizedValues[locale.languageCode]?['sendFailed'] ?? '发送失败';
  String get sendSuccess =>
      _localizedValues[locale.languageCode]?['sendSuccess'] ?? '发送成功';
  String get preparing =>
      _localizedValues[locale.languageCode]?['preparing'] ?? '准备中...';
  String get imageLoadFailed =>
      _localizedValues[locale.languageCode]?['imageLoadFailed'] ?? '图片加载失败';
  String get videoLoadFailed =>
      _localizedValues[locale.languageCode]?['videoLoadFailed'] ?? '视频加载失败';
  String get playbackFailed =>
      _localizedValues[locale.languageCode]?['playbackFailed'] ?? '播放失败';
  String get retrying =>
      _localizedValues[locale.languageCode]?['retrying'] ?? '重试中...';
  String get unknownError =>
      _localizedValues[locale.languageCode]?['unknownError'] ?? '未知错误';

  // 消息编辑状态
  String get messageEdited =>
      _localizedValues[locale.languageCode]?['messageEdited'] ?? '消息已编辑';
  String get messageNotFound =>
      _localizedValues[locale.languageCode]?['messageNotFound'] ?? '消息不存在';
  String get canOnlyEditOwnMessage =>
      _localizedValues[locale.languageCode]?['canOnlyEditOwnMessage'] ?? '只能编辑自己的消息';
  String get cannotEditRetractedMessage =>
      _localizedValues[locale.languageCode]?['cannotEditRetractedMessage'] ?? '已撤回的消息无法编辑';
  String get messageContentUnchanged =>
      _localizedValues[locale.languageCode]?['messageContentUnchanged'] ?? '消息内容未改变';
  String get messageCannotBeEmpty =>
      _localizedValues[locale.languageCode]?['messageCannotBeEmpty'] ?? '消息内容不能为空';
  String get editFailed =>
      _localizedValues[locale.languageCode]?['editFailed'] ?? '编辑失败';

  // 消息撤回状态
  String get messageRetracted =>
      _localizedValues[locale.languageCode]?['messageRetracted'] ?? '消息已撤回';
  String get canOnlyRetractOwnMessage =>
      _localizedValues[locale.languageCode]?['canOnlyRetractOwnMessage'] ?? '只能撤回自己的消息';
  String get retractTimeLimitExceeded =>
      _localizedValues[locale.languageCode]?['retractTimeLimitExceeded'] ?? '消息已超过可撤回时间';
  String get messageAlreadyRetracted =>
      _localizedValues[locale.languageCode]?['messageAlreadyRetracted'] ?? '消息已被撤回';
  String get retractFailed =>
      _localizedValues[locale.languageCode]?['retractFailed'] ?? '撤回失败';

  // 消息删除
  String get messageDeleted =>
      _localizedValues[locale.languageCode]?['messageDeleted'] ?? '消息已删除';
  String get messageRecalled =>
      _localizedValues[locale.languageCode]?['messageRecalled'] ?? '消息已撤回';

  // 消息撤回
  String get youRecalledMessage =>
      _localizedValues[locale.languageCode]?['youRecalledMessage'] ?? '你撤回了一条消息';
  String get otherRecalledMessage =>
      _localizedValues[locale.languageCode]?['otherRecalledMessage'] ?? '对方撤回了一条消息';
  String recalledMessageWithName(String name) =>
      (_localizedValues[locale.languageCode]?['recalledMessageWithName'] ?? '{name}撤回了一条消息')
          .replaceAll('{name}', name);
  String get reedit =>
      _localizedValues[locale.languageCode]?['reedit'] ?? '重新编辑';

  // 加入群聊
  String get joinGroup =>
      _localizedValues[locale.languageCode]?['joinGroup'] ?? '加入群聊';
  String get joinGroupFailed =>
      _localizedValues[locale.languageCode]?['joinGroupFailed'] ?? '加入群聊失败';
  String get enterGroupId =>
      _localizedValues[locale.languageCode]?['enterGroupId'] ?? '请输入群ID';
  String get groupIdHint =>
      _localizedValues[locale.languageCode]?['groupIdHint'] ?? '输入群名称';
  String get groupIdHelperText =>
      _localizedValues[locale.languageCode]?['groupIdHelperText'] ?? '只需输入群名称，无需完整地址';

  // 文件消息
  String get unknownSize =>
      _localizedValues[locale.languageCode]?['unknownSize'] ?? '未知大小';

  // 首页
  String get noCoursesToLearn =>
      _localizedValues[locale.languageCode]?['noCoursesToLearn'] ?? '您目前没有待学习的课程';

  // 消息加载
  String get messageLoadError =>
      _localizedValues[locale.languageCode]?['messageLoadError'] ?? '消息加载异常';
  String get loadMoreHistory =>
      _localizedValues[locale.languageCode]?['loadMoreHistory'] ?? '加载更多历史消息';
  String get serverHasMoreHistory =>
      _localizedValues[locale.languageCode]?['serverHasMoreHistory'] ?? '服务器还有更多历史消息';
  String get tapToLoadOlderMessages =>
      _localizedValues[locale.languageCode]?['tapToLoadOlderMessages'] ?? '点击加载更早的聊天记录';
  String get firstLoginSyncHint =>
      _localizedValues[locale.languageCode]?['firstLoginSyncHint'] ?? '首次登录需要同步历史数据';
  String get syncingMessages =>
      _localizedValues[locale.languageCode]?['syncingMessages'] ?? '正在同步消息...';
  String get renderErrorHint =>
      _localizedValues[locale.languageCode]?['renderErrorHint'] ?? '页面渲染出现问题，请返回重试';
  String get goBack =>
      _localizedValues[locale.languageCode]?['goBack'] ?? '返回';

  // 会话列表
  String get noMessages =>
      _localizedValues[locale.languageCode]?['noMessages'] ?? '[暂无消息]';
  String get draft =>
      _localizedValues[locale.languageCode]?['draft'] ?? '[草稿]';
  String get typing =>
      _localizedValues[locale.languageCode]?['typing'] ?? '正在输入...';

  // 多选模式
  String selectedCount(int count) =>
      (_localizedValues[locale.languageCode]?['selectedCount'] ?? '已选择 {count} 条')
          .replaceAll('{count}', count.toString());
  String get selectMessages =>
      _localizedValues[locale.languageCode]?['selectMessages'] ?? '选择消息';

  // 联系人角色
  String get admin =>
      _localizedValues[locale.languageCode]?['admin'] ?? '管理员';

  // @提及
  String get selectMember =>
      _localizedValues[locale.languageCode]?['selectMember'] ?? '选择成员';
  String get memberNicknameIncomplete =>
      _localizedValues[locale.languageCode]?['memberNicknameIncomplete'] ??
      '部分成员信息不完整';

  // 日期时间
  String get today =>
      _localizedValues[locale.languageCode]?['today'] ?? '今天';
  String get yesterday =>
      _localizedValues[locale.languageCode]?['yesterday'] ?? '昨天';
  String get tomorrow =>
      _localizedValues[locale.languageCode]?['tomorrow'] ?? '明天';
  String get justNow =>
      _localizedValues[locale.languageCode]?['justNow'] ?? '刚刚';
  String get weekdayMonday =>
      _localizedValues[locale.languageCode]?['weekdayMonday'] ?? '周一';
  String get weekdayTuesday =>
      _localizedValues[locale.languageCode]?['weekdayTuesday'] ?? '周二';
  String get weekdayWednesday =>
      _localizedValues[locale.languageCode]?['weekdayWednesday'] ?? '周三';
  String get weekdayThursday =>
      _localizedValues[locale.languageCode]?['weekdayThursday'] ?? '周四';
  String get weekdayFriday =>
      _localizedValues[locale.languageCode]?['weekdayFriday'] ?? '周五';
  String get weekdaySaturday =>
      _localizedValues[locale.languageCode]?['weekdaySaturday'] ?? '周六';
  String get weekdaySunday =>
      _localizedValues[locale.languageCode]?['weekdaySunday'] ?? '周日';

  // 本地化数据
  static final Map<String, Map<String, String>> _localizedValues = {
    'zh': {
      'appName': 'Light',
      'appVersion': '1.0.0',
      'splashAppName': '光遇Light',
      'splashSlogan': '让陪伴 更有温度',
      'tabHome': '首页',
      'tabWorkspace': '工作台',
      'tabMessages': '消息',
      'tabProfile': '我的',
      'tabStudy': '学习',
      'homeWelcome': '欢迎使用',
      'homeGreeting': 'Hi，{name}',
      'homeGreetingSubtitle': '继续您的学习之旅~',
      'homeGreetingSubtitleTeaching': '继续您的教学之旅~',
      'greetingMorning': '早上好',
      'greetingAfternoon': '下午好',
      'greetingEvening': '晚上好',
      'greetingNight': '夜深了',
      'allCourses': '全部课程',
      'courseDetail': '课程详情',
      'lessonDetail': '小节详情',
      'homeViewAllCourses': '查看',
      'homeAllCourses': '全部课程',
      'homeViewAllCoursesSuffix': '~',
      'defaultUserName': '用户',
      'notLoggedIn': '未登录',
      'workspaceTitle': '工作台',
      'workspaceTools': '常用工具',
      'workspaceEmpty': '暂无功能',
      'workspaceLearningStats': '学习统计',
      'workspaceHomeworkGroup': '作业',
      'workspaceCourseList': '课程表',
      'workspaceNewHomework': '新建作业',
      'workspaceHomeworkList': '作业列表',
      'workspaceTeachingFeedback': '教学反馈',
      'workspaceViewFeedback': '查看反馈',
      'workspaceResourceCenter': '资料中心',
      'workspaceCourseListDesc': '查看所有课程和章节',
      'workspaceNewHomeworkDesc': '创建新的作业任务',
      'workspaceHomeworkListDesc': '查看已发布的作业',
      'studyComingSoon': '学习功能即将上线',
      'mySchedule': '我的课表',
      'teacherSchedule': '教师课表',
      'classSchedule': '班级课表',
      'classCourseList': '班级课程列表',
      'classList': '班级列表',
      'lessonTypeLive': '直播课',
      'lessonTypeVideo': '录播课',
      'lessonTypeText': '图文课',
      'lessonTypeDiscussion': '讨论课',
      'lessonTypeAssignment': '作业',
      'lessonStatusNotStarted': '未开始',
      'lessonStatusInProgress': '进行中',
      'lessonStatusCompleted': '已完成',
      'lessonActionExpired': '已过期',
      'lessonActionStudy': '去学习',
      'lessonActionLearn': '学习',
      'lessonActionEnterLive': '进入直播',
      'lessonActionJoinDiscussion': '参与讨论',
      'lessonActionLiveEnded': '直播已结束',
      'lessonActionDiscussionEnded': '讨论已结束',
      'lessonHintLiveZoom': '将前往zoom参加直播课',
      'lessonHintDiscussionChat': '进入群聊参与讨论',
      'lessonHintAssignmentSubmit': '请前往班级群聊上传作业',
      'liveLinkUnavailable': '直播链接不可用',
      'cannotOpenLiveLink': '无法打开直播链接，请检查是否安装了相应的应用',
      'openLiveFailed': '打开直播失败',
      'lessonAvailableOnTemplate': '{date} 可进入',
      'otherCourses': '其他课程',
      // 学习统计
      'myLearningStatistics': '我的学习统计',
      'showingClassesYouTeach': '以下显示您任教的班级',
      'classLearningStatistics': '班级学习统计',
      'myLearningStatisticsDesc': '查看自己的学习进度和未完成课节',
      'selectClassToView': '请选择要查看的班级',
      'classLearningStatisticsDesc': '查看班级学员的学习完成情况',
      'overdueLessons': '已逾期课程',
      'incompleteLessons': '未完成课程',
      'overdueTag': '已逾期',
      'completedPercent': '完成{percent}%',
      'deadlineAt': '截止于 {datetime}',
      'learner': '学员',
      'completionRate': '完成度',
      'overdueCount': '逾期 {count}',
      'noLearners': '暂无学员',
      'month1': '第一个月',
      'month2': '第二个月',
      'month3': '第三个月',
      'month4': '第四个月',
      'month5': '第五个月',
      'month6': '第六个月',
      'month7': '第七个月',
      'month8': '第八个月',
      'month9': '第九个月',
      'month10': '第十个月',
      'month11': '第十一个月',
      'month12': '第十二个月',
      'roleTeacher': '老师',
      'roleStudent': '学生',
      'roleAdmin': '管理员',
      'lessonRoleSeniorTeacher': '大使',
      'lessonRoleTeacher': '教师',
      'lessonRoleAssistant': '助教',
      'feedbackTitle': '产品反馈',
      'feedbackType': '问题类型',
      'feedbackDescription': '问题描述',
      'feedbackImages': '上传截图',
      'feedbackSubmitSuccess': '反馈提交成功，感谢您的反馈！',
      'homeworkTitle': '作业标题',
      'homeworkDescription': '作业要求',
      'courseContent': '课程内容',
      'homeworkDeadline': '截止时间',
      'homeworkAttachments': '附件',
      'homeworkSaveDraft': '保存草稿',
      'homeworkPublish': '发布作业',
      'draftFound': '发现草稿',
      'draftFoundMessage': '检测到上次保存的草稿，是否继续编辑？',
      'useDraft': '使用草稿',
      'dontUseDraft': '不使用',
      'draftRestored': '已恢复草稿',
      'homeworkEmpty': '暂无作业',
      'selectClass': '选择班级',
      'relatedClass': '关联班级',
      'assignmentName': '作业名称',
      'relatedChapter': '所属章节',
      'timezone': '时区',
      'selectTimezone': '选择时区',
      // 时区城市名称
      'timezoneCityBeijingShanghai': '北京/上海',
      'timezoneCityHongKong': '香港',
      'timezoneCityTaipei': '台北',
      'timezoneCitySingapore': '新加坡',
      'timezoneCityTokyo': '东京',
      'timezoneCitySeoul': '首尔',
      'timezoneCityBangkok': '曼谷',
      'timezoneCityDubai': '迪拜',
      'timezoneCityMumbai': '孟买',
      'timezoneCityLondon': '伦敦',
      'timezoneCityParis': '巴黎',
      'timezoneCityBerlin': '柏林',
      'timezoneCityMoscow': '莫斯科',
      'timezoneCityNewYork': '纽约',
      'timezoneCityChicago': '芝加哥',
      'timezoneCityDenver': '丹佛',
      'timezoneCityLosAngeles': '洛杉矶',
      'timezoneCityVancouver': '温哥华',
      'timezoneCityToronto': '多伦多',
      'timezoneCitySaoPaulo': '圣保罗',
      'timezoneCitySydney': '悉尼',
      'timezoneCityMelbourne': '墨尔本',
      'timezoneCityAuckland': '奥克兰',
      'courseTime': '课程时间',
      'selectTeacher': '老师',
      'preview': '预览',
      'submitAssignment': '交作业',
      'goToChatToSubmit': '请前往班级群聊上传作业',
      'homeworkCreateSuccess': '作业创建成功！',
      'homeworkCreateFailed': '创建作业失败：{error}',
      'waitForUpload': '请等待附件上传完成',
      // 作业表单
      'saveDraft': '存草稿',
      'draftSavedSuccess': '草稿保存成功',
      'relatedCourse': '关联课程',
      'enterAssignmentName': '请输入作业名称',
      'enterCourseContent': '请输入课程内容',
      'untitledAssignment': '未命名作业',
      'loadClassDataFailed': '加载班级数据失败',
      'loadChaptersFailed': '加载章节失败',
      'pleaseSelectClassFirst': '请先选择班级',
      'noCoursesInClass': '该班级暂无课程',
      'pleaseSelectCourseFirst': '请先选择课程',
      'noChaptersInCourse': '该课程暂无章节',
      'noTeachersInClass': '该班级暂无老师',
      'pleaseSelectClass': '请选择班级',
      'pleaseSelectCourse': '请选择课程',
      'pleaseSelectChapter': '请选择章节',
      'pleaseSelectTimezone': '请选择时区',
      'pleaseSelectCourseTime': '请选择课程时间',
      'pleaseSelectTeacher': '请选择老师',
      'uploadAttachment': '上传附件',
      // 作业表单扩展
      'pleaseEnterLabel': '请输入{label}',
      'attachmentFormatHint': '支持pdf、ppt、png、jpeg格式文件，大小不超过20mb',
      'maxFilesExceeded': '最多只能上传 {maxFiles} 个文件',
      'fileSizeExceeded': '文件大小 {sizeMB}MB 超过限制（最大 20MB）',
      'pickFileFailed': '选择文件失败: {error}',
      'uploadFailed': '上传失败',
      'selectCourse': '选择课程',
      'selectChapter': '选择章节',
      'selectTeacherTitle': '选择老师',
      'courseName': '课程名称',
      'fileInfoIncomplete': '文件信息不完整',
      'fileProcessing': '文件正在处理中，请稍后重试',
      'noLessons': '暂无课节',
      'lessonStatusEnded': '已结束',
      'recordedVideo': '录播视频',
      'teachingNotes': '教学备注',
      'discussionGroup': '讨论群',
      'classGroupChat': '班级群聊',
      'monthDayWeekday': '{month}月{day}日 {weekday}',
      'messagesTitle': '消息中心',
      'messagesChat': '聊天',
      'groupDetail': '群聊详情',
      'groupMembers': '群成员',
      'viewAllGroupMembers': '查看全部群成员',
      'groupMembersCount': '{count}人',
      'viewAllMembers': '查看全部 {count} 人',
      'leaveGroup': '退出群聊',
      'leaveGroupConfirm': '确定要退出该群聊吗？',
      'leftGroup': '已退出群聊',
      'leaveFailed': '退出失败',
      'groupOwner': '群主',
      'groupAdmin': '管理员',
      'anonymous': '匿名',
      'anonymousMember': '匿名成员',
      'setAdmin': '设为管理员',
      'removeAdmin': '取消管理员',
      'transferOwner': '转让群主',
      'transferOwnerConfirm': '确定要将群主转让给该成员吗？转让后您将成为管理员。',
      'transferOwnerSuccess': '群主已转让',
      'disbandGroup': '解散群聊',
      'disbandGroupConfirm': '确定要解散该群聊吗？解散后所有成员将被移出，且无法恢复。',
      'disbandGroupSuccess': '群聊已解散',
      'inviteMembers': '邀请成员',
      'removeMember': '移出群聊',
      'removeMemberConfirm': '确定要将该成员移出群聊吗？',
      'removeMemberSuccess': '成员已移出',
      'operationFailed': '操作失败',
      'groupAnnouncement': '群公告',
      'noAnnouncement': '暂无公告',
      'announcement': '公告',
      'searchMembers': '搜索成员',
      'noMembersFound': '未找到相关成员',
      'noMembers': '暂无成员',
      'noMembersToRemove': '没有可移除的成员',
      'confirmRemove': '确认移除',
      'removeMembersConfirm': '确定要将 {count} 名成员移出群聊吗？',
      'removeMembersSuccess': '成功移除 {count} 名成员',
      'removeMembersPartial': '成功移除 {success} 名，{fail} 名失败',
      'loadFailed': '加载失败',
      'viewClassMembers': '查看班级成员',
      'all': '全部',
      'students': '学生',
      'teachers': '教师',
      'admin': '管理员',
      'teacher': '教师',
      'noContacts': '暂无联系人',
      'contacts': '通讯录',
      'chatSettings': '聊天设置',
      'muteNotifications': '消息免打扰',
      'pinChat': '置顶聊天',
      'searchChatHistory': '查找聊天内容',
      'searchMessages': '搜索消息',
      'clearChatHistory': '清空聊天记录',
      'clearChatHistoryConfirm': '确定要清空与该联系人的聊天记录吗？',
      'clear': '清空',
      'chatHistoryCleared': '聊天记录已清空',
      'mediaFiles': '媒体文件',
      'allMedia': '全部',
      'images': '图片',
      'files': '文件',
      'audioVideo': '音视频',
      'noMediaFiles': '暂无媒体文件',
      'saveToContacts': '保存到通讯录',
      'saveToContactsFailed': '保存失败',
      'removeFromContactsFailed': '移除失败',
      'clearGroupChatHistoryConfirm': '确定要清空该群的聊天记录吗？清空后将无法恢复。',
      'loading': '加载中...',
      'refresh': '刷新',
      'loadMore': '加载更多',
      'noData': '暂无数据',
      'noClasses': '暂无班级',
      'networkError': '网络连接异常',
      'serverError': '服务器错误，请稍后重试',
      'sessionExpired': '登录凭证已过期',
      'pleaseLoginAgain': '请重新登录',
      'accountConflict': '账号在其他设备登录',
      'connectionUnstable': '连接不稳定',
      'loginInvalidCredentials': '邮箱或密码错误',
      'retry': '重试',
      'confirm': '确认',
      'cancel': '取消',
      'skip': '跳过',
      'save': '保存',
      'submit': '提交',
      'edit': '编辑',
      'delete': '删除',
      'search': '搜索',
      'profileTitle': '个人中心',
      'profileInfo': '个人信息',
      'profileSettings': '设置',
      'profileLogout': '退出登录',
      'languageSettings': '语言设置',
      'languageSettingsSubtitle': 'Language Settings',
      'selectLanguage': '选择语言',
      'languageChinese': '简体中文',
      'languageEnglish': 'English',
      'themeSettings': '主题设置',
      'selectTheme': '选择主题',
      'themeLight': '浅色模式',
      'themeDark': '深色模式',
      'themeSystem': '跟随系统',
      'clearCache': '清理缓存',
      'clearCacheMessage': '清理缓存将释放存储空间，不会影响您的账号数据和聊天记录。',
      'cacheCleared': '缓存已清理',
      'clearCacheFailed': '清理失败',
      'cacheCalculationFailed': '无法计算缓存大小',
      'userCache': '用户缓存',
      'imCache': '消息缓存',
      'otherCache': '其他缓存',
      'totalCache': '总计',
      'debugOptions': '调试选项',
      'clearAllData': '清除所有数据',
      'clearAllDataMessage': '⚠️ 警告：这将删除所有本地数据，包括：\n\n• 用户数据和数据库\n• 消息和聊天记录\n• 所有缓存文件\n\n删除后需要重新登录！',
      'allDataCleared': '所有数据已清除，请重启应用',
      'accountSecurity': '账号安全',
      'changePassword': '修改密码',
      'deleteAccount': '删除账号',
      'deleteAccountTitle': '删除账号',
      'deleteAccountWarning': '删除账号将永久清除您的所有数据，包括：\n\n• 个人信息\n• 学习记录\n• 聊天消息\n• 收藏内容\n\n此操作不可撤销！',
      'deleteAccountConfirm': '确认删除',
      'deleteAccountInputHint': '请输入"删除"确认',
      'deleteAccountSuccess': '账号已删除',
      'deleteAccountFailed': '删除账号失败',
      'deleteAccountInputMismatch': '输入不匹配',
      'deleteAccountConfirmWord': '删除',
      'more': '更多',
      'helpFeedback': '帮助与反馈',
      'aboutUs': '关于我们',
      // 关于我们页面 - 功能介绍
      'featureOnlineCourses': '在线课程',
      'featureOnlineCoursesDesc': '丰富的课程资源，随时随地学习',
      'featureInstantMessaging': '即时通讯',
      'featureInstantMessagingDesc': '与老师、同学实时交流互动',
      'featureLearningSpace': '学习空间',
      'featureLearningSpaceDesc': '个性化的学习管理和进度追踪',
      // 关于我们页面 - 核心优势
      'coreAdvantages': '核心优势',
      'coreAdvantage1': '构建了"教-学-管-评"的闭环生态，全面覆盖教学过程的各个环节',
      'coreAdvantage2': '通过资源中心的权限管控，保护核心知识产权，防止教学内容外泄',
      'coreAdvantage3': '依托自动化流程，运营效率实现指数级提升，大幅降低人工成本',
      'coreAdvantage4': '沉淀可追溯的教学过程数据，为决策优化提供科学支撑',
      // 环境切换
      'envSwitch': '环境切换',
      'privacyPolicy': '隐私政策',
      'userAgreement': '用户协议',
      'agreementLoading': '加载中...',
      'agreementLoadFailed': '加载失败',
      'agreementRetry': '重试',
      'openInBrowser': '在浏览器中打开',
      'featureInDevelopment': '功能开发中',
      // 协议弹窗
      'agreementDialogTitle': '服务协议和隐私政策',
      'agreementDialogContent': '请您仔细阅读并同意《用户协议》和《隐私政策》后，方可使用本应用。',
      'agreementDialogAgree': '同意并继续',
      'agreementDialogDisagree': '不同意',
      'agreementDialogExit': '退出应用',
      'agreementDialogMustAgree': '您需要同意协议才能使用本应用',
      'agreementDialogAnd': '和',
      'editProfileTitle': '个人中心',
      'avatar': '头像',
      'feedbackPlaceholder': '请描述问题发生的场景，并提供产品截图，以便我们更好的排查问题。',
      'feedbackTypeBug': '功能异常',
      'feedbackTypeSuggestion': '产品建议',
      'feedbackTypeOther': '其他问题',
      'teachingFeedbackTitle': '教学反馈',
      'teachingFeedbackTypeCourseContent': '课程内容类',
      'teachingFeedbackTypeTeacherAndTeaching': '教师与教学类',
      'teachingFeedbackTypeLearningEffect': '学习效果类',
      'teachingFeedbackTypeCourseOperation': '课程运营与体验类',
      'teachingFeedbackTypeServiceAndSupport': '服务与支持类',
      'teachingFeedbackTypeOtherSuggestion': '其他建议',
      'teachingFeedbackPlaceholder': '请描述您对课程、教学、学习效果等方面的反馈和建议。',
      'pleaseSelect': '请选择',
      'feedbackIncludeLog': '附带日志文件（帮助我们更快定位问题）',
      'imageUploadSuccess': '图片上传成功',
      'imageUploadFailed': '图片上传失败',
      'exportingLogs': '正在导出日志...',
      'logExportFailed': '日志导出失败',
      'uploadingLogs': '正在上传日志...',
      'logUploadSuccess': '日志上传成功',
      'logUploadFailed': '日志上传失败',
      'submitFailed': '提交失败',
      'login': '登录',
      'loginWelcome': 'Hi，欢迎来到Light',
      'loginSubtitle': '欢迎回来，请登录您的账户',
      'forgotPassword': '忘记密码?',
      'loginFailed': '登录失败',
      'firstLoginChangePassword': '首次登录，请修改密码',
      'testAccounts': '测试账号',
      'email': '邮箱',
      'website': '官网',
      'phone': '电话',
      'contactUs': '联系我们',
      'emailHint': '请输入',
      'emailRequired': '请输入邮箱地址',
      'emailInvalid': '请输入有效的邮箱地址',
      'username': '用户名',
      'usernameHint': '请输入用户名',
      'usernameRequired': '请输入用户名',
      'password': '密码',
      'passwordHint': '请输入密码',
      'passwordRequired': '请输入密码',
      'passwordTooShort': '密码至少6位',
      'currentPassword': '当前密码',
      'enterCurrentPassword': '请输入当前密码',
      'newPassword': '新密码',
      'enterNewPassword': '请输入新密码',
      'passwordMinLength': '密码长度不能少于8位',
      'passwordLengthRequirement': '密码长度必须在8-20个字符之间',
      'passwordNeedNumber': '密码必须包含至少一个数字',
      'passwordNeedLetter': '密码必须包含至少一个字母',
      'passwordNeedSpecial': '密码必须包含至少一个特殊字符',
      'confirmNewPassword': '确认新密码',
      'pleaseConfirmPassword': '请确认新密码',
      'passwordMismatch': '两次输入的密码不一致',
      'passwordSameAsOld': '新密码不能与旧密码相同',
      'passwordRequirements': '密码要求',
      'passwordRequirementsList': '• 8-20个字符\n• 包含字母和数字\n• 包含特殊字符',
      'passwordChangeSuccess': '密码修改成功',
      'passwordChangeFailed': '修改密码失败: {error}',
      'resetPassword': '找回密码',
      'verificationCode': '验证码',
      'getVerificationCode': '获取验证码',
      'verificationCodeRequired': '请输入验证码',
      'verificationCodeSent': '验证码已发送',
      'sendVerificationCodeFailed': '发送验证码失败',
      'passwordResetSuccess': '密码重置成功，请使用新密码登录',
      'passwordResetFailed': '密码重置失败',
      'logoutTitle': '退出登录',
      'logoutMessage': '确定要退出登录吗？',
      'errorDefault': '操作失败，请重试',
      'errorNetwork': '网络连接失败',
      'errorServer': '服务器异常',
      'errorAuth': '身份验证失败',
      'selectContacts': '选择联系人',
      'searchContacts': '搜索联系人',
      'selected': '已选',
      'people': '人',
      'clearSelection': '清除选择',
      'noContactsToInvite': '没有可邀请的联系人',
      'maxSelectionReached': '最多可选择',
      'inviteSuccess': '邀请成功',
      'editAnnouncement': '编辑公告',
      'announcementHint': '请输入公告内容...',
      'clearAnnouncement': '清空公告',
      'announcementSaved': '公告已保存',
      'announcementTitleHint': '请输入公告标题',
      'announcementContentHint': '请输入公告内容',
      'announcementSent': '公告已发送',
      'send': '发送',
      'discardChanges': '放弃修改',
      'discardChangesConfirm': '确定放弃当前的修改吗？',
      'discard': '放弃',
      // 设备管理
      'deviceManagement': '设备管理',
      'currentDevice': '当前',
      'loginTime': '登录时间',
      'noOtherDevices': '没有其他登录设备',
      'logoutDevice': '下线',
      'logoutDeviceConfirm': '确定要将该设备下线吗？',
      'logoutDeviceSuccess': '设备已下线',
      'logoutDeviceFailed': '下线失败',
      'loadingDevices': '加载设备列表...',
      'loadDevicesFailed': '加载设备列表失败',
      'unknownDevice': '未知设备',
      'unknownLocation': '未知位置',
      'unknownTime': '未知时间',
      // 群聊邀请
      'groupInvitations': '群聊邀请',
      'noGroupInvitations': '暂无群聊邀请',
      'reject': '拒绝',
      'accept': '接受',
      'invitedBy': '邀请人',
      'inviteTime': '邀请时间',
      'acceptSuccess': '已接受邀请',
      'acceptFailed': '接受失败',
      'rejectSuccess': '已拒绝邀请',
      'rejectFailed': '拒绝失败',
      'loadingInvitations': '加载邀请列表...',
      'loadInvitationsFailed': '加载邀请列表失败',
      'invitesYouToJoin': '邀请你加入',
      // 创建群聊
      'createGroup': '创建群聊',
      'create': '创建',
      'groupNameOptional': '群名称（可选）',
      'groupNameRequired': '请输入群名称',
      'groupNameRequiredHint': '请先输入群名称',
      'groupChatName': '群聊名称',
      'createGroupSuccess': '群聊创建成功',
      'createFailed': '创建失败',
      // 消息多选操作
      'messagesCount': '{count} 条消息',
      'forwarded': '已转发',
      'deleteMessages': '删除消息',
      'deleteMessagesConfirm': '确定删除选中的消息吗？',
      'messagesDeleted': '消息已删除',
      'deleteFailed': '删除失败',
      'forwardMessages': '转发消息',
      'forwardFailed': '转发失败',
      'pleaseSelectMessages': '请选择消息',
      'copySuccess': '已复制',
      // 消息类型占位
      'messageTypeImage': '[图片]',
      'messageTypeFile': '[文件]',
      'messageTypeAudio': '[语音]',
      'messageTypeVideo': '[视频]',
      'messageTypeLocation': '[位置]',
      'messageTypeSystem': '[系统消息]',
      'messageTypeUnknown': '[未知消息]',
      // 消息操作
      'me': '我',
      'viewMessage': '查看',
      'copy': '复制',
      'forward': '转发',
      'reply': '回复',
      'multiSelect': '多选',
      'recall': '撤回',
      'quote': '引用',
      'recallMessage': '撤回消息',
      'recallSuccess': '消息已撤回',
      'recallFailed': '撤回失败',
      'recallTimeout': '超过2分钟的消息无法撤回',
      // 附件选择
      'imagePickFailed': '图片选择失败',
      'videoPickFailed': '视频选择失败',
      'filePickFailed': '文件选择失败',
      // 媒体加载
      'imageLoadFailed': '图片加载失败',
      'videoLoadFailed': '视频加载失败',
      'playbackFailed': '播放失败',
      'album': '相册',
      'camera': '拍照',
      'video': '视频',
      'file': '文件',
      // 转发消息
      'forwardTo': '转发到',
      'searchConversation': '搜索会话',
      'noConversations': '暂无会话',
      'groupChat': '群聊',
      // 社区类型
      'communityTypeTraining': '培训社区',
      'communityTypeCooperation': '合作社区',
      'communityTypeEmployee': '员工社区',
      // 消息编辑和回复
      'editMessage': '编辑消息',
      'replyTo': '回复 {name}',
      'edited': '已编辑',
      'reedit': '重新编辑',
      // 消息撤回
      'messageDeleted': '消息已删除',
      'messageRecalled': '消息已撤回',
      'youRecalledMessage': '你撤回了一条消息',
      'otherRecalledMessage': '对方撤回了一条消息',
      'recalledMessageWithName': '{name}撤回了一条消息',
      // 加入群聊
      'joinGroup': '加入群聊',
      'joinGroupFailed': '加入群聊失败',
      'enterGroupId': '请输入群ID',
      'groupIdHint': '输入群名称',
      'groupIdHelperText': '只需输入群名称，无需完整地址',
      // 文件消息
      'unknownSize': '未知大小',
      // 首页
      'noCoursesToLearn': '您目前没有待学习的课程',
      // 消息加载
      'noMessages': '暂无消息',
      'messageLoadError': '消息加载异常',
      'loadMoreHistory': '加载更多历史消息',
      'serverHasMoreHistory': '服务器还有更多历史消息',
      'tapToLoadOlderMessages': '点击加载更早的聊天记录',
      'firstLoginSyncHint': '首次登录需要同步历史数据',
      'syncingMessages': '正在同步消息...',
      'renderErrorHint': '页面渲染出现问题，请返回重试',
      'goBack': '返回',
      // 消息搜索
      'searchChatHistoryHint': '输入关键词搜索聊天记录',
      'noMessagesFound': '没有找到相关消息',
      'searching': '搜索中...',
      'searchFailed': '搜索失败',
      // 消息状态
      'tapToRetry': '点击重试',
      'sendFailedTapToRetry': '发送失败，点击重试',
      // @提及
      'selectMember': '选择成员',
      'memberNicknameIncomplete': '部分成员信息不完整',
      // 日期时间
      'today': '今天',
      'yesterday': '昨天',
      'tomorrow': '明天',
      'justNow': '刚刚',
      'weekdayMonday': '周一',
      'weekdayTuesday': '周二',
      'weekdayWednesday': '周三',
      'weekdayThursday': '周四',
      'weekdayFriday': '周五',
      'weekdaySaturday': '周六',
      'weekdaySunday': '周日',
      // IM 会话列表状态
      'imNoConversations': '暂无会话',
      'imStartNewChat': '发起新对话开始聊天',
      'imLoadFailed': '加载失败',
      'imConnecting': '正在连接...',
      'imPleaseConnectFirst': '请先连接 IM',
      'imReload': '重新加载',
    },
    'en': {
      'appName': 'Light',
      'appVersion': '1.0.0',
      'splashAppName': '光遇Light',
      'splashSlogan': 'Warmth in Every Connection',
      'tabHome': 'Home',
      'tabWorkspace': 'Workspace',
      'tabMessages': 'Messages',
      'tabProfile': 'Profile',
      'tabStudy': 'Study',
      'homeWelcome': 'Welcome',
      'homeGreeting': 'Hi, {name}',
      'homeGreetingSubtitle': 'Continue your learning journey~',
      'homeGreetingSubtitleTeaching': 'Continue your teaching journey~',
      'greetingMorning': 'Good morning',
      'greetingAfternoon': 'Good afternoon',
      'greetingEvening': 'Good evening',
      'greetingNight': 'Good night',
      'allCourses': 'All Courses',
      'courseDetail': 'Course Detail',
      'lessonDetail': 'Lesson Detail',
      'homeViewAllCourses': 'View',
      'homeAllCourses': 'All Courses',
      'homeViewAllCoursesSuffix': '~',
      'defaultUserName': 'User',
      'notLoggedIn': 'Not Logged In',
      'workspaceTitle': 'Workspace',
      'workspaceTools': 'Common Tools',
      'workspaceEmpty': 'No features available',
      'workspaceLearningStats': 'Learning Stats',
      'workspaceHomeworkGroup': 'Assignments',
      'workspaceCourseList': 'Course List',
      'workspaceNewHomework': 'New Assignment',
      'workspaceHomeworkList': 'Assignment List',
      'workspaceTeachingFeedback': 'Teaching Feedback',
      'workspaceViewFeedback': 'View Feedback',
      'workspaceResourceCenter': 'Resource Center',
      'workspaceCourseListDesc': 'View all courses and chapters',
      'workspaceNewHomeworkDesc': 'Create a new assignment',
      'workspaceHomeworkListDesc': 'View published assignments',
      'studyComingSoon': 'Study features coming soon',
      'mySchedule': 'My Schedule',
      'teacherSchedule': 'Teacher Schedule',
      'classSchedule': 'Class Schedule',
      'classCourseList': 'Class Course List',
      'classList': 'Class List',
      'lessonTypeLive': 'Live',
      'lessonTypeVideo': 'Video',
      'lessonTypeText': 'Article',
      'lessonTypeDiscussion': 'Discussion',
      'lessonTypeAssignment': 'Assignment',
      'lessonStatusNotStarted': 'Not Started',
      'lessonStatusInProgress': 'In Progress',
      'lessonStatusCompleted': 'Completed',
      'lessonActionExpired': 'Expired',
      'lessonActionStudy': 'Study',
      'lessonActionLearn': 'Learn',
      'lessonActionEnterLive': 'Enter Live',
      'lessonActionJoinDiscussion': 'Join Discussion',
      'lessonActionLiveEnded': 'Live Ended',
      'lessonActionDiscussionEnded': 'Discussion Ended',
      'lessonHintLiveZoom': 'You will join the live class via Zoom',
      'lessonHintDiscussionChat': 'Enter group chat to participate in discussion',
      'lessonHintAssignmentSubmit': 'Please go to class group chat to submit assignment',
      'liveLinkUnavailable': 'Live link unavailable',
      'cannotOpenLiveLink': 'Cannot open live link, please check if you have the required app installed',
      'openLiveFailed': 'Failed to open live',
      'lessonAvailableOnTemplate': 'Available on {date}',
      'otherCourses': 'Other Courses',
      // Learning Statistics
      'myLearningStatistics': 'My Learning Statistics',
      'showingClassesYouTeach': 'Showing classes you teach',
      'classLearningStatistics': 'Class Learning Statistics',
      'myLearningStatisticsDesc': 'View your learning progress and incomplete lessons',
      'selectClassToView': 'Please select a class to view',
      'classLearningStatisticsDesc': 'View class members\' learning completion',
      'overdueLessons': 'Overdue Lessons',
      'incompleteLessons': 'Incomplete Lessons',
      'overdueTag': 'Overdue',
      'completedPercent': '{percent}% Completed',
      'deadlineAt': 'Due {datetime}',
      'learner': 'Learner',
      'completionRate': 'Completion',
      'overdueCount': '{count} Overdue',
      'noLearners': 'No learners',
      'month1': 'Month 1',
      'month2': 'Month 2',
      'month3': 'Month 3',
      'month4': 'Month 4',
      'month5': 'Month 5',
      'month6': 'Month 6',
      'month7': 'Month 7',
      'month8': 'Month 8',
      'month9': 'Month 9',
      'month10': 'Month 10',
      'month11': 'Month 11',
      'month12': 'Month 12',
      'roleTeacher': 'Teacher',
      'roleStudent': 'Student',
      'roleAdmin': 'Admin',
      'lessonRoleSeniorTeacher': 'Ambassador',
      'lessonRoleTeacher': 'Instructor',
      'lessonRoleAssistant': 'Assistant',
      'feedbackTitle': 'Product Feedback',
      'feedbackType': 'Issue Type',
      'feedbackDescription': 'Description',
      'feedbackImages': 'Upload Screenshots',
      'feedbackSubmitSuccess': 'Feedback submitted successfully. Thank you!',
      'homeworkTitle': 'Assignment Title',
      'homeworkDescription': 'Requirements',
      'courseContent': 'Course Content',
      'homeworkDeadline': 'Deadline',
      'homeworkAttachments': 'Attachments',
      'homeworkSaveDraft': 'Save Draft',
      'homeworkPublish': 'Publish',
      'draftFound': 'Draft Found',
      'draftFoundMessage': 'A saved draft was found. Would you like to continue editing?',
      'useDraft': 'Use Draft',
      'dontUseDraft': 'Don\'t Use',
      'draftRestored': 'Draft restored',
      'homeworkEmpty': 'No assignments',
      'selectClass': 'Select Class',
      'relatedClass': 'Related Class',
      'assignmentName': 'Assignment Name',
      'relatedChapter': 'Chapter',
      'timezone': 'Timezone',
      'selectTimezone': 'Select Timezone',
      // Timezone city names
      'timezoneCityBeijingShanghai': 'Beijing/Shanghai',
      'timezoneCityHongKong': 'Hong Kong',
      'timezoneCityTaipei': 'Taipei',
      'timezoneCitySingapore': 'Singapore',
      'timezoneCityTokyo': 'Tokyo',
      'timezoneCitySeoul': 'Seoul',
      'timezoneCityBangkok': 'Bangkok',
      'timezoneCityDubai': 'Dubai',
      'timezoneCityMumbai': 'Mumbai',
      'timezoneCityLondon': 'London',
      'timezoneCityParis': 'Paris',
      'timezoneCityBerlin': 'Berlin',
      'timezoneCityMoscow': 'Moscow',
      'timezoneCityNewYork': 'New York',
      'timezoneCityChicago': 'Chicago',
      'timezoneCityDenver': 'Denver',
      'timezoneCityLosAngeles': 'Los Angeles',
      'timezoneCityVancouver': 'Vancouver',
      'timezoneCityToronto': 'Toronto',
      'timezoneCitySaoPaulo': 'São Paulo',
      'timezoneCitySydney': 'Sydney',
      'timezoneCityMelbourne': 'Melbourne',
      'timezoneCityAuckland': 'Auckland',
      'courseTime': 'Course Time',
      'selectTeacher': 'Teacher',
      'preview': 'Preview',
      'submitAssignment': 'Submit',
      'goToChatToSubmit': 'Go to class chat to submit assignment',
      'homeworkCreateSuccess': 'Assignment created successfully!',
      'homeworkCreateFailed': 'Failed to create assignment: {error}',
      'waitForUpload': 'Please wait for attachments to upload',
      // Assignment Form
      'saveDraft': 'Save Draft',
      'draftSavedSuccess': 'Draft saved successfully',
      'relatedCourse': 'Related Course',
      'enterAssignmentName': 'Enter assignment name',
      'enterCourseContent': 'Enter course content',
      'untitledAssignment': 'Untitled Assignment',
      'loadClassDataFailed': 'Failed to load class data',
      'loadChaptersFailed': 'Failed to load chapters',
      'pleaseSelectClassFirst': 'Please select a class first',
      'noCoursesInClass': 'No courses in this class',
      'pleaseSelectCourseFirst': 'Please select a course first',
      'noChaptersInCourse': 'No chapters in this course',
      'noTeachersInClass': 'No teachers in this class',
      'pleaseSelectClass': 'Please select a class',
      'pleaseSelectCourse': 'Please select a course',
      'pleaseSelectChapter': 'Please select a chapter',
      'pleaseSelectTimezone': 'Please select a timezone',
      'pleaseSelectCourseTime': 'Please select course time',
      'pleaseSelectTeacher': 'Please select a teacher',
      'uploadAttachment': 'Upload Attachment',
      // Assignment Form Extension
      'pleaseEnterLabel': 'Please enter {label}',
      'attachmentFormatHint': 'Supports pdf, ppt, png, jpeg files, max size 20MB',
      'maxFilesExceeded': 'Maximum {maxFiles} files allowed',
      'fileSizeExceeded': 'File size {sizeMB}MB exceeds limit (max 20MB)',
      'pickFileFailed': 'Failed to pick file: {error}',
      'uploadFailed': 'Upload failed',
      'selectCourse': 'Select Course',
      'selectChapter': 'Select Chapter',
      'selectTeacherTitle': 'Select Teacher',
      'courseName': 'Course Name',
      'fileInfoIncomplete': 'File info incomplete',
      'fileProcessing': 'File is being processed, please try again later',
      'noLessons': 'No lessons',
      'lessonStatusEnded': 'Ended',
      'recordedVideo': 'Recorded Video',
      'teachingNotes': 'Teaching Notes',
      'discussionGroup': 'Discussion Group',
      'classGroupChat': 'Class Group',
      'monthDayWeekday': '{month}/{day} {weekday}',
      'messagesTitle': 'Messages',
      'messagesChat': 'Chat',
      'groupDetail': 'Group Details',
      'groupMembers': 'Group Members',
      'viewAllGroupMembers': 'View All Members',
      'groupMembersCount': '{count} members',
      'viewAllMembers': 'View all {count} members',
      'leaveGroup': 'Leave Group',
      'leaveGroupConfirm': 'Are you sure you want to leave this group?',
      'leftGroup': 'Left the group',
      'leaveFailed': 'Failed to leave',
      'groupOwner': 'Owner',
      'groupAdmin': 'Admin',
      'anonymous': 'Anonymous',
      'anonymousMember': 'Anonymous member',
      'setAdmin': 'Set as Admin',
      'removeAdmin': 'Remove Admin',
      'transferOwner': 'Transfer Ownership',
      'transferOwnerConfirm': 'Are you sure you want to transfer ownership to this member? You will become an admin.',
      'transferOwnerSuccess': 'Ownership transferred',
      'disbandGroup': 'Disband Group',
      'disbandGroupConfirm': 'Are you sure you want to disband this group? All members will be removed and this cannot be undone.',
      'disbandGroupSuccess': 'Group disbanded',
      'inviteMembers': 'Invite Members',
      'removeMember': 'Remove from Group',
      'removeMemberConfirm': 'Are you sure you want to remove this member from the group?',
      'removeMemberSuccess': 'Member removed',
      'operationFailed': 'Operation failed',
      'groupAnnouncement': 'Announcement',
      'noAnnouncement': 'No announcement',
      'announcement': 'Announcement',
      'searchMembers': 'Search members',
      'noMembersFound': 'No members found',
      'noMembers': 'No members',
      'noMembersToRemove': 'No members to remove',
      'confirmRemove': 'Confirm Remove',
      'removeMembersConfirm': 'Are you sure you want to remove {count} members from the group?',
      'removeMembersSuccess': 'Successfully removed {count} members',
      'removeMembersPartial': 'Removed {success} members, {fail} failed',
      'loadFailed': 'Failed to load',
      'viewClassMembers': 'View Class Members',
      'all': 'All',
      'students': 'Students',
      'teachers': 'Teachers',
      'admin': 'Administrator',
      'teacher': 'Teacher',
      'noContacts': 'No contacts',
      'contacts': 'Contacts',
      'chatSettings': 'Chat Settings',
      'muteNotifications': 'Mute Notifications',
      'pinChat': 'Pin Chat',
      'searchChatHistory': 'Search Chat History',
      'searchMessages': 'Search Messages',
      'clearChatHistory': 'Clear Chat History',
      'clearChatHistoryConfirm': 'Are you sure you want to clear chat history with this contact?',
      'clear': 'Clear',
      'chatHistoryCleared': 'Chat history cleared',
      'mediaFiles': 'Media Files',
      'allMedia': 'All',
      'images': 'Images',
      'files': 'Files',
      'audioVideo': 'Audio/Video',
      'noMediaFiles': 'No media files',
      'saveToContacts': 'Save to Contacts',
      'saveToContactsFailed': 'Failed to save',
      'removeFromContactsFailed': 'Failed to remove',
      'clearGroupChatHistoryConfirm': 'Are you sure you want to clear chat history of this group? This cannot be undone.',
      'loading': 'Loading...',
      'refresh': 'Refresh',
      'loadMore': 'Load More',
      'noData': 'No Data',
      'noClasses': 'No Classes',
      'networkError': 'Network Error',
      'serverError': 'Server error, please try again later',
      'sessionExpired': 'Session expired',
      'pleaseLoginAgain': 'Please login again',
      'accountConflict': 'Account logged in on another device',
      'connectionUnstable': 'Connection unstable',
      'loginInvalidCredentials': 'Invalid email or password',
      'retry': 'Retry',
      'confirm': 'Confirm',
      'cancel': 'Cancel',
      'skip': 'Skip',
      'save': 'Save',
      'submit': 'Submit',
      'edit': 'Edit',
      'delete': 'Delete',
      'search': 'Search',
      'profileTitle': 'Profile',
      'profileInfo': 'Personal Info',
      'profileSettings': 'Settings',
      'profileLogout': 'Logout',
      'languageSettings': 'Language Settings',
      'languageSettingsSubtitle': 'Language Settings',
      'selectLanguage': 'Select Language',
      'languageChinese': '简体中文',
      'languageEnglish': 'English',
      'themeSettings': 'Theme Settings',
      'selectTheme': 'Select Theme',
      'themeLight': 'Light Mode',
      'themeDark': 'Dark Mode',
      'themeSystem': 'Follow System',
      'clearCache': 'Clear Cache',
      'clearCacheMessage': 'Clearing cache will free up storage space without affecting your account data or chat history.',
      'cacheCleared': 'Cache cleared',
      'clearCacheFailed': 'Clear failed',
      'cacheCalculationFailed': 'Unable to calculate cache size',
      'userCache': 'User Cache',
      'imCache': 'Message Cache',
      'otherCache': 'Other Cache',
      'totalCache': 'Total',
      'debugOptions': 'Debug Options',
      'clearAllData': 'Clear All Data',
      'clearAllDataMessage': '⚠️ Warning: This will delete all local data including:\n\n• User data and databases\n• Messages and chat history\n• All cached files\n\nYou will need to log in again!',
      'allDataCleared': 'All data cleared, please restart the app',
      'accountSecurity': 'Account Security',
      'changePassword': 'Change Password',
      'deleteAccount': 'Delete Account',
      'deleteAccountTitle': 'Delete Account',
      'deleteAccountWarning': 'Deleting your account will permanently erase all your data, including:\n\n• Personal information\n• Learning records\n• Chat messages\n• Saved content\n\nThis action cannot be undone!',
      'deleteAccountConfirm': 'Confirm Delete',
      'deleteAccountInputHint': 'Type "delete" to confirm',
      'deleteAccountSuccess': 'Account deleted',
      'deleteAccountFailed': 'Failed to delete account',
      'deleteAccountInputMismatch': 'Input mismatch',
      'deleteAccountConfirmWord': 'delete',
      'more': 'More',
      'other': 'Other',
      'information': 'Information',
      'account': 'Account',
      'helpFeedback': 'Help & Feedback',
      'aboutUs': 'About Us',
      // About Us - Features
      'featureOnlineCourses': 'Online Courses',
      'featureOnlineCoursesDesc': 'Rich course resources, learn anytime, anywhere',
      'featureInstantMessaging': 'Instant Messaging',
      'featureInstantMessagingDesc': 'Real-time communication with teachers and classmates',
      'featureLearningSpace': 'Learning Space',
      'featureLearningSpaceDesc': 'Personalized learning management and progress tracking',
      // About Us - Core Advantages
      'coreAdvantages': 'Core Advantages',
      'coreAdvantage1': 'Built a closed-loop ecosystem of "teaching-learning-management-evaluation", covering all aspects of the teaching process',
      'coreAdvantage2': 'Protect core intellectual property through resource center access control, preventing teaching content leaks',
      'coreAdvantage3': 'Exponentially improve operational efficiency through automation, significantly reducing labor costs',
      'coreAdvantage4': 'Accumulate traceable teaching process data to provide scientific support for decision optimization',
      // Environment Switch
      'envSwitch': 'Environment Switch',
      'privacyPolicy': 'Privacy Policy',
      'userAgreement': 'User Agreement',
      'agreementLoading': 'Loading...',
      'agreementLoadFailed': 'Failed to load',
      'agreementRetry': 'Retry',
      'openInBrowser': 'Open in Browser',
      'featureInDevelopment': 'Feature in Development',
      // Agreement Dialog
      'agreementDialogTitle': 'Terms and Privacy Policy',
      'agreementDialogContent': 'Please read and agree to the User Agreement and Privacy Policy before using this app.',
      'agreementDialogAgree': 'Agree and Continue',
      'agreementDialogDisagree': 'Disagree',
      'agreementDialogExit': 'Exit App',
      'agreementDialogMustAgree': 'You must agree to the terms to use this app',
      'agreementDialogAnd': 'and',
      'editProfileTitle': 'Profile Center',
      'avatar': 'Avatar',
      'feedbackPlaceholder': 'Please describe the scenario and provide screenshots to help us investigate the issue.',
      'feedbackTypeBug': 'Bug Report',
      'feedbackTypeSuggestion': 'Suggestion',
      'feedbackTypeOther': 'Other',
      'teachingFeedbackTitle': 'Teaching Feedback',
      'teachingFeedbackTypeCourseContent': 'Course Content',
      'teachingFeedbackTypeTeacherAndTeaching': 'Teacher & Teaching',
      'teachingFeedbackTypeLearningEffect': 'Learning Effect',
      'teachingFeedbackTypeCourseOperation': 'Course Operation & Experience',
      'teachingFeedbackTypeServiceAndSupport': 'Service & Support',
      'teachingFeedbackTypeOtherSuggestion': 'Other Suggestions',
      'teachingFeedbackPlaceholder': 'Please describe your feedback and suggestions about the course, teaching, learning effect, etc.',
      'pleaseSelect': 'Please select',
      'feedbackIncludeLog': 'Include log files (helps us diagnose issues faster)',
      'imageUploadSuccess': 'Image uploaded successfully',
      'imageUploadFailed': 'Image upload failed',
      'exportingLogs': 'Exporting logs...',
      'logExportFailed': 'Log export failed',
      'uploadingLogs': 'Uploading logs...',
      'logUploadSuccess': 'Logs uploaded successfully',
      'logUploadFailed': 'Log upload failed',
      'submitFailed': 'Submit failed',
      'login': 'Login',
      'loginWelcome': 'Hi, Welcome to Light',
      'loginSubtitle': 'Welcome back, please sign in to your account',
      'forgotPassword': 'Forgot password?',
      'loginFailed': 'Login failed',
      'firstLoginChangePassword': 'First login, please change your password',
      'testAccounts': 'Test Accounts',
      'email': 'Email',
      'website': 'Website',
      'phone': 'Phone',
      'contactUs': 'Contact Us',
      'emailHint': 'Enter',
      'emailRequired': 'Please enter email',
      'emailInvalid': 'Invalid email format',
      'username': 'Username',
      'usernameHint': 'Enter your username',
      'usernameRequired': 'Username is required',
      'password': 'Password',
      'passwordHint': 'Enter your password',
      'passwordRequired': 'Password is required',
      'passwordTooShort': 'Password must be at least 6 characters',
      'currentPassword': 'Current Password',
      'enterCurrentPassword': 'Please enter current password',
      'newPassword': 'New Password',
      'enterNewPassword': 'Please enter new password',
      'passwordMinLength': 'Password must be at least 8 characters',
      'passwordLengthRequirement': 'Password must be 8-20 characters',
      'passwordNeedNumber': 'Password must contain at least one number',
      'passwordNeedLetter': 'Password must contain at least one letter',
      'passwordNeedSpecial': 'Password must contain at least one special character',
      'confirmNewPassword': 'Confirm New Password',
      'pleaseConfirmPassword': 'Please confirm your password',
      'passwordMismatch': 'Passwords do not match',
      'passwordSameAsOld': 'New password cannot be the same as old password',
      'passwordRequirements': 'Password Requirements',
      'passwordRequirementsList': '• 8-20 characters\n• Contains letters and numbers\n• Contains special characters',
      'passwordChangeSuccess': 'Password changed successfully',
      'passwordChangeFailed': 'Password change failed: {error}',
      'resetPassword': 'Reset Password',
      'verificationCode': 'Verification Code',
      'getVerificationCode': 'Get Code',
      'verificationCodeRequired': 'Please enter verification code',
      'verificationCodeSent': 'Verification code sent',
      'sendVerificationCodeFailed': 'Failed to send verification code',
      'passwordResetSuccess': 'Password reset successful. Please login with your new password.',
      'passwordResetFailed': 'Password reset failed',
      'logoutTitle': 'Logout',
      'logoutMessage': 'Are you sure you want to logout?',
      'errorDefault': 'Operation failed, please try again',
      'errorNetwork': 'Network connection failed',
      'errorServer': 'Server error',
      'errorAuth': 'Authentication failed',
      'selectContacts': 'Select Contacts',
      'searchContacts': 'Search contacts',
      'selected': 'Selected',
      'people': 'people',
      'clearSelection': 'Clear selection',
      'noContactsToInvite': 'No contacts available to invite',
      'maxSelectionReached': 'Maximum selection reached:',
      'inviteSuccess': 'Invite sent successfully',
      'editAnnouncement': 'Edit Announcement',
      'announcementHint': 'Enter announcement content...',
      'clearAnnouncement': 'Clear Announcement',
      'announcementSaved': 'Announcement saved',
      'announcementTitleHint': 'Enter announcement title',
      'announcementContentHint': 'Enter announcement content',
      'announcementSent': 'Announcement sent',
      'send': 'Send',
      'discardChanges': 'Discard Changes',
      'discardChangesConfirm': 'Are you sure you want to discard changes?',
      'discard': 'Discard',
      // Device Management
      'deviceManagement': 'Device Management',
      'currentDevice': 'Current',
      'loginTime': 'Login Time',
      'noOtherDevices': 'No other devices logged in',
      'logoutDevice': 'Log Out',
      'logoutDeviceConfirm': 'Are you sure you want to log out this device?',
      'logoutDeviceSuccess': 'Device logged out',
      'logoutDeviceFailed': 'Failed to log out',
      'loadingDevices': 'Loading devices...',
      'loadDevicesFailed': 'Failed to load devices',
      'unknownDevice': 'Unknown Device',
      'unknownLocation': 'Unknown Location',
      'unknownTime': 'Unknown Time',
      // Group Invitations
      'groupInvitations': 'Group Invitations',
      'noGroupInvitations': 'No group invitations',
      'reject': 'Reject',
      'accept': 'Accept',
      'invitedBy': 'Invited by',
      'inviteTime': 'Invite Time',
      'acceptSuccess': 'Invitation accepted',
      'acceptFailed': 'Failed to accept',
      'rejectSuccess': 'Invitation rejected',
      'rejectFailed': 'Failed to reject',
      'loadingInvitations': 'Loading invitations...',
      'loadInvitationsFailed': 'Failed to load invitations',
      'invitesYouToJoin': 'invites you to join',
      // Create Group
      'createGroup': 'Create Group',
      'create': 'Create',
      'groupNameOptional': 'Group Name (Optional)',
      'groupNameRequired': 'Please enter group name',
      'groupNameRequiredHint': 'Please enter group name first',
      'groupChatName': 'Group Chat Name',
      'createGroupSuccess': 'Group created successfully',
      'createFailed': 'Failed to create',
      // Multi-select Operations
      'messagesCount': '{count} messages',
      'forwarded': 'Forwarded',
      'deleteMessages': 'Delete Messages',
      'deleteMessagesConfirm': 'Are you sure you want to delete the selected messages?',
      'messagesDeleted': 'Messages deleted',
      'deleteFailed': 'Failed to delete',
      'forwardMessages': 'Forward Messages',
      'forwardFailed': 'Failed to forward',
      'pleaseSelectMessages': 'Please select messages',
      'copySuccess': 'Copied',
      // Message Type Placeholders
      'messageTypeImage': '[Image]',
      'messageTypeFile': '[File]',
      'messageTypeAudio': '[Audio]',
      'messageTypeVideo': '[Video]',
      'messageTypeLocation': '[Location]',
      'messageTypeSystem': '[System Message]',
      'messageTypeUnknown': '[Unknown Message]',
      // Message Actions
      'me': 'Me',
      'viewMessage': 'View',
      'copy': 'Copy',
      'forward': 'Forward',
      'reply': 'Reply',
      'multiSelect': 'Select',
      'recall': 'Recall',
      'quote': 'Quote',
      'recallMessage': 'Recall Message',
      'recallSuccess': 'Message recalled',
      'recallFailed': 'Failed to recall',
      'recallTimeout': 'Messages older than 2 minutes cannot be recalled',
      // Attachment Picker
      'imagePickFailed': 'Failed to pick image',
      'videoPickFailed': 'Failed to pick video',
      'filePickFailed': 'Failed to pick file',
      // Media Loading
      'imageLoadFailed': 'Image loading failed',
      'videoLoadFailed': 'Video loading failed',
      'playbackFailed': 'Playback failed',
      'album': 'Album',
      'camera': 'Camera',
      'video': 'Video',
      'file': 'File',
      // Forward Message
      'forwardTo': 'Forward to',
      'searchConversation': 'Search conversations',
      'noConversations': 'No conversations',
      'groupChat': 'Group Chat',
      // Community Types
      'communityTypeTraining': 'Training Community',
      'communityTypeCooperation': 'Cooperation Community',
      'communityTypeEmployee': 'Employee Community',
      // Message Edit and Reply
      'editMessage': 'Edit Message',
      'replyTo': 'Reply to {name}',
      'edited': 'Edited',
      'reedit': 'Re-edit',
      // Message Recall
      'messageDeleted': 'Message deleted',
      'messageRecalled': 'Message recalled',
      'youRecalledMessage': 'You recalled a message',
      'otherRecalledMessage': 'Message was recalled',
      'recalledMessageWithName': '{name} recalled a message',
      // Join Group
      'joinGroup': 'Join Group',
      'joinGroupFailed': 'Failed to join group',
      'enterGroupId': 'Please enter group ID',
      'groupIdHint': 'Enter group name',
      'groupIdHelperText': 'Just enter the group name, no full address needed',
      // File Message
      'unknownSize': 'Unknown size',
      // Home
      'noCoursesToLearn': 'You have no courses to study',
      // Message Loading
      'noMessages': 'No messages',
      'messageLoadError': 'Message loading error',
      'loadMoreHistory': 'Load more history',
      'serverHasMoreHistory': 'Server has more history',
      'tapToLoadOlderMessages': 'Tap to load older messages',
      'firstLoginSyncHint': 'First login requires syncing history',
      'syncingMessages': 'Syncing messages...',
      'renderErrorHint': 'Page rendering error, please go back and retry',
      'goBack': 'Go Back',
      // Message Search
      'searchChatHistoryHint': 'Search chat history',
      'noMessagesFound': 'No messages found',
      'searching': 'Searching...',
      'searchFailed': 'Search failed',
      // Message Status
      'tapToRetry': 'Tap to retry',
      'sendFailedTapToRetry': 'Send failed, tap to retry',
      // @Mention
      'selectMember': 'Select Member',
      'memberNicknameIncomplete': 'Some member info is incomplete',
      // Date and Time
      'today': 'Today',
      'yesterday': 'Yesterday',
      'tomorrow': 'Tomorrow',
      'justNow': 'Just now',
      'weekdayMonday': 'Mon',
      'weekdayTuesday': 'Tue',
      'weekdayWednesday': 'Wed',
      'weekdayThursday': 'Thu',
      'weekdayFriday': 'Fri',
      'weekdaySaturday': 'Sat',
      'weekdaySunday': 'Sun',
      // IM 会话列表状态
      'imNoConversations': 'No conversations',
      'imStartNewChat': 'Start a new chat',
      'imLoadFailed': 'Load failed',
      'imConnecting': 'Connecting...',
      'imPleaseConnectFirst': 'Please connect IM first',
      'imReload': 'Reload',
    },
  };
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return ['zh', 'en'].contains(locale.languageCode);
  }

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => true;
}
