# 开发注意事项

> **创建时间**: 2025-11-19
> **更新时间**: 2025-11-19
> **重要性**: ⚠️ 必读

---

## 零、现有数据层实现

### 0.1 Domain Entities (直接使用)

| Entity | 路径 | 说明 |
|--------|------|------|
| `Lesson` | `shared/domain/entities/lesson.dart` | 首页课时列表项 |
| `LessonDetail` | `shared/domain/entities/lesson.dart` | 课时详情 |
| `Course` | `shared/domain/entities/course.dart` | 课程 |
| `Chapter` | `shared/domain/entities/chapter.dart` | 章节 |
| `ClassInfo` | `shared/domain/entities/class_info.dart` | 班级信息 |
| `ClassMembers` | `shared/domain/entities/class_members.dart` | 班级成员 |
| `MemberInfo` | `shared/domain/entities/member_info.dart` | 成员信息(老师/学生) |
| `Attachment` | `shared/domain/entities/attachment.dart` | 附件 |
| `User` | `shared/domain/entities/user.dart` | 用户 |

### 0.2 Enums (直接使用)

| Enum | 路径 | 值 |
|------|------|-----|
| `LessonType` | `shared/domain/enums/lesson_type.dart` | video(1), text(2), live(3), discussion(4), assignment(5) |
| `LessonStatus` | `shared/domain/enums/lesson_status.dart` | 课时状态 |
| `CourseStatus` | `shared/domain/enums/course_status.dart` | 课程状态 |
| `ClassStatus` | `shared/domain/enums/class_status.dart` | 班级状态 |
| `DiscussMode` | `shared/domain/enums/discuss_mode.dart` | 讨论模式 |
| `Gender` | `shared/domain/enums/gender.dart` | 性别 |
| `UserRole` | `shared/domain/enums/user_role.dart` | 用户角色 |

### 0.3 Repository Providers (已实现)

```dart
// lib/shared/di/shared_dependency_injection.dart

// 直接使用这些Provider获取Repository
final lessonRepo = ref.watch(lessonRepositoryProvider);
final courseRepo = ref.watch(courseRepositoryProvider);
final classRepo = ref.watch(classRepositoryProvider);
final fileRepo = ref.watch(fileRepositoryProvider);

// Auth相关
// lib/features/auth/di/auth_dependency_injection.dart
final authRepo = ref.watch(authRepositoryProvider);
```

### 0.4 Lesson Entity 字段说明

```dart
class Lesson {
  final int id;
  final String name;           // 小节名称
  final LessonType lessonType; // 课时类型
  final int classId;
  final int courseId;
  final String courseName;     // 所属课程名称
  final int chapterId;
  final String? chapterName;   // 所属章节名称
  final MemberInfo? teacher;
  final MemberInfo? assistantTeacher;
  final int startTime;         // Unix timestamp (秒)
  final int endTime;           // Unix timestamp (秒)
  final int duration;          // 分钟
  final LessonStatus status;
  final String? liveLink;      // 直播链接
  final String? liveProvider;  // 直播提供商
}

class LessonDetail extends Lesson {
  final String description;    // 课时描述
  final String className;      // 班级名称
  final MemberInfo? seniorTeacher;
  final List<Attachment> attachments;  // 附件列表
  final String? content;       // 课时内容(图文课)
  final String? remark;        // 教学备注
}
```

### 0.5 使用示例

```dart
// HomePage中使用
class HomePage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonRepo = ref.watch(lessonRepositoryProvider);

    return FutureBuilder<List<Lesson>>(
      future: lessonRepo.getHomepageLessons(),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return ListView.builder(
            itemCount: snapshot.data!.length,
            itemBuilder: (context, index) {
              final lesson = snapshot.data![index];
              return LessonCard(
                lessonType: lesson.lessonType,
                courseName: lesson.courseName,
                lessonName: lesson.name,
                date: formatDate(lesson.startTime, lesson.endTime),
                teacher: lesson.teacher != null
                    ? TeacherInfoData(
                        name: lesson.teacher!.nickname,
                        avatar: lesson.teacher!.avatar,
                        role: '老师',
                      )
                    : null,
                // ...
              );
            },
          );
        }
        return LoadingWidget();
      },
    );
  }
}
```

---

## 一、命名规范

### 1.1 数据模型层级

**正确的层级关系**:
```
班级 (Class) → 课程 (Course) → 章节 (Chapter) → 小节 (Lesson)
```

