# AriseEdx Flutter 项目架构设计

## 🏗️ 架构概览

本项目采用清洁架构（Clean Architecture）+ 模块化设计，确保代码的可维护性、可测试性和可扩展性。

### 核心架构图
```
┌─────────────────────────────────────────────────────────────┐
│                    📱 Presentation Layer                    │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │
│  │   Pages     │  │   Widgets   │  │  Riverpod   │         │
│  │   Routing   │  │   Forms     │  │  Providers  │         │
│  └─────────────┘  └─────────────┘  └─────────────┘         │
└─────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────┐
│                     💼 Domain Layer                        │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │
│  │  Use Cases  │  │  Entities   │  │ Repository  │         │
│  │             │  │             │  │ Interfaces  │         │
│  └─────────────┘  └─────────────┘  └─────────────┘         │
└─────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────┐
│                     📊 Data Layer                          │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │
│  │ Repository  │  │ Data Models │  │ Data Sources│         │
│  │ Implements  │  │             │  │ (API/Local) │         │
│  └─────────────┘  └─────────────┘  └─────────────┘         │
└─────────────────────────────────────────────────────────────┘
                              │
┌─────────────────────────────────────────────────────────────┐
│                   🏗️ Infrastructure Layer                  │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │
│  │   Network   │  │   Storage   │  │   Config    │         │
│  │   Services  │  │   Services  │  │   Utils     │         │
│  └─────────────┘  └─────────────┘  └─────────────┘         │
└─────────────────────────────────────────────────────────────┘
```

## 🏗️ 模块职责分工

### **Auth模块 = 认证基础设施（完整Clean Architecture）**

#### **核心职责**
- 🔐 **用户认证** - 登录、登出、令牌管理
- 🛡️ **权限验证** - 会话管理、权限检查
- 🔄 **状态管理** - AuthSession、认证状态
- 🌐 **独立API** - `/api/auth/*` 端点
- **架构特点** - 完整的domain/data/presentation三层架构

#### **数据模型**
```dart
// 认证会话
class AuthSession {
  final String token;
  final String refreshToken;
  final DateTime expiresAt;
  final User user;  // 使用Shared模块的User实体
  final DateTime createdAt;
}

// 认证状态
enum AuthStatus {
  initial,
  loading,
  authenticated,
  unauthenticated,
}
```

#### **主要接口**
```dart
abstract class AuthRepository {
  Future<AuthSession> login(String email, String password);
  Future<void> logout(String token);
  Future<AuthSession> refreshToken(String refreshToken);
  Future<bool> validateToken(String token);
  Future<User> getCurrentUser(String token);
  Future<bool> isLoggedIn();
}
```

#### **存储与同步（MVP）**
详见 [认证系统完整指南](./AUTH_GUIDE.md)
- **Token/Refresh/ExpiresAt/CreatedAt**：存于 SecureStorage（flutter_secure_storage）
- **UserInfo**：存于 SharedPreferences（含 updatedAt/version/etag/invalidated）
- **启动快速路径**：本地过期时间判定 → 决定路由（UI先行）
- **延迟路径**：非阻塞验证 Token；缓存失效或过期则同步用户；失败清缓存 → 未登录
- **生命周期**：应用恢复时触发一次验证（节流，详见常量）

### **Shared模块 = 核心业务数据层（完整Clean Architecture）**

#### **核心职责**
- 👤 **用户数据** - User实体、UserRepository接口和实现、UserDataSource
- 📚 **课程数据** - Course实体、CourseRepository接口和实现、CourseDataSource
- 🏫 **班级数据** - Class实体、ClassRepository接口和实现、ClassDataSource
- 🏢 **工作台数据** - WorkspaceFunction实体、WorkspaceRepository接口和实现
- 🔧 **共享组件** - UnifiedCourseCard等共享Widget
- 📊 **完整架构** - 包含domain/data/widgets三层完整实现

#### **数据模型**

包含User、Course、Class等业务实体。

详细API接口定义请参考 [移动端API接口文档](../api/移动端API接口.md)

#### **完整架构层次**
```
shared/
├── domain/                       # Domain层
│   ├── entities/                # 业务实体
│   │   ├── user.dart           # User实体
│   │   ├── course.dart         # Course实体
│   │   └── class.dart          # Class实体
│   └── repositories/           # Repository接口
│       ├── user_repository.dart
│       └── course_repository.dart
├── data/                        # Data层
│   ├── models/                 # DTO数据模型
│   │   ├── user_dto.dart
│   │   └── course_dto.dart
│   ├── repositories/           # Repository实现
│   │   ├── user_repository_impl.dart
│   │   └── course_repository_impl.dart
│   └── datasources/            # 数据源
│       ├── user_datasource.dart
│       └── course_datasource.dart
├── widgets/                     # 共享UI组件
│   └── course/
│       └── unified_course_card.dart
└── providers/                   # Provider配置
    └── shared_providers.dart
```

