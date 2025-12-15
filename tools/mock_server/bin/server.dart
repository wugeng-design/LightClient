import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as io;
import 'package:shelf_router/shelf_router.dart';

// ============ 数据加载 ============

late final Map<String, dynamic> _usersData;
late final Map<String, dynamic> _classesData;
late final Map<String, dynamic> _coursesData;
late final Map<String, dynamic> _groupsData;
late final List<Map<String, dynamic>> _allUsers;

Future<void> _loadData() async {
  final dataDir = '${Directory.current.path}/data';

  _usersData = jsonDecode(await File('$dataDir/users.json').readAsString());
  _classesData = jsonDecode(await File('$dataDir/classes.json').readAsString());
  _coursesData = jsonDecode(await File('$dataDir/courses.json').readAsString());
  _groupsData = jsonDecode(await File('$dataDir/im_groups.json').readAsString());

  _allUsers = List<Map<String, dynamic>>.from(_usersData['users']);

  print('📂 Loaded data from JSON files:');
  print('   - ${_allUsers.length} users');
  print('   - ${(_classesData['classes'] as List).length} classes');
  print('   - ${(_coursesData['courses'] as List).length} courses');
  print('   - ${(_groupsData['groups'] as List).length} IM groups');
}

void main() async {
  // 加载数据
  await _loadData();
  final app = Router();

  // CORS middleware
  Handler corsHandler(Handler handler) {
    return (Request request) async {
      if (request.method == 'OPTIONS') {
        return Response.ok('', headers: _corsHeaders);
      }
      final response = await handler(request);
      return response.change(headers: _corsHeaders);
    };
  }

  // Auth endpoints
  app.post('/api/v1/auth/login', _handleLogin);
  app.post('/api/v1/auth/logout', _handleLogout);
  app.post('/api/v1/auth/refresh-token', _handleRefreshToken);

  // User endpoints
  app.get('/api/v1/users/me', _handleCurrentUser);
  app.get('/api/v1/users/batch', _handleBatchUsers);

  // Lesson endpoints
  app.get('/api/v1/lessons/homepage', _handleHomepageLessons);
  app.get('/api/v1/lessons/myworks', _handleMyWorks);
  app.get('/api/v1/lessons/<id>', _handleLessonDetail);
  app.post('/api/v1/lessons/works', _handleCreateAssignment);

  // Course endpoints
  app.get('/api/v1/courses', _handleCourses);
  app.get('/api/v1/courses/<id>', _handleCourseDetail);
  app.get('/api/v1/courses/<id>/chapters', _handleCourseChapters);

  // Feedback endpoints
  app.post('/api/v1/feedback/submit', _handleFeedbackSubmit);

  // Upload endpoints (simplified mock)
  app.post('/api/upload/temp', _handleUploadTemp);
  app.post('/api/upload/log', _handleUploadLog);

  // File upload endpoints
  app.post('/api/v1/files/upload', _handleFilesUpload);

  // IM Contacts endpoints
  app.get('/api/im/contacts', _handleImContacts);
  app.get('/api/im/contacts/search', _handleImContactsSearch);

  final handler = const Pipeline()
      .addMiddleware(logRequests())
      .addMiddleware(corsHandler)
      .addHandler(app);

  final server = await io.serve(handler, InternetAddress.anyIPv4, 8080);
  print('🚀 Mock Server running at http://localhost:${server.port}');
  print('📝 Available endpoints:');
  print('   POST /api/v1/auth/login');
  print('   POST /api/v1/auth/logout');
  print('   POST /api/v1/auth/refresh-token');
  print('   GET  /api/v1/users/me');
  print('   GET  /api/v1/users/batch');
  print('   GET  /api/v1/lessons/homepage');
  print('   GET  /api/v1/lessons/<id>');
  print('   GET  /api/v1/lessons/myworks');
  print('   POST /api/v1/lessons/works');
  print('   GET  /api/v1/courses');
  print('   GET  /api/v1/courses/<id>');
  print('   GET  /api/v1/courses/<id>/chapters');
  print('   POST /api/v1/feedback/submit');
  print('   POST /api/v1/files/upload');
  print('   POST /api/upload/temp');
  print('   POST /api/upload/log');
  print('   GET  /api/im/contacts');
  print('   GET  /api/im/contacts/search');
}