**常见错误**:
```dart
// ❌ 错误 - 混淆Course和Lesson
class CourseCard  // 实际显示的是Lesson
String courseType // 实际是lessonType

// ✅ 正确
class LessonCard
String lessonType
```

### 1.2 组件命名对照

| 概念 | 正确命名 | 错误命名 |
|------|---------|---------|
| 小节卡片 | LessonCard | CourseCard |
| 小节类型标签 | LessonTypeTag | CourseTypeTag |
| 小节详情页 | LessonDetailPage | CourseDetailPage (这个是课程详情) |
| 课程详情页 | CourseDetailPage | LessonDetailPage |

### 1.3 LessonType 枚举

**Domain层枚举** (应统一使用此版本):
```dart
// lib/shared/domain/enums/lesson_type.dart
enum LessonType {
  video(1),       // 录播课
  text(2),        // 图文课
  live(3),        // 直播课
  discussion(4),  // 讨论课
  assignment(5);  // 作业

  const LessonType(this.value);
  final int value;

  static LessonType fromInt(int value) {
    return LessonType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => LessonType.video,
    );
  }
}
```

**⚠️ 待协调**: `shared/widgets/lesson/lesson_card.dart` 中有独立的 `LessonType` 枚举，需要统一为 domain 层的枚举。

**迁移方案**:
```dart
// 旧代码 (lesson_card.dart)
enum LessonType { live, recorded, article, discussion }

// 应改为使用domain层
import 'package:arise_edx/shared/domain/enums/lesson_type.dart';
// LessonType.live, LessonType.video, LessonType.text, LessonType.discussion
```

**映射关系**:
| Widget枚举 | Domain枚举 | 说明 |
|-----------|-----------|------|
| live | LessonType.live | 直播课 |
| recorded | LessonType.video | 录播课 |
| article | LessonType.text | 图文课 |
| discussion | LessonType.discussion | 讨论课 |

---

## 二、角色系统

### 2.1 六种角色

| 角色 | 前端显示 | 说明 |
|------|---------|------|
| `student` | 学生样式 | 普通学生 |
| `class_monitor` | 学生样式 | 班长，一期和普通学生一样 |
| `teacher` | 老师样式 | 普通老师 |
| `senior_teacher` | 老师样式 | 教务主任，前端和teacher一样 |
| `admin` | 老师样式 | 行政人员，IM中有组织工作 |
| `super_admin` | 老师样式 | 后台有更多职责，前端和admin一样 |

### 2.2 判断逻辑

**重要**: 老师角色优先于学生角色！

```dart
// lib/shared/utils/role_utils.dart

/// 判断是否有老师相关角色
bool isTeacherRole(List<String> roles) {
  return roles.contains('teacher') ||
         roles.contains('senior_teacher') ||
         roles.contains('admin') ||
         roles.contains('super_admin');
}

/// 判断是否只有学生角色
bool isStudentOnly(List<String> roles) {
  return !isTeacherRole(roles) &&
         (roles.contains('student') || roles.contains('class_monitor'));
}

// 使用示例
final user = ref.watch(authProvider).user;
if (isTeacherRole(user?.roles ?? [])) {
  // 显示老师界面，Tab显示"工作台"
} else {
  // 显示学生界面，Tab显示"学习"
}
```

### 2.3 常见错误

```dart
// ❌ 错误 - 只检查student
if (roles.contains('student')) {
  showStudentUI();
} else {
  showTeacherUI();
}
// 问题: 一个人可能同时有student和teacher角色

// ✅ 正确 - 老师角色优先
if (isTeacherRole(roles)) {
  showTeacherUI();
} else {
  showStudentUI();
}
```

---

## 三、目录结构约定

### 3.1 新旧代码隔离

**重构期间**:
- 新代码放在 `features/xxx_v2/` 或新目录
- 旧代码保持原样不动
- 使用 feature flag 切换

**重构完成后**:
- 删除旧代码
- 重命名 `xxx_v2` → `xxx`
- 更新所有导入

### 3.2 Feature目录结构

```
features/xxx/
├── di/
│   └── xxx_dependency_injection.dart
├── domain/
│   ├── entities/
│   └── repositories/ (可选，已有shared)
├── presentation/
│   ├── providers/
│   │   └── xxx_provider.dart
│   ├── pages/
│   │   └── xxx_page.dart
│   └── widgets/
└── README.md
```

### 3.3 导入规则