#### **主要接口**
```dart
// 用户Repository接口（domain层）
abstract class UserRepository {
  Future<User> getCurrentUser();
  Future<void> updateUser(User user);
  Future<User> getUserById(String id);
}

// 用户Repository实现（data层）
class UserRepositoryImpl implements UserRepository {
  final UserDataSource _dataSource;
  // ... 具体实现
}

// 课程Repository接口（domain层）
abstract class CourseRepository {
  Future<List<Course>> getHomeCourses();
  Future<List<Course>> getScheduleCourses();
}

// 课程Repository实现（data层）
class CourseRepositoryImpl implements CourseRepository {
  final CourseDataSource _dataSource;
  // ... 具体实现
}
```

### **Feature模块 = UI展示层（仅Presentation层）**

#### **核心职责**
- 🏠 **Home模块** - 首页UI展示、用户信息展示
- 📅 **Schedule模块** - 日程页面UI、课程安排展示
- 🏢 **Workspace模块** - 工作台页面UI、资源管理界面
- 💬 **Messages模块** - 消息页面UI、聊天界面
- 👤 **Profile模块** - 个人中心UI、设置页面
- 📚 **CoursesManagement模块** - 课程列表、详情页面UI

#### **架构特点**
- ✅ **仅包含presentation层**：pages/widgets/providers
- ✅ **不实现domain层**：不定义业务逻辑
- ✅ **不实现data层**：不处理数据访问
- ✅ **数据来自Shared**：通过Shared的Repository获取数据

#### **目录结构示例**
```
features/
├── home/
│   └── presentation/            # 仅presentation层
│       ├── pages/              # 首页页面
│       ├── widgets/            # 首页专属组件
│       └── providers/          # UI状态管理
├── schedule/
│   └── presentation/           # 仅presentation层
└── courses/
    └── presentation/           # 课程管理页面UI
```

#### **数据获取方式**
```dart
// Feature模块通过Shared模块的Repository获取数据
final userRepository = ref.watch(userRepositoryProvider);  // 来自Shared
final user = await userRepository.getCurrentUser();

final courseRepository = ref.watch(courseRepositoryProvider); // 来自Shared
final courses = await courseRepository.getHomeCourses();

// Feature模块通过Auth模块进行认证检查
final authState = ref.watch(authProvider);  // 来自Auth
final isAuthenticated = authState.isAuthenticated;
```

### **依赖关系**

#### **依赖关系图**
```
┌─────────────────────────────────────────────────────────────┐
│                    Feature Modules                         │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │    Home     │  │  Schedule   │  │  Workspace  │        │
│  │   Module    │  │   Module    │  │   Module    │        │
│  └─────────────┘  └─────────────┘  └─────────────┘        │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                 Shared Domain Layer                        │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │    User     │  │   Course    │  │   Class     │        │
│  │ Repository  │  │ Repository  │  │ Repository  │        │
│  └─────────────┘  └─────────────┘  └─────────────┘        │
└─────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────┐
│                 Auth Infrastructure                        │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐        │
│  │   Login     │  │   Logout    │  │   Token     │        │
│  │   Service   │  │   Service   │  │  Manager    │        │
│  └─────────────┘  └─────────────┘  └─────────────┘        │
└─────────────────────────────────────────────────────────────┘
```

#### **依赖规则**
1. **Feature模块** → **Shared模块** (获取User/Course/Class等业务数据)
2. **Feature模块** → **Auth模块** (认证状态检查)
3. **Auth模块** → **Shared模块** (使用统一User实体)
4. **禁止Feature间依赖** - Feature模块之间不直接依赖
5. **禁止循环依赖** - 确保架构清晰
6. **Feature不实现数据层** - 所有业务数据在Shared实现

### **模块职责对比表**

| 模块类型 | 架构层次 | 职责 | 数据 | API调用 | 依赖关系 |
|---------|---------|------|------|---------|----------|
| **Auth模块** | 完整Clean Architecture | 认证基础设施、流程管理 | AuthSession、Token | `/api/auth/*` | 独立，为其他模块提供认证 |
| **Shared模块** | 完整Clean Architecture | 共享业务数据的完整实现 | User、Course、Class实体及完整数据访问 | 通过DataSource调用各业务API | 为Feature提供数据服务 |
| **Feature模块** | 仅Presentation层 | UI展示和用户交互 | 仅UI状态 | 不直接调用API | 依赖Shared获取数据，依赖Auth认证 |