final _corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Origin, Content-Type, Authorization',
};

// ============ Auth Handlers ============

Response _handleLogin(Request request) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'accessToken': 'mock_access_token_12345',
        'refreshToken': 'mock_refresh_token_67890',
        'expiresIn': 3600,
        'user': _mockUser,
        'isFirstLogin': false,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleLogout(Request request) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleRefreshToken(Request request) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'accessToken': 'mock_access_token_new',
        'refreshToken': 'mock_refresh_token_new',
        'expiresIn': 3600,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ User Handlers ============

Response _handleCurrentUser(Request request) {
  print('👤 Get current user');
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': _mockUser,
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleBatchUsers(Request request) {
  final uidsParam = request.url.queryParameters['uids'] ?? '';
  final uids = uidsParam.split(',').where((s) => s.isNotEmpty).toList();
  print('👥 Batch get users: $uids');

  // 生成模拟用户列表
  final users = uids.map((uid) {
    final id = int.tryParse(uid) ?? 0;
    return {
      'id': id,
      'email': 'user$id@test.com',
      'nickname': '用户$id',
      'avatar': 'https://api.dicebear.com/7.x/avataaars/png?seed=user$id',
      'gender': id % 2 == 0 ? 'male' : 'female',
      'roles': ['student'],
      'active': true,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    };
  }).toList();

  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'users': users,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ Lesson Handlers ============

Response _handleHomepageLessons(Request request) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'lessons': _mockLessons,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleLessonDetail(Request request, String id) {
  final lessonId = int.tryParse(id) ?? 1;
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': _getMockLessonDetail(lessonId),
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleMyWorks(Request request) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'lessons': _mockAssignments,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Future<Response> _handleCreateAssignment(Request request) async {
  final body = await request.readAsString();
  final data = jsonDecode(body);

  // 模拟验证和存储逻辑
  print('📝 Assignment created:');
  print('   Title: ${data['title']}');
  print('   Content: ${data['content']?.substring(0, 50)}...');
  print('   Deadline: ${data['deadline']}');
  print('   Attachments: ${data['attachments']?.length ?? 0}');

  final lessonId = DateTime.now().millisecondsSinceEpoch ~/ 1000;

  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'lessonId': lessonId,
        'status': 'created',
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ Course Handlers ============

Response _handleCourses(Request request) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'courses': _mockCourses,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleCourseDetail(Request request, String id) {
  final courseId = int.tryParse(id) ?? 1;
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': _getMockCourseDetail(courseId),
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleCourseChapters(Request request, String id) {
  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'chapters': _mockChapters,
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ Feedback Handlers ============

Future<Response> _handleFeedbackSubmit(Request request) async {
  final body = await request.readAsString();
  final data = jsonDecode(body);

  // 模拟验证和存储逻辑
  print('📝 Feedback received:');
  print('   Type: ${data['type']}');
  print('   Description: ${data['description']}');
  print('   Images: ${data['images']?.length ?? 0}');
  print('   Log URL: ${data['logUrl'] ?? 'none'}');

  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'data': {
        'feedbackId': DateTime.now().millisecondsSinceEpoch,
        'status': 'submitted',
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ Upload Handlers ============

Future<Response> _handleUploadTemp(Request request) async {
  // 模拟图片上传（用于富文本编辑器）
  // 实际应该处理 multipart/form-data，这里简化处理

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final mockUrl = 'https://picsum.photos/seed/$timestamp/800/600';

  print('📤 Temp file uploaded: $mockUrl');

  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': timestamp,
      'data': {
        'url': mockUrl,
        'filename': 'temp_$timestamp.jpg',
        'size': 102400, // 100KB
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Future<Response> _handleUploadLog(Request request) async {
  // 模拟日志文件上传
  // 实际应该处理 multipart/form-data，这里简化处理

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final mockUrl = 'http://localhost:8080/uploads/logs/log_$timestamp.zip';

  print('📤 Log file uploaded: $mockUrl');

  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': timestamp,
      'data': {
        'url': mockUrl,
        'filename': 'log_$timestamp.zip',
        'size': 2048000, // 2MB
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ File Handlers ============

Future<Response> _handleFilesUpload(Request request) async {
  // 模拟通用文件上传（用于作业、讨论等）
  // 实际应该处理 multipart/form-data，这里简化处理

  final timestamp = DateTime.now().millisecondsSinceEpoch;
  final mockUrl = 'http://localhost:8080/files/file_$timestamp.pdf';

  print('📤 File uploaded: $mockUrl');

  return Response.ok(
    jsonEncode({
      'code': 10000,
      'msg': 'success',
      'timestamp': timestamp,
      'data': {
        'url': mockUrl,
        'filename': 'file_$timestamp.pdf',
        'size': 1024000, // 1MB
      },
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// ============ Mock Data ============

final _mockUser = {
  'id': 1,
  'email': 'ange_t1@163.com',
  'nickname': 'Ange测试1',
  'avatar': 'https://api.dicebear.com/7.x/avataaars/png?seed=ange_t1',
  'gender': 'male',
  'roles': ['teacher'],
  'active': true,
  'createdAt': DateTime.now().millisecondsSinceEpoch,
  'updatedAt': DateTime.now().millisecondsSinceEpoch,
};

final _mockTeacher = {
  'id': 1,
  'nickname': '张老师',
  'avatar': 'https://api.dicebear.com/7.x/avataaars/png?seed=teacher',
};

final _mockAssistant = {
  'id': 2,
  'nickname': '李助教',
  'avatar': 'https://api.dicebear.com/7.x/avataaars/png?seed=assistant',
};

// ============ 统一课节数据源 ============
// lessonType: 1=录播(video), 2=图文(text), 3=直播(live), 4=讨论(discussion), 5=作业(assignment)
final Map<int, Map<String, dynamic>> _baseLessons = {
  1: {
    'id': 1,
    'name': '夫妻的有效沟通',
    'lessonType': 1, // 录播(video)
    'courseId': 1,
    'courseName': '婚后幸福10讲',
    'chapterId': 1,
    'chapterName': '第一个月',
    'classId': 1,
    'className': '2024级婚恋辅导1班',
    'discussMode': 1,
    'status': 2, // 2=ongoing
    'startTime': DateTime.now().subtract(Duration(days: 10)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().add(Duration(days: 20)).millisecondsSinceEpoch ~/ 1000,
    'duration': 90,
    'teacher': _mockTeacher,
    'assistantTeacher': _mockAssistant,
  },
  2: {
    'id': 2,
    'name': '亲密关系的建立',
    'lessonType': 2, // 图文(text)
    'courseId': 1,
    'courseName': '婚后幸福10讲',
    'chapterId': 1,
    'chapterName': '第一个月',
    'classId': 1,
    'className': '2024级婚恋辅导1班',
    'discussMode': 1,
    'status': 1, // 1=scheduled (未开始)
    'startTime': DateTime.now().add(Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().add(Duration(days: 30)).millisecondsSinceEpoch ~/ 1000,
    'duration': 0,
    'teacher': _mockTeacher,
    'assistantTeacher': _mockAssistant,
  },
  3: {
    'id': 3,
    'name': '情感培训婚姻辅导',
    'lessonType': 3, // 直播(live)
    'courseId': 1,
    'courseName': '婚后幸福10讲',
    'chapterId': 2,
    'chapterName': '第二个月',
    'classId': 1,
    'className': '2024级婚恋辅导1班',
    'discussMode': 1,
    'status': 2, // 2=ongoing (进行中)
    'startTime': DateTime.now().subtract(Duration(minutes: 30)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().add(Duration(minutes: 90)).millisecondsSinceEpoch ~/ 1000,
    'duration': 120,
    'teacher': _mockTeacher,
    'assistantTeacher': _mockAssistant,
  },
  4: {
    'id': 4,
    'name': '如何处理家庭矛盾',
    'lessonType': 4, // 讨论(discussion)
    'courseId': 1,
    'courseName': '婚后幸福10讲',
    'chapterId': 2,
    'chapterName': '第二个月',
    'classId': 1,
    'className': '2024级婚恋辅导1班',
    'discussMode': 1,
    'status': 1, // 1=scheduled
    'startTime': DateTime.now().add(Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().add(Duration(days: 10)).millisecondsSinceEpoch ~/ 1000,
    'duration': 0,
    'teacher': _mockTeacher,
    'assistantTeacher': null,
  },
  5: {
    'id': 5,
    'name': '第一周作业：婚姻沟通练习',
    'lessonType': 5, // 作业(assignment)
    'courseId': 1,
    'courseName': '婚后幸福10讲',
    'chapterId': 3,
    'chapterName': '第三个月',
    'classId': 1,
    'className': '2024级婚恋辅导1班',
    'discussMode': 1,
    'status': 2, // 2=ongoing
    'startTime': DateTime.now().subtract(Duration(days: 7)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().add(Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
    'duration': 0,
    'teacher': _mockTeacher,
    'assistantTeacher': null,
  },
};

// 首页课节列表：返回所有 5 种类型的课节（每种一个）
final _mockLessons = _baseLessons.values.toList();

final _mockAssignments = [
  {
    'id': 101,
    'name': '第一周作业：Widget练习',
    'lessonType': 5, // 5=作业
    'discussMode': 1,
    'classId': 1,
    'courseId': 1,
    'courseName': 'Flutter 开发实战',
    'chapterId': 2,
    'chapterName': '第二章：Widget 基础',
    'teacher': _mockTeacher,
    'assistantTeacher': null,
    'startTime': DateTime.now().subtract(Duration(days: 7)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().add(Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
    'duration': 0,
    'status': 1,
    'liveLink': '',
    'liveProvider': '',
  },
  {
    'id': 102,
    'name': '第二周作业：状态管理',
    'lessonType': 5, // 5=作业
    'discussMode': 1,
    'classId': 1,
    'courseId': 1,
    'courseName': 'Flutter 开发实战',
    'chapterId': 3,
    'chapterName': '第三章：状态管理',
    'teacher': _mockTeacher,
    'assistantTeacher': null,
    'startTime': DateTime.now().subtract(Duration(days: 3)).millisecondsSinceEpoch ~/ 1000,
    'endTime': DateTime.now().subtract(Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
    'duration': 0,
    'status': 3,
    'liveLink': '',
    'liveProvider': '',
  },
];

final _mockCourses = [
  {
    'id': 1,
    'name': '婚后幸福10讲',
    'classId': 1,
    'className': '2024级婚恋辅导1班',
    'status': 1,
  },
  {
    'id': 2,
    'name': 'Flutter 进阶课程',
    'classId': 2,
    'className': '2024级软件工程2班',
    'status': 1,
  },
  {
    'id': 3,
    'name': 'Dart 编程语言',
    'classId': 3,
    'className': '2024级计算机科学1班',
    'status': 1,
  },
];

// 课程章节数据：使用统一的课节数据源
final _mockChapters = [
  {
    'id': 1,
    'name': '第一个月',
    'order': 1,
    'lessonCount': 2,
    'lessons': [
      {
        'id': _baseLessons[1]!['id'],
        'name': _baseLessons[1]!['name'],
        'lessonType': _baseLessons[1]!['lessonType'],
        'order': 1,
        'status': _baseLessons[1]!['status'],
        'startTime': _baseLessons[1]!['startTime'],
        'endTime': _baseLessons[1]!['endTime'],
      },
      {
        'id': _baseLessons[2]!['id'],
        'name': _baseLessons[2]!['name'],
        'lessonType': _baseLessons[2]!['lessonType'],
        'order': 2,
        'status': _baseLessons[2]!['status'],
        'startTime': _baseLessons[2]!['startTime'],
        'endTime': _baseLessons[2]!['endTime'],
      },
    ],
  },
  {
    'id': 2,
    'name': '第二个月',
    'order': 2,
    'lessonCount': 2,
    'lessons': [
      {
        'id': _baseLessons[3]!['id'],
        'name': _baseLessons[3]!['name'],
        'lessonType': _baseLessons[3]!['lessonType'],
        'order': 1,
        'status': _baseLessons[3]!['status'],
        'startTime': _baseLessons[3]!['startTime'],
        'endTime': _baseLessons[3]!['endTime'],
      },
      {
        'id': _baseLessons[4]!['id'],
        'name': _baseLessons[4]!['name'],
        'lessonType': _baseLessons[4]!['lessonType'],
        'order': 2,
        'status': _baseLessons[4]!['status'],
        'startTime': _baseLessons[4]!['startTime'],
        'endTime': _baseLessons[4]!['endTime'],
      },
    ],
  },
  {
    'id': 3,
    'name': '第三个月',
    'order': 3,
    'lessonCount': 1,
    'lessons': [
      {
        'id': _baseLessons[5]!['id'],
        'name': _baseLessons[5]!['name'],
        'lessonType': _baseLessons[5]!['lessonType'],
        'order': 1,
        'status': _baseLessons[5]!['status'],
        'startTime': _baseLessons[5]!['startTime'],
        'endTime': _baseLessons[5]!['endTime'],
      },
    ],
  },
];

Map<String, dynamic> _getMockLessonDetail(int id) {
  // 从统一数据源读取基础课节信息
  final baseLesson = _baseLessons[id];

  if (baseLesson == null) {
    // ID 不存在时，返回默认课节
    return {
      'id': id,
      'name': '课节 $id',
      'courseId': 1,
      'courseName': '婚后幸福10讲',
      'chapterId': 1,
      'chapterName': '第一个月',
      'classId': 1,
      'className': '2024级婚恋辅导1班',
      'lessonType': 3,
      'discussMode': 1,
      'status': 1,
      'startTime': DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'endTime': DateTime.now().add(Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000,
      'duration': 120,
      'description': '课程备注',
      'content': '课程内容详情',
      'teacher': _mockTeacher,
      'assistantTeacher': null,
      'attachments': [],
    };
  }

  // 复制基础信息并添加详情字段
  final detail = Map<String, dynamic>.from(baseLesson);
  final lessonType = baseLesson['lessonType'] as int;

  // 根据课节类型添加特定字段
  switch (lessonType) {
    case 1: // 录播(video)
      detail['description'] = '通过录播课程学习夫妻沟通的有效技巧';
      detail['content'] = '婚恋辅导实用技巧手册 婚恋辅导实用技巧手册 日常生活中的亲密关系，往往不是靠激烈的表白或一次性承诺来维系的，而是靠点滴的沟通、情感表达和共同成长来凝聚。';
      detail['attachments'] = [];
      detail['videoInfo'] = {
        'duration': 90,
        'size': 156789120, // 149.5MB
        'format': 'mp4',
        'cover': 'https://picsum.photos/seed/video${id}/400/225',
      };
      break;

    case 2: // 图文(text)
      detail['description'] = '学习如何建立和维护亲密关系';
      detail['content'] = '婚恋辅导实用技巧手册 婚恋辅导实用技巧手册 日常生活中的亲密关系，往往不是靠激烈的表白或一次性承诺来维系的，而是靠点滴的沟通、情感表达和共同成长来凝聚。';
      detail['attachments'] = [
        {
          'filename': '附件一2025婚姻辅导文档.doc',
          'fullpath': 'https://example.com/files/doc1.doc',
          'md5': 'abc123doc',
          'size': 2765824, // 2.64MB
        },
        {
          'filename': '附件二2025婚姻辅导文档.ppt',
          'fullpath': 'https://example.com/files/ppt1.ppt',
          'md5': 'def456ppt',
          'size': 1069056, // 1.02MB
        },
      ];
      break;

    case 3: // 直播(live)
      detail['description'] = '直播互动课程，实时解答婚姻问题';
      detail['content'] = '婚恋辅导实用技巧手册 婚恋辅导实用技巧手册 日常生活中的亲密关系，往往不是靠激烈的表白或一次性承诺来维系的，而是靠点滴的沟通、情感表达和共同成长来凝聚。';
      detail['attachments'] = [];
      detail['liveLink'] = 'https://live.example.com/room/12345';
      detail['liveProvider'] = 'zoom';
      break;

    case 4: // 讨论(discussion)
      detail['description'] = '小组讨论：分享你在家庭矛盾中的经验';
      detail['content'] = '请在讨论区分享你的经验和看法：\n1. 你遇到过哪些家庭矛盾？\n2. 你是如何处理的？\n3. 有什么心得体会？';
      detail['attachments'] = [];
      detail['discussionTopic'] = '如何处理家庭矛盾';
      detail['participantCount'] = 23;
      break;

    case 5: // 作业(assignment)
      detail['description'] = '完成本周的婚姻沟通练习作业';
      detail['content'] = '作业要求：\n1. 与伴侣进行一次30分钟的深度沟通\n2. 记录沟通过程中的感受\n3. 提交不少于500字的心得体会';
      detail['attachments'] = [
        {
          'filename': '作业模板.docx',
          'fullpath': 'https://example.com/files/assignment-template.docx',
          'md5': 'template123',
          'size': 45678,
        },
      ];
      detail['submissionRequired'] = true;
      detail['submissionStatus'] = 0; // 0=未提交, 1=已提交, 2=已批改
      break;
  }

  return detail;
}

Map<String, dynamic> _getMockCourseDetail(int id) {
  // 根据不同的 courseId 返回不同的课程数据
  switch (id) {
    case 1:
      return {
        'id': 1,
        'name': '婚后幸福10讲',
        'description': '专业的婚恋辅导课程，帮助夫妻建立更好的沟通方式，维护亲密关系，处理家庭矛盾。',
        'classId': 1,
        'className': '2024级婚恋辅导1班',
        'startDate': DateTime.now().subtract(Duration(days: 30)).millisecondsSinceEpoch ~/ 1000,
        'endDate': DateTime.now().add(Duration(days: 90)).millisecondsSinceEpoch ~/ 1000,
        'status': 1,
        'chapters': _mockChapters,
      };

    case 2:
      return {
        'id': 2,
        'name': 'Flutter 进阶课程',
        'description': '深入学习 Flutter 高级特性，包括动画、性能优化、插件开发、平台通道等进阶内容。',
        'classId': 2,
        'className': '2024级软件工程2班',
        'startDate': DateTime.now().subtract(Duration(days: 20)).millisecondsSinceEpoch ~/ 1000,
        'endDate': DateTime.now().add(Duration(days: 70)).millisecondsSinceEpoch ~/ 1000,
        'status': 1,
        'chapters': [
          {
            'id': 11,
            'name': '第一个月：动画系统',
            'order': 1,
            'lessonCount': 3,
            'lessons': [
              {'id': 101, 'name': '隐式动画', 'lessonType': 1, 'order': 1, 'status': 2, 'startTime': DateTime.now().subtract(Duration(days: 5)).millisecondsSinceEpoch ~/ 1000, 'duration': 90},
              {'id': 102, 'name': '显式动画', 'lessonType': 3, 'order': 2, 'status': 1, 'startTime': DateTime.now().add(Duration(hours: 3)).millisecondsSinceEpoch ~/ 1000, 'duration': 120},
              {'id': 103, 'name': '动画实战', 'lessonType': 1, 'order': 3, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 2)).millisecondsSinceEpoch ~/ 1000, 'duration': 100},
            ],
          },
          {
            'id': 12,
            'name': '第二个月：性能优化',
            'order': 2,
            'lessonCount': 2,
            'lessons': [
              {'id': 104, 'name': '渲染优化', 'lessonType': 2, 'order': 1, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 5)).millisecondsSinceEpoch ~/ 1000, 'duration': 90},
              {'id': 105, 'name': '内存管理', 'lessonType': 3, 'order': 2, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 7)).millisecondsSinceEpoch ~/ 1000, 'duration': 120},
            ],
          },
        ],
      };

    case 3:
      return {
        'id': 3,
        'name': 'Dart 编程语言',
        'description': '系统学习 Dart 编程语言，包括语法基础、面向对象、异步编程、泛型等核心知识。',
        'classId': 3,
        'className': '2024级计算机科学1班',
        'startDate': DateTime.now().subtract(Duration(days: 15)).millisecondsSinceEpoch ~/ 1000,
        'endDate': DateTime.now().add(Duration(days: 45)).millisecondsSinceEpoch ~/ 1000,
        'status': 1,
        'chapters': [
          {
            'id': 21,
            'name': '第一个月：语法基础',
            'order': 1,
            'lessonCount': 2,
            'lessons': [
              {'id': 201, 'name': '变量与类型', 'lessonType': 1, 'order': 1, 'status': 3, 'startTime': DateTime.now().subtract(Duration(days: 10)).millisecondsSinceEpoch ~/ 1000, 'duration': 60},
              {'id': 202, 'name': '流程控制', 'lessonType': 1, 'order': 2, 'status': 2, 'startTime': DateTime.now().subtract(Duration(days: 3)).millisecondsSinceEpoch ~/ 1000, 'duration': 80},
            ],
          },
          {
            'id': 22,
            'name': '第二个月：面向对象',
            'order': 2,
            'lessonCount': 3,
            'lessons': [
              {'id': 203, 'name': '类与对象', 'lessonType': 3, 'order': 1, 'status': 1, 'startTime': DateTime.now().add(Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000, 'duration': 100},
              {'id': 204, 'name': '继承与多态', 'lessonType': 1, 'order': 2, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 3)).millisecondsSinceEpoch ~/ 1000, 'duration': 90},
              {'id': 205, 'name': 'Mixin 混入', 'lessonType': 2, 'order': 3, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 6)).millisecondsSinceEpoch ~/ 1000, 'duration': 70},
            ],
          },
          {
            'id': 23,
            'name': '第三个月：异步编程',
            'order': 3,
            'lessonCount': 2,
            'lessons': [
              {'id': 206, 'name': 'Future 与 async/await', 'lessonType': 3, 'order': 1, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 10)).millisecondsSinceEpoch ~/ 1000, 'duration': 120},
              {'id': 207, 'name': 'Stream 流式编程', 'lessonType': 4, 'order': 2, 'status': 1, 'startTime': DateTime.now().add(Duration(days: 14)).millisecondsSinceEpoch ~/ 1000, 'duration': 110},
            ],
          },
        ],
      };

    default:
      // 默认返回课程 1 的数据
      return {
        'id': id,
        'name': 'Flutter 开发实战',
        'description': '从零开始学习 Flutter 移动应用开发，包括 Dart 语言基础、Widget 系统、状态管理等核心内容。',
        'classId': 1,
        'className': '2024级软件工程1班',
        'startDate': DateTime.now().subtract(Duration(days: 30)).millisecondsSinceEpoch ~/ 1000,
        'endDate': DateTime.now().add(Duration(days: 60)).millisecondsSinceEpoch ~/ 1000,
        'status': 1,
        'chapters': _mockChapters,
      };
  }
}

// ============ IM Contacts Handlers ============

/// 将 user 转换为 IM contact 格式
Map<String, dynamic> _userToImContact(Map<String, dynamic> user) {
  final roles = List<String>.from(user['roles'] ?? []);
  // 获取主要角色（优先级：admin > teacher > student）
  String role = 'student';
  if (roles.contains('super_admin')) role = 'super_admin';
  else if (roles.contains('admin')) role = 'admin';
  else if (roles.contains('senior_teacher')) role = 'senior_teacher';
  else if (roles.contains('teacher')) role = 'teacher';
  else if (roles.contains('class_monitor')) role = 'class_monitor';

  return {
    'uid': user['id'],
    'nickname': user['nickname'],
    'avatar': user['avatar'],
    'gender': user['gender'],
    'email': user['email'],
    'role': role,
    'class_name': user['className'],
    'updated_at': user['updatedAt'],
  };
}

Response _handleImContacts(Request request) {
  final page = int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
  final pageSize = int.tryParse(request.url.queryParameters['page_size'] ?? '100') ?? 100;
  final updatedAfterStr = request.url.queryParameters['updated_after'];

  print('👥 Get IM contacts: page=$page, pageSize=$pageSize, updatedAfter=$updatedAfterStr');

  // 从 users.json 转换为 IM 联系人格式
  var result = _allUsers.map(_userToImContact).toList();

  // 增量同步：只返回 updatedAfter 之后更新的联系人
  if (updatedAfterStr != null) {
    final updatedAfter = DateTime.tryParse(updatedAfterStr);
    if (updatedAfter != null) {
      result = result.where((c) {
        final updatedAt = c['updated_at'] as String?;
        if (updatedAt == null) return false;
        final contactUpdated = DateTime.tryParse(updatedAt);
        return contactUpdated != null && contactUpdated.isAfter(updatedAfter);
      }).toList();
    }
  }

  // 分页
  final startIndex = (page - 1) * pageSize;
  final endIndex = startIndex + pageSize;
  final pagedResult = result.length > startIndex
      ? result.sublist(startIndex, endIndex > result.length ? result.length : endIndex)
      : <Map<String, dynamic>>[];

  return Response.ok(
    jsonEncode({
      'code': 0,
      'message': 'success',
      'data': pagedResult,
      'total': result.length,
      'has_more': endIndex < result.length,
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

Response _handleImContactsSearch(Request request) {
  final keyword = request.url.queryParameters['keyword'] ?? '';
  final page = int.tryParse(request.url.queryParameters['page'] ?? '1') ?? 1;
  final pageSize = int.tryParse(request.url.queryParameters['page_size'] ?? '20') ?? 20;

  print('🔍 Search IM contacts: keyword=$keyword, page=$page');

  // 从 users.json 转换为 IM 联系人格式，然后搜索
  var result = _allUsers.map(_userToImContact).where((c) {
    final nickname = (c['nickname'] as String).toLowerCase();
    return nickname.contains(keyword.toLowerCase());
  }).toList();

  // 分页
  final startIndex = (page - 1) * pageSize;
  final endIndex = startIndex + pageSize;
  final pagedResult = result.length > startIndex
      ? result.sublist(startIndex, endIndex > result.length ? result.length : endIndex)
      : <Map<String, dynamic>>[];

  return Response.ok(
    jsonEncode({
      'code': 0,
      'message': 'success',
      'data': pagedResult,
      'total': result.length,
      'has_more': endIndex < result.length,
    }),
    headers: {'Content-Type': 'application/json'},
  );
}

// IM 联系人数据现在从 data/users.json 动态加载，见 _userToImContact 函数