```dart
// ✅ 相对导入同模块内文件
import '../providers/home_provider.dart';
import '../widgets/home_header.dart';

// ✅ 绝对导入跨模块文件
import 'package:arise_edx/shared/widgets/lesson/lesson_card.dart';
import 'package:arise_edx/shared/di/shared_dependency_injection.dart';

// ❌ 避免导入旧代码到新代码
import 'package:arise_edx/features/home/...'; // 旧代码
```

---

## 四、Provider规范

### 4.1 DI Provider 使用

```dart
// 获取Repository
final lessonRepo = ref.watch(lessonRepositoryProvider);
final classRepo = ref.watch(classRepositoryProvider);
final courseRepo = ref.watch(courseRepositoryProvider);
final fileRepo = ref.watch(fileRepositoryProvider);
final authRepo = ref.watch(authRepositoryProvider);
```

### 4.2 StateNotifier 模式

```dart
// 1. 定义State
@freezed
class HomeState with _$HomeState {
  const factory HomeState({
    @Default(false) bool isLoading,
    @Default([]) List<Lesson> lessons,
    String? error,
  }) = _HomeState;
}

// 2. 定义Notifier
class HomeNotifier extends StateNotifier<HomeState> {
  HomeNotifier(this._lessonRepository) : super(const HomeState());

  final LessonRepository _lessonRepository;

  Future<void> loadLessons() async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final lessons = await _lessonRepository.getHomepageLessons();
      state = state.copyWith(isLoading: false, lessons: lessons);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

// 3. 定义Provider
final homeProvider = StateNotifierProvider<HomeNotifier, HomeState>((ref) {
  final repository = ref.watch(lessonRepositoryProvider);
  return HomeNotifier(repository);
});
```

### 4.3 在Widget中使用

```dart
class HomePage extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(homeProvider);
    final notifier = ref.read(homeProvider.notifier);

    if (state.isLoading) {
      return const LoadingWidget();
    }

    if (state.error != null) {
      return ErrorWidget(
        message: state.error!,
        onRetry: () => notifier.loadLessons(),
      );
    }

    return ListView.builder(
      itemCount: state.lessons.length,
      itemBuilder: (context, index) {
        return LessonCard(lesson: state.lessons[index]);
      },
    );
  }
}
```

---

## 五、API调用规范

### 5.1 API路径前缀

所有API使用 `/api/v1/` 前缀，不是 `/api/`。

```dart
// ✅ 正确
GET /api/v1/lessons/homepage
POST /api/v1/auth/login

// ❌ 错误
GET /api/lessons/homepage
```

### 5.2 响应格式

```dart
// API响应统一包装
class ApiResponse<T> {
  final int code;      // 10000 = 成功
  final String msg;
  final T? data;
  final int timestamp;

  bool get isSuccess => code == 10000;
}
```

### 5.3 错误处理

```dart
try {
  final response = await dio.get('/api/v1/lessons/homepage');
  final apiResponse = ApiResponse.fromJson(response.data);

  if (!apiResponse.isSuccess) {
    throw ApiException(apiResponse.msg);
  }

  return apiResponse.data;
} on DioException catch (e) {
  // 网络错误
  throw NetworkException(e.message);
} catch (e) {
  // 其他错误
  throw UnknownException(e.toString());
}
```

---

## 六、主题和样式

### 6.1 获取主题

```dart
// ConsumerWidget中
final theme = AppTheme.of(ref);

// 使用颜色
color: theme.primary
color: theme.textPrimary
color: theme.surface
```

### 6.2 课时类型颜色

```dart
// AppThemeExtension中定义
Color get courseLive;       // 直播课 - 蓝色
Color get courseRecorded;   // 录播课 - 橙色
Color get courseArticle;    // 图文课 - 黄色
Color get courseDiscussion; // 讨论课 - 紫色
```

### 6.3 字体规范

```dart
// 使用预定义样式
style: AppTypography.headlineLarge  // 大标题
style: AppTypography.titleMedium    // 中等标题
style: AppTypography.bodyMedium     // 正文
style: AppTypography.labelSmall     // 标签

// 需要修改颜色时
style: AppTypography.bodyMedium.copyWith(
  color: theme.textSecondary,
)
```

---

## 七、常见坑点

### 7.1 ConsumerWidget vs StatelessWidget

```dart
// ❌ 错误 - 在StatelessWidget中无法使用ref
class MyWidget extends StatelessWidget {
  Widget build(BuildContext context) {
    final theme = AppTheme.of(ref); // Error: ref未定义
  }
}

// ✅ 正确 - 使用ConsumerWidget
class MyWidget extends ConsumerWidget {
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
  }
}
```