### **实际使用场景**

#### **认证流程**
```dart
// 1. 用户登录 (Auth模块)
final authSession = await authRepository.login(email, password);

// 2. 检查认证状态 (Auth模块)
final isAuthenticated = await authRepository.isLoggedIn();

// 3. 获取当前用户 (Auth模块使用Shared的User实体)
final user = await authRepository.getCurrentUser(token);
```

#### **业务数据获取（Feature → Shared）**
```dart
// Home模块 - 只有UI，通过Shared获取数据
final userRepository = ref.watch(userRepositoryProvider);  // Shared提供
final user = await userRepository.getCurrentUser();

final courseRepository = ref.watch(courseRepositoryProvider); // Shared提供
final courses = await courseRepository.getHomeCourses();

// Schedule模块 - 只有UI，通过Shared获取数据
final scheduleCourses = await courseRepository.getScheduleCourses();

// Workspace模块 - 只有UI，通过Shared获取数据
final workspaceRepository = ref.watch(workspaceRepositoryProvider); // Shared提供
final functions = await workspaceRepository.getFunctions();
```

#### **HTTP API调用层次**
```dart
// Auth模块 - 自己调用API
Auth DataSource → POST /api/auth/login
Auth DataSource → POST /api/auth/logout
Auth DataSource → POST /api/auth/refresh

// Shared模块 - 调用业务API
User DataSource → GET /api/users/me
Course DataSource → GET /api/courses
Class DataSource → GET /api/classes

// Feature模块 - 不直接调用API
Home Page → 通过Shared的Repository → Shared的DataSource → API
Schedule Page → 通过Shared的Repository → Shared的DataSource → API
```

## 📁 项目目录结构

```
lib/
├── main.dart                              # 应用入口
├── app/                                   # 🚀 应用层
│   ├── app.dart                           # App 主组件
│   ├── layout/                            # 📐 布局组件
│   │   ├── desktop_layout.dart            # 桌面端布局
│   │   ├── main_layout.dart               # 主布局入口
│   │   └── mobile_layout.dart             # 移动端布局
│   ├── navigation/                        # 🧭 导航组件
│   │   ├── navigation_constants.dart      # 导航常量
│   │   ├── sidebar_navigation.dart        # 侧边栏导航
│   │   └── tab_navigation.dart            # Tab导航
│   ├── responsive/                         # 📱 响应式工具
│   │   └── responsive_helper.dart         # 响应式助手
│   └── router/                            # 🛣️ 路由配置
│       ├── app_router.dart                # GoRouter配置
│       ├── route_guards.dart              # 路由守卫
│       └── route_names.dart               # 路由名称常量
│
├── core/                                  # 🏗️ 核心基础设施层
│   ├── constants/                         # 📋 常量定义
│   ├── core.dart                          # 📦 统一导出
│   ├── error/                             # ❌ 错误处理
│   │   ├── app_error.dart                 # 应用错误定义
│   │   ├── codes/                         # 错误代码
│   │   │   ├── client_error_codes.dart    # 客户端错误码
│   │   │   ├── error_messages.dart        # 错误消息
│   │   │   ├── http_error_codes.dart      # HTTP错误码
│   │   │   └── server_error_codes.dart    # 服务器错误码
│   │   └── error_handler.dart             # 错误处理器
│   ├── http/                              # 🌐 网络服务
│   │   ├── http.dart                      # HTTP客户端
│   │   ├── http_constants.dart            # HTTP常量
│   │   ├── http_status_utils.dart         # HTTP状态工具
│   │   └── network_info.dart              # 网络状态检测
│   ├── i18n/                              # 🌍 国际化
│   │   ├── app_localizations.dart         # 本地化配置
│   │   └── locale_provider.dart           # 语言Provider
│   └── themes/                            # 🎨 主题系统
│       ├── access/                        # 主题访问
│       │   └── theme_access.dart          # 主题访问器
│       ├── core/                          # 主题核心
│       │   ├── theme_extension.dart       # 主题扩展
│       │   └── theme_extension.tailor.dart # 主题扩展生成
│       ├── dimensions.dart                # 尺寸主题
│       ├── state/                         # 主题状态
│       │   └── theme_provider.dart        # 主题Provider
│       ├── themes.dart                    # 主题配置
│       └── typography.dart                # 字体主题
│
├── features/                              # 🎨 功能模块
│   ├── auth/                              # 🔐 认证模块
│   │   ├── data/                          # 数据层
│   │   │   ├── datasources/               # 数据源
│   │   │   ├── mappers/                   # 数据映射
│   │   │   ├── models/                    # 数据模型
│   │   │   ├── repositories/              # 仓库实现
│   │   │   └── services/                  # 服务层
│   │   ├── di/                            # 依赖注入
│   │   ├── domain/                        # 业务逻辑层
│   │   │   ├── entities/                  # 业务实体
│   │   │   ├── repositories/               # 仓库接口
│   │   │   └── usecases/                  # 用例
│   │   └── presentation/                  # 表现层
│   │       ├── pages/                     # 页面
│   │       ├── providers/                 # 状态管理
│   │       └── widgets/                    # 组件
│   ├── course/                            # 📚 课程模块 (共享)
│   │   ├── course.dart                    # 模块导出文件
│   │   ├── domain/                        # 业务逻辑层
│   │   │   └── entities/                  # 统一课程实体
│   │   ├── data/                          # 数据层
│   │   │   └── mappers/                   # 课程数据映射器
│   │   └── presentation/                  # 表现层
│   │       └── widgets/                   # 统一课程卡片组件
│   ├── courses/                           # 📚 课程管理模块
│   │   ├── data/                          # 数据层
│   │   │   ├── datasources/               # 数据源
│   │   │   ├── models/                    # 数据模型
│   │   │   └── repositories/               # 仓库实现
│   │   ├── domain/                        # 业务逻辑层
│   │   │   └── entities/                  # 业务实体
│   │   └── presentation/                  # 表现层
│   │       └── pages/                     # 页面
│   ├── home/                              # 🏠 首页模块
│   │   └── pages/                         # 页面
│   ├── messages/                          # 💬 消息模块
│   │   └── pages/                         # 页面
│   ├── profile/                           # 👤 个人资料模块
│   │   └── pages/                         # 页面
│   ├── schedule/                          # 📅 日程模块
│   │   └── pages/                         # 页面
│   └── workspace/                         # 🗂️ 工作台模块
│       └── pages/                         # 页面
│
└── shared/                                # 🤝 共享层
    ├── providers/                          # 共享Provider
    │   └── shared_providers.dart           # 共享Provider配置
    ├── shared.dart                         # 📦 统一导出
    └── widgets/                           # 🎁 通用组件
        └── common/                         # 通用组件
            ├── language_selector.dart      # 语言选择器
            └── theme_toggle_button.dart    # 主题切换按钮
```


## 🎯 各层职责说明

### 1. 📱 Presentation Layer (表现层)
- **Pages**: 具体的页面UI实现
- **Widgets**: 可复用的UI组件
- **Providers**: Riverpod状态管理
- **Routing**: 页面路由和导航

### 2. 💼 Domain Layer (领域层)
- **Entities**: 业务实体，包含业务逻辑
- **Use Cases**: 具体的业务用例操作
- **Repository Interfaces**: 数据访问的抽象接口
- **业务规则**: 核心业务逻辑和验证

### 3. 📊 Data Layer (数据层)
- **Repository Implementations**: 数据仓库的具体实现
- **Data Models**: JSON序列化的数据模型
- **DataSources**: 数据源（Remote API, Local Storage）
- **数据转换**: Entity ↔ Model 转换

### 4. 🏗️ Infrastructure Layer (基础设施层)
#### Core (核心基础设施)
- **网络服务**: Dio客户端、拦截器、网络状态检测
- **存储服务**: 安全存储、本地存储、缓存管理
- **配置管理**: 环境配置、远程配置服务
- **工具类**: 日志、验证器、日期工具等
- **错误处理**: 统一异常和错误处理机制

#### Shared (共享资源)
- **布局组件**: 响应式布局系统
- **通用组件**: 跨模块使用的UI组件
- **主题系统**: 应用主题、颜色、字体
- **扩展方法**: 通用扩展和工具方法

## ⚡ 依赖关系规则

```
┌─────────────────────────────────────────────────────────────┐
│                     Dependency Flow                        │
│                                                            │
│  App Layer ────┐                                           │
│               │                                           │
│  Features ────┼─→ Shared ──→ Core                          │
│               │                                           │
│  Features ────┘                                           │
│                                                            │
│  规则：外层依赖内层，内层不依赖外层                            │
└─────────────────────────────────────────────────────────────┘
```