### 7.2 Provider初始化时机

```dart
// ❌ 错误 - 在build中调用notifier方法会导致重复调用
Widget build(BuildContext context, WidgetRef ref) {
  ref.read(homeProvider.notifier).loadLessons(); // 每次rebuild都会调用
  return ...;
}

// ✅ 正确 - 使用initState或autoDispose
class HomePageState extends ConsumerState<HomePage> {
  @override
  void initState() {
    super.initState();
    // 只在初始化时调用一次
    Future.microtask(() {
      ref.read(homeProvider.notifier).loadLessons();
    });
  }
}

// 或使用FutureProvider
final homeLessonsProvider = FutureProvider<List<Lesson>>((ref) async {
  final repo = ref.watch(lessonRepositoryProvider);
  return repo.getHomepageLessons();
});
```

### 7.3 BuildContext在async中

```dart
// ❌ 错误 - async后使用context可能已失效
onPressed: () async {
  await someAsyncOperation();
  Navigator.of(context).pop(); // context可能已失效
}

// ✅ 正确 - 先检查mounted
onPressed: () async {
  await someAsyncOperation();
  if (context.mounted) {
    Navigator.of(context).pop();
  }
}
```

### 7.4 List equality

```dart
// ❌ 错误 - List比较是引用比较
if (state.lessons == newLessons) // 总是false

// ✅ 正确 - 使用Equatable或DeepCollectionEquality
// 在State中使用@freezed会自动处理
```

---

## 八、测试相关

### 8.1 Mock Repository

```dart
class MockLessonRepository implements LessonRepository {
  @override
  Future<List<Lesson>> getHomepageLessons() async {
    return [
      Lesson(id: 1, name: 'Test Lesson', ...),
    ];
  }
}
```

### 8.2 Provider Override

```dart
testWidgets('should display lessons', (tester) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        lessonRepositoryProvider.overrideWithValue(MockLessonRepository()),
      ],
      child: const MaterialApp(home: HomePage()),
    ),
  );
});
```

---

## 九、性能注意事项

### 9.1 避免不必要的rebuild

```dart
// ❌ 错误 - 监听整个state会导致任何变化都rebuild
final state = ref.watch(homeProvider);

// ✅ 更好 - 只监听需要的部分
final lessons = ref.watch(homeProvider.select((s) => s.lessons));
final isLoading = ref.watch(homeProvider.select((s) => s.isLoading));
```

### 9.2 图片加载

```dart
// 使用cached_network_image
CachedNetworkImage(
  imageUrl: avatarUrl,
  placeholder: (_, __) => const CircularProgressIndicator(),
  errorWidget: (_, __, ___) => const Icon(Icons.error),
)
```

### 9.3 列表优化

```dart
// 使用ListView.builder而不是Column+map
ListView.builder(
  itemCount: lessons.length,
  itemBuilder: (context, index) => LessonCard(lesson: lessons[index]),
)
```

---

## 十、导航系统规范

### 10.1 响应式布局架构

```dart
// MainLayout 自动选择布局模式
MainLayout
├── ResponsiveHelper.getLayoutMode()
├── TabMode (< 600px) → MobileLayout (底部Tab)
└── SidebarMode (> 840px) → DesktopLayout (侧边栏)
```

### 10.2 导航配置

```dart
// lib/app/navigation/navigation_constants.dart
// 所有导航项集中管理，支持i18n

// 获取Tab配置（支持角色判断）
final tabs = NavigationConstants.getTabItems(context, isTeacher);
// 获取页面列表（支持角色判断）
final pages = NavigationConstants.getPages(isTeacher);
```

### 10.3 注意事项

```dart
// ⚠️ TabNavigation 溢出问题 (TD-014)
// 动态计算间距，使用 Expanded 和 mainAxisSize: MainAxisSize.min

// ⚠️ SidebarNavigation 硬编码 (TD-015)
// 使用 i18n，不要硬编码文本

// ⚠️ 角色判断
// 老师角色优先，决定显示"工作台"还是"学习"
final showTeacherUI = RoleUtils.isTeacherRole(user?.roles ?? []);
```

---

## 十一、日志规范

### 11.1 使用 Logger 而不是 print