### 具体依赖规则
1. **依赖方向**: 外层依赖内层，内层不依赖外层
2. **Core 层**: 不依赖任何其他层，纯基础设施
3. **Shared 层**: 只依赖 Core 层
4. **Features 层**: 可依赖 Core 和 Shared 层
5. **App 层**: 可依赖所有层，负责组装和配置
6. **同级隔离**: Features 之间不直接依赖，通过 Core 层通信

## 🔧 技术架构特性

### 状态管理 - Riverpod
```dart
// 全局状态管理示例
@riverpod
class AuthNotifier extends _$AuthNotifier {
  @override
  AsyncValue<User?> build() => const AsyncValue.data(null);
  
  Future<void> login(String email, String password) async {
    state = const AsyncValue.loading();
    try {
      final user = await ref.read(loginUseCaseProvider).execute(email, password);
      state = AsyncValue.data(user);
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }
}
```

### 路由管理 - GoRouter
```dart
// app/router/app_router.dart
final goRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authNotifierProvider);
  
  return GoRouter(
    initialLocation: '/login',
    redirect: (context, state) {
      final isLoggedIn = authState.value != null;
      if (!isLoggedIn && state.location != '/login') {
        return '/login';
      }
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => LoginPage()),
      GoRoute(path: '/home', builder: (context, state) => HomePage()),
      // ... 其他路由
    ],
  );
});
```

### 响应式设计

使用840dp作为统一断点，支持移动端和桌面端自适应布局。