```dart
// ❌ 错误 - 禁止使用print
print('Loading lessons...');
print('Error: $e');

// ✅ 正确 - 使用Logger
import 'package:arise_edx/core/logging/logger.dart';

Logger.debug('Loading lessons...');      // 调试信息（生产环境自动过滤）
Logger.info('User logged in');           // 重要信息
Logger.warning('Token will expire soon'); // 警告
Logger.error('Failed to load', error: e); // 错误
Logger.fatal('Critical failure');         // 严重错误
```

### 11.2 日志级别使用场景

| 级别 | 使用场景 | 生产环境 |
|------|---------|---------|
| debug | 调试信息、变量值、流程跟踪 | 不输出 |
| info | 重要操作、状态变化 | 输出 |
| warning | 潜在问题、即将过期 | 输出 |
| error | 捕获的异常、失败操作 | 输出 |
| fatal | 应用崩溃、无法恢复 | 输出 |

---

## 十二、错误处理规范

### 12.1 服务器错误使用 API 返回的消息

```dart
// ✅ 正确 - 使用 ApiResponse.msg
final response = ApiResponse.fromJson(data);
if (!response.isSuccess) {
  throw AppError(
    code: response.code,
    message: response.msg,  // 使用服务器返回的消息
  );
}

// ❌ 错误 - 使用预定义消息
throw AppError(
  code: response.code,
  message: ErrorMessages.getMessage(response.code),  // 服务器错误不应使用预定义
);
```

### 12.2 客户端错误使用预定义消息

```dart
// 客户端错误（网络、框架、认证）使用预定义
throw AppError.fromCode(NetworkErrorCodes.connectionTimeout);
throw AppError.fromCode(BusinessErrorCodes.authTokenExpired);
```

### 12.3 错误代码范围

| 范围 | 类型 | 消息来源 |
|------|------|---------|
| 10XXX | 网络错误 | 预定义 |
| 20XXX | 框架错误 | 预定义 |
| 30XXX | 认证错误 | 预定义 |
| 37XXX | IM错误 | 预定义 |
| 39XXX | 通用验证 | 预定义 |
| 31-36XXX | 业务错误 | ApiResponse.msg |
| 60-99XXX | 服务器错误 | ApiResponse.msg |

---

## 十三、Git提交规范

### 13.1 提交前检查

```bash
# 1. 运行分析
flutter analyze

# 2. 运行格式化
dart format .

# 3. 运行测试
flutter test

# 4. 检查技术债务标记
grep -r "TODO:" lib/
```

### 13.2 提交信息

```bash
# 格式
<type>(<scope>): <subject>

# 示例
feat(home): implement LessonCard with type tag
fix(auth): correct role priority logic
refactor(nav): migrate to 4-tab navigation
docs: update development notes
```

---

## 十四、跨会话一致性

### 14.1 AI助手须知

每次新会话开始时，AI应该：

1. **检查这些文档**:
   - `docs/REFACTORING_ROADMAP.md` - 当前进度
   - `docs/TECHNICAL_DEBT.md` - 技术债务
   - `docs/DEVELOPMENT_NOTES.md` - 本文档
   - `docs/UI_ARCHITECTURE_AND_DATAFLOW.md` - 架构设计

2. **确认当前状态**:
   - 当前Phase是什么？
   - 哪些任务已完成？
   - 有什么未解决的问题？

3. **遵循约定**:
   - 使用正确的命名 (Lesson不是Course)
   - 遵循角色判断逻辑 (老师优先)
   - 放置代码在正确目录

### 14.2 状态保存位置

| 信息类型 | 保存位置 |
|---------|---------|
| 当前Phase进度 | `REFACTORING_ROADMAP.md` 第七章 |
| 技术债务 | `TECHNICAL_DEBT.md` |
| 架构决策 | `UI_ARCHITECTURE_AND_DATAFLOW.md` |
| 开发规范 | 本文档 |

### 14.3 更新文档

任何重要决策或变更都应该更新相应文档，确保下次会话有完整上下文。

---

## 十五、紧急联系

- **项目文档**: `/docs/` 目录
- **架构设计**: `UI_ARCHITECTURE_AND_DATAFLOW.md`
- **CLAUDE.md**: 项目记忆和强制规则

---

## 十六、更新日志

| 日期 | 更新内容 |
|------|---------|
| 2025-11-19 | 初始版本 |
| 2025-11-19 | 添加导航系统规范(十)、日志规范(十一)、错误处理规范(十二) |
| 2025-11-19 | 修复章节编号(十三~十六) |