详见 [开发规范指南 - 响应式设计](../guides/DEVELOPMENT_GUIDE.md#响应式设计)

## 🌟 架构优势

### ✅ 可维护性
- **职责清晰**: 每层都有明确的职责边界
- **模块化**: 按业务领域组织，易于理解和修改
- **标准化**: 统一的代码组织和命名规范

### ✅ 可测试性  
- **依赖注入**: 易于Mock和单元测试
- **分层测试**: 每层都可以独立测试
- **业务逻辑分离**: Domain层纯业务逻辑，无框架依赖

### ✅ 可扩展性
- **插件化**: 新功能模块遵循相同结构
- **配置驱动**: 支持远程配置和功能开关
- **响应式**: 天然支持多端适配

### ✅ 团队协作
- **清晰边界**: 不同开发者可并行开发不同模块
- **一致性**: 统一的架构模式和代码风格
- **易于onboarding**: 新团队成员快速理解项目结构

## 🔄 数据流与操作流详解

### 完整数据流链路
```
┌─────────────────────────────────────────────────────────────┐
│                    👤 用户操作层                              │
│  点击"登录" → 输入账号密码 → 点击确认                           │
└─────────────────────┬───────────────────────────────────────┘
                     │ 用户交互
┌─────────────────────▼───────────────────────────────────────┐
│              📱 Presentation Layer                          │
│                                                            │
│  LoginPage.dart ──────────────┐                            │
│  │ 1. 获取用户输入               │                            │
│  │ 2. 调用Provider方法          │                            │
│  │ 3. 显示加载状态              │                            │
│  │                            │                            │
│  └─→ AuthProvider ────────────┤                            │
│      │ 管理认证状态             │                            │
│      │ 处理UI状态变化          │                            │
│      │ 调用UseCase             │                            │
└─────────────────────┬───────────────────────────────────────┘
                     │ 业务逻辑调用
┌─────────────────────▼───────────────────────────────────────┐
│               💼 Domain Layer                               │
│                                                            │
│  LoginUseCase.execute() ──────┐                            │
│  │ 1. 验证输入参数              │                            │
│  │ 2. 执行业务规则              │                            │
│  │ 3. 调用Repository            │                            │
│  │ 4. 处理业务异常              │                            │
│  │                            │                            │
│  AuthRepository Interface ────┤                            │
│  │ 定义数据访问契约             │                            │
└─────────────────────┬───────────────────────────────────────┘
                     │ 数据访问调用
┌─────────────────────▼───────────────────────────────────────┐
│                📊 Data Layer                               │
│                                                            │
│  AuthRepositoryImpl ──────────┐                            │
│  │ 1. 检查本地缓存              │                            │
│  │ 2. 决定数据源策略            │                            │
│  │ 3. 协调多个DataSource       │                            │
│  │ 4. 统一错误处理              │                            │
│  │                            │                            │
│  ├─→ AuthLocalDataSource ─────┤                            │
│  │   │ 读取本地token            │                            │
│  │   │ 检查是否过期             │                            │
│  │                            │                            │
│  └─→ AuthRemoteDataSource ────┤                            │
│      │ 调用登录API              │                            │
│      │ 获取新token              │                            │
│      │ 保存用户信息             │                            │
└─────────────────────┬───────────────────────────────────────┘
                     │ 基础服务调用
┌─────────────────────▼───────────────────────────────────────┐
│              🏗️ Infrastructure Layer                       │
│                                                            │
│  HttpClient ──────────────────┐                            │
│  │ HTTP请求封装                │                            │
│  │ 拦截器处理                  │                            │
│  │ 错误重试                    │                            │
│  │                            │                            │
│  SecureStorage ───────────────┤                            │
│  │ 安全存储token               │                            │
│  │ 加密用户敏感信息             │                            │
│  │                            │                            │
│  Logger ──────────────────────┤                            │
│  │ 记录操作日志                │                            │
│  │ 错误追踪                    │                            │
└─────────────────────────────────────────────────────────────┘
```

### 跨模块数据共享流程

#### 场景：学生在课程模块中需要获取当前用户信息
```
┌─────────────────┐
│ Assignment      │
│   Module        │
│                 │
│ 需要当前用户信息  │
└─────────────────┘
       │ 依赖注入
       ▼
┌─────────────────┐    共享Repository    ┌─────────────────┐
│ SubmitAssignment│─────────────────→   │  UserRepository │
│    UseCase      │                     │   (Singleton)   │
│                 │                     │                 │
│ inject:         │                     │ • 全局用户状态   │
│ UserRepository  │                     │ • 跨模块访问     │
│                 │                     │ • 统一缓存       │
└─────────────────┘                     └─────────────────┘
                                               │
                                               ▼
                                        ┌─────────────────┐
                                        │   Core/Storage  │
                                        │                 │
                                        │ • SecureStorage │
                                        │ • SharedPrefs   │
                                        │ • 统一数据源     │
                                        └─────────────────┘
```

## 🎯 核心模块分析与建议

### 0. Shared业务数据层 (Priority: 🔥🔥🔥 High)
**当前状态**: ✅ 已完成，提供完整的数据访问实现

**包含的业务实体**:
| 实体 | 状态 | 说明 |
|------|------|------|
| User数据 | ✅ 已完成 | 用户实体、UserRepository接口和实现、UserDataSource |
| Course数据 | ✅ 已完成 | 课程实体、CourseRepository接口和实现、CourseDataSource |
| Class数据 | ✅ 已完成 | 班级实体、ClassRepository接口和实现、ClassDataSource |
| Workspace数据 | ✅ 已完成 | 工作台功能实体、WorkspaceRepository |
| 共享组件 | ✅ 已完成 | UnifiedCourseCard等共享Widget |

**架构特点**:
- 🎯 **完整Clean Architecture**: domain/data/widgets三层完整实现
- 🔄 **多数据源支持**: 支持不同API返回的数据格式
- 🎨 **共享组件**: UnifiedCourseCard等可在多个Feature使用
- 📱 **统一数据访问**: 所有Feature通过Shared获取业务数据

**目录结构**:
```
shared/
├── domain/                  # Domain层
│   ├── entities/           # User, Course, Class实体
│   └── repositories/       # Repository接口
├── data/                   # Data层
│   ├── models/            # DTO模型
│   ├── repositories/      # Repository实现
│   └── datasources/       # Remote/Local数据源
└── widgets/               # 共享UI组件
    └── course/
        └── unified_course_card.dart
```

### 1. 认证模块 (Priority: 🔥🔥🔥 High)
**当前状态**: ✅ 核心功能已完成

| 功能 | 状态 | 优先级 |
|------|------|--------|
| 用户登录 | ✅ 已完成 | 🔥🔥🔥 |
| 密码管理 | ✅ 已完成 | 🔥🔥🔥 |
| 会话管理 | ✅ 已完成 | 🔥🔥🔥 |
| Token 刷新 (401自动刷新) | ✅ 已完成 | 🔥🔥🔥 |
| 首次登录强制修改密码 | ✅ 已完成 | 🔥🔥 |
| 权限验证中间件 | ✅ 已完成 (PermissionService) | 🔥🔥 |
| IM Token 认证 | ✅ 已完成 (可配置切换) | 🔥🔥 |
| 删除账号 | ✅ 已完成 | 🔥 |
| 生物识别登录 | ⏳ 待实现 | 🔥 |
| App 版本更新检测 | ⏳ 待实现 | 🔥 |

### 2. 首页模块 (Priority: 🔥🔥🔥 High)
**当前状态**: ✅ UI层已完成，使用Mock数据

**架构说明**: 仅包含presentation层，数据来自Shared模块

| 功能 | 描述 | 数据来源 |
|------|------|----------|
| 个人信息展示 | 头像、招呼语、基本信息 | Shared的UserRepository |
| 快捷操作入口 | 任务、日程、课程资源 | 本地配置 |
| 课程列表 | 课程卡片展示 | Shared的CourseRepository |
| 通知红点提醒 | 消息计数显示 | Shared的UserRepository |

**技术特点**:
- 📱 仅包含presentation层（pages/widgets/providers）
- 📊 数据通过Shared的Repository获取
- 🎨 使用Shared的UnifiedCourseCard组件
- 🔄 Provider管理UI状态

### 3. IM 即时通讯模块 (Priority: 🔥🔥🔥 High)
**当前状态**: ✅ 核心功能已完成

**架构说明**: 完整的 Clean Architecture 实现，使用 XMPP 协议 (whixp)

| 功能分类 | 功能 | 状态 | 说明 |
|---------|------|------|------|
| **连接管理** | XMPP 连接 | ✅ 已完成 | WebSocket 传输 |
| | 断线重连 | ✅ 已完成 | 指数退避策略 |
| | IM Token 认证 | ✅ 已完成 | 可配置切换密码/Token |
| | Token 自动刷新 | ✅ 已完成 | ImTokenRefreshHandler |
| **消息功能** | 文本消息 | ✅ 已完成 | 单聊/群聊 |
| | 图片消息 | ✅ 已完成 | 上传/下载/预览 |
| | 文件消息 | ✅ 已完成 | 上传/下载 |
| | 音频消息 | ✅ 已完成 | 录制/播放 |
| | 视频消息 | ✅ 已完成 | 预览/播放 |
| | 消息编辑 | ✅ 已完成 | XEP-0308 |
| | 消息撤回 | ✅ 已完成 | XEP-0424 |
| | 消息转发 | ✅ 已完成 | 单条/多条转发 |
| | 已读回执 | ✅ 已完成 | XEP-0333 |
| **会话管理** | 会话列表 | ✅ 已完成 | 本地+API 混合数据源 |
| | 未读计数 | ✅ 已完成 | 实时更新 |
| | 置顶会话 | ✅ 已完成 | Bookmarks 同步 |
| | 免打扰 | ✅ 已完成 | 本地设置 |
| **群组功能** | 群聊消息 | ✅ 已完成 | MUC 协议 |
| | 群成员管理 | ✅ 已完成 | 列表/角色/权限 |
| | 群信息展示 | ✅ 已完成 | 名称/头像/描述 |
| | 群公告 | ⏳ 待实现 | UI 已隐藏 |
| **数据同步** | MAM 历史同步 | ✅ 已完成 | XEP-0313 |
| | Bookmarks 同步 | ✅ 已完成 | XEP-0048 |
| | 用户信息同步 | ✅ 已完成 | ImUserInfoService |
| | 离线消息 | ✅ 已完成 | 自动同步 |
| **推送通知** | 离线推送 | ✅ 已完成 | FCM/APNs |
| | 本地通知 | ✅ 已完成 | 前台/后台 |
| **搜索功能** | 消息搜索 | ✅ 已完成 | 本地全文搜索 |
| | 联系人搜索 | ✅ 已完成 | 本地搜索 |
| | 远程搜索 | ⏳ 待实现 | API 未实现 |

**技术特点**:
- 📦 470+ 文件，完整 Clean Architecture
- 🔌 XMPP 协议 (whixp 库)
- 💾 Drift (SQLite) 本地存储
- 🔄 Event-Driven 状态管理
- 📱 离线优先设计

### 4. 课程管理页面 (Feature模块)
**当前状态**: 页面UI实现中

**架构说明**: 仅包含presentation层，数据来自Shared的CourseRepository

| 功能 | 用户角色 | 数据来源 |
|------|----------|----------|
| 课程列表页 | 学生/教师 | Shared的CourseRepository |
| 课程详情页 | 学生/教师 | Shared的CourseRepository |
| 小节查看 | 学生/教师 | Shared的LessonRepository |
| 课件资源 | 学生/教师 | Shared的ResourceRepository |

**技术特点**:
- 📱 仅包含presentation层
- 📊 复用Shared的Course数据实现
- 🎨 使用Shared的UnifiedCourseCard组件

## 🔧 技术架构详解

### 状态管理策略 - Riverpod
```yaml
当前依赖: riverpod: ^2.6.1 ✅
使用场景: Flutter社区推荐的下一代状态管理

建议结构：
- 全局状态: AppProvider (认证、主题、语言、网络状态)
- 模块状态: 每个功能模块独立的Provider (AuthProvider, AssignmentProvider)
- 页面状态: 页面级别的StateNotifier (处理页面特定逻辑)
- 组件状态: 局部状态使用StatefulWidget (简单UI状态)
- 数据获取: AsyncValue + FutureProvider (处理异步数据和加载状态)
```

### 路由管理策略 - GoRouter
```yaml
当前依赖: go_router: ^14.6.2 ✅
使用场景: Flutter官方推荐的声明式路由

建议结构：
app/router/
├── app_router.dart      # 主路由配置，集成认证状态
├── route_names.dart     # 路由名称常量，类型安全
├── route_guards.dart    # 认证守卫，权限控制
├── nested_routes.dart   # 嵌套路由 (底部Tab + 侧边栏)
└── route_transitions.dart # 自定义页面转场动画

特性：
- 声明式路由定义
- 深度链接支持
- 类型安全的路由参数
- 自动认证重定向
```

### 数据持久化策略
```yaml
当前依赖:
- shared_preferences: ^2.3.4 ✅ (用户偏好设置)
- flutter_secure_storage: ^9.2.2 ✅ (敏感安全数据)
- sqflite: ^2.4.1 ✅ (结构化本地数据)
- cached_network_image: ^3.4.1 ✅ (图片缓存)

数据分层存储：
┌─────────────────┬─────────────────┬─────────────────┐
│   数据类型       │    存储方案      │    使用场景      │
├─────────────────┼─────────────────┼─────────────────┤
│ 用户偏好设置     │ SharedPreferences│ 主题、语言、通知 │
│ 认证令牌/密码    │ SecureStorage   │ JWT、生物识别   │
│ 聊天消息记录     │ SQLite          │ 离线查看、搜索   │
│ 课程/资源缓存    │ SQLite          │ 离线学习支持     │
│ 图片/文件缓存    │ CachedImage     │ 提升加载性能     │
│ 临时UI状态      │ Provider/Memory │ 页面间数据传递   │
└─────────────────┴─────────────────┴─────────────────┘
```

## 📋 开发优先级建议

### 🚀 Phase 1: 核心基础 ✅ 已完成
**目标**: 建立可运行的最小可用产品 (MVP)

| 优先级 | 模块 | 具体任务 | 状态 |
|--------|------|----------|------|
| 🔥🔥🔥 | 认证系统 | 登录页面、会话管理 | ✅ 已完成 |
| 🔥🔥🔥 | 路由导航 | GoRouter配置、认证守卫 | ✅ 已完成 |
| 🔥🔥 | 首页基础 | 个人信息、快捷入口 | ✅ 已完成 |
| 🔥🔥 | 响应式布局 | 移动/桌面端适配 | ✅ 已完成 |

### 🎯 Phase 2: 核心业务 ✅ 已完成
**目标**: 实现主要业务功能

| 优先级 | 模块 | 具体任务 | 状态 |
|--------|------|----------|------|
| 🔥🔥🔥 | 课程模块 | 课程/小节浏览 | ✅ 已完成 |
| 🔥🔥 | 消息系统 | 一对一聊天、群聊 | ✅ 已完成 |
| 🔥🔥 | 日程管理 | 课程表、签到 | ✅ 已完成 |
| 🔥 | 工作台 | 资源管理、文件查看 | ✅ 已完成 |

### 📈 Phase 3: 高级特性 🟡 进行中
**目标**: 提升用户体验

| 优先级 | 模块 | 具体任务 | 状态 |
|--------|------|----------|------|
| 🔥🔥 | 课程互动 | 问答、公告 | ⏳ 部分完成 |
| 🔥🔥 | 实时通信 | WebSocket、推送 | ✅ 已完成 |
| 🔥 | 离线支持 | 本地缓存、同步 | ✅ 已完成 |
| 🔥 | 文件管理 | 上传、下载、预览 | ⏳ 待完善 |

### 🎁 Phase 4: 体验优化 ⏳ 待开始
**目标**: 产品化和性能优化

| 优先级 | 模块 | 具体任务 | 状态 |
|--------|------|----------|------|
| 🔥🔥 | 性能优化 | 代码分割、懒加载 | ⏳ 持续优化 |
| 🔥🔥 | 错误处理 | 友好提示、重试机制 | ✅ 已完成 |
| 🔥 | 测试覆盖 | 单元测试、集成测试 | ⏳ 进行中 |
| 🔥 | 用户体验 | 动画、交互优化 | ⏳ 持续优化 |

这种架构设计确保了项目的长期可维护性和扩展性，为AriseEdx教育平台提供了坚实的技术基础。


