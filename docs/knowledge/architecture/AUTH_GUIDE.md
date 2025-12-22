# 认证系统完整指南

> 📖 本文档整合了AriseEdx项目认证系统的架构设计、Token管理、实现规格和最佳实践。

## 📋 目录

1. [系统架构](#系统架构)
2. [核心组件](#核心组件)
3. [Token管理](#token管理)
4. [存储和安全](#存储和安全)
5. [错误处理](#错误处理)
6. [开发指南](#开发指南)

---

## 🏗️ 系统架构

### 核心设计原则

1. **快速启动** - 应用启动时只读取本地缓存，不涉及网络请求
2. **被动刷新** - 只在启动时和401错误时刷新Token
3. **状态与操作分离** - 启动时检查状态，使用时执行业务逻辑
4. **用户体验优先** - 立即显示UI，提供加载反馈

### 架构图

```
┌─────────────────────────────────────────────────────────────────┐
│                    应用启动流程 (Fast Startup)                  │
├─────────────────────────────────────────────────────────────────┤
│  main() → SystemInitializer → SplashScreen → AuthProvider      │
│     ↓           ↓              ↓              ↓                │
│   < 100ms    < 200ms       < 50ms       < 100ms                │
└─────────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────────┐
│                   认证系统架构 (Clean Architecture)             │
├─────────────────────────────────────────────────────────────────┤
│  Presentation Layer (UI)                                        │
│  ├── AuthProvider (Riverpod State Management)                  │
│  ├── LoginPage, SplashScreen                                   │
│  └── AuthWidgets                                               │
│                                                                 │
│  Domain Layer (Business Logic)                                  │
│  ├── AuthRepository (Interface)                                │
│  ├── AuthUseCase (Login, Logout, RefreshToken)                │
│  └── User Entity                                               │
│                                                                 │
│  Data Layer (Implementation)                                    │
│  ├── AuthRepositoryImpl                                        │
│  ├── TokenStorage (Secure Storage)                            │
│  └── AuthRemoteDataSource (API)                               │
└─────────────────────────────────────────────────────────────────┘
```

---

## 🔧 核心组件

### 1. 认证状态管理

#### AuthState

```dart
class AuthState {
  final AuthStatus status;
  final String? token;
  final String? refreshToken;
  final DateTime? expiresAt;
  final User? user;
  final String? error;

  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isTokenExpired => expiresAt == null || DateTime.now().isAfter(expiresAt!);
}
```

#### AuthStatus 枚举

```dart
enum AuthStatus {
  unauthenticated,  // 未认证
  authenticated,    // 已认证
  loading,          // 加载中
}
```

### 2. HTTP 认证处理

#### SmartAuthInterceptor

**功能职责**：
- 自动为HTTP请求添加`Authorization`头
- 智能处理401错误（被动刷新Token）
- 使用Dio Lock机制处理请求排队
- refreshToken请求遇到401直接登出用户

**关键特性**：
- ✅ 阻塞式获取Token（等待刷新完成）
- ✅ 并发安全，避免重复刷新
- ✅ 队列管理等待中的请求

#### AuthProvider (StateNotifier)

**功能职责**：
- 管理全局认证状态
- 提供Token获取和刷新接口
- 处理登录、登出逻辑

**关键特性**：
- ✅ **被动刷新策略**（只在启动时和401错误时刷新Token）
- ✅ 启动时检查Token是否过期，过期则刷新
- ✅ 应用从后台恢复时检查Token状态
- ✅ 使用RefreshTokenUseCase处理业务逻辑
- ✅ **不使用定时器**，等待401错误时被动刷新

#### RefreshTokenUseCase

**功能职责**：
- 封装Token刷新业务逻辑
- 验证RefreshToken有效性
- 协调Repository进行数据操作
- Clean Architecture Domain层

---

## 🔄 Token管理

### 被动刷新策略

**核心原则**：不主动检查Token状态，只在必要时（启动时和401错误时）才刷新，让用户的实际使用行为来触发Token刷新。

#### 刷新触发条件

| 场景 | 触发条件 | 处理方式 |
|------|----------|----------|
| **应用启动** | splash页检查Token是否过期 | 过期则刷新，未过期等待401 |
| **401错误** | 任何API请求返回401 | 自动刷新Token并重试请求 |
| **前台恢复** | 应用从后台恢复前台 | 检查是否过期，过期则刷新 |

#### 不主动检查的场景

- ❌ **网络断开重连** - 等待用户发起请求时遇到401再刷新
- ❌ **长时间后台** - 等待用户发起请求时遇到401再刷新
- ❌ **Token即将过期** - 等待实际过期时遇到401再刷新

### 生命周期感知管理

#### 应用生命周期监听

```dart
@override
void didChangeAppLifecycleState(AppLifecycleState state) {
  switch (state) {
    case AppLifecycleState.resumed:
      _handleAppResumed();    // 前台恢复处理
    case AppLifecycleState.paused:
      _handleAppPaused();     // 后台暂停处理
  }
}
```

#### 前台恢复检查

```dart
Future<void> _checkTokenOnAppResume() async {
  if (state.isTokenExpired) {
    await _refreshToken(); // 过期则刷新
  } else {
    // Token状态良好，等待401错误时被动刷新
  }
}
```

### 完整场景覆盖

#### 1. 启动阶段 🚀

```
应用启动 → splash页检查Token → 过期则刷新 → 等待401错误时被动刷新
```

#### 2. 正常使用 📱

```
用户使用应用 → API请求 → 401错误时自动刷新 → 重试请求
```

#### 3. 前后台切换 📱

```
应用从后台恢复前台 → 检查Token是否过期 → 过期则刷新
```

#### 4. 用户登出/登录 🔐

```
登出 → 清除状态 → 清理资源
登录 → 获取新Token → 等待401错误时被动刷新
```

### Token刷新失败场景

| 场景 | 失败处理 | 用户影响 | 后续行为 |
|------|----------|----------|----------|
| **启动时刷新失败** | 改为未登录态 | 需要重新登录 | 所有请求失败 |
| **401触发刷新失败** | 改为未登录态 | 需要重新登录 | 所有请求失败 |
| **refreshToken请求401** | 直接登出 | 立即登出 | 清理所有状态 |

---

## 🔐 存储和安全

### 存储模型

#### SecureStorage (flutter_secure_storage)

敏感数据加密存储：

| Key | 说明 | 类型 |
|-----|------|------|
| `auth_token` | 访问令牌 | String |
| `auth_refresh_token` | 刷新令牌 | String |
| `auth_expires_at` | 过期时间 | DateTime (ISO 8601) |
| `auth_created_at` | 创建时间 | DateTime (ISO 8601) |

#### SharedPreferences (用户缓存)

非敏感用户信息：

| Key | 说明 | 类型 |
|-----|------|------|
| `user_info` | 用户信息 | JSON String |
| `user_info_updated_at` | 更新时间 | DateTime |
| `user_info_version` | 版本号 | Int |

### 安全特性

- ✅ 敏感数据使用flutter_secure_storage加密存储
- ✅ 令牌自动过期检查
- ✅ 安全的Token刷新机制
- ✅ 用户信息缓存和同步
- ✅ Token不在URL中传递
- ✅ 使用HTTPS传输

---

## 🚨 错误处理

### 401错误处理流程

```
1. 检测到401错误
     ↓
2. SmartAuthInterceptor拦截
     ↓
3. 检查是否为refreshToken请求
     ├─ 是 → 直接登出用户
     └─ 否 → 继续
          ↓
4. 检查是否正在刷新
     ├─ 是 → 加入等待队列
     └─ 否 → 开始刷新
          ↓
5. 调用AuthProvider.handle401RefreshToken()
     ↓
6. 刷新成功 → 重试原请求
   刷新失败 → 改为未登录态
```

### 错误分类

| HTTP状态码 | 错误类型 | 处理方式 |
|-----------|---------|----------|
| 401 | Token过期 | 自动刷新Token并重试 |
| 403 | 权限不足 | 显示访问拒绝 |
| 429 | 频率限制 | 等待后重试 |
| 5xx | 服务器错误 | 显示服务器错误 |
| 网络错误 | 连接失败 | 显示网络错误提示 |

### 用户反馈

- 使用统一的错误显示机制
- 支持错误、警告、信息、成功等类型
- 自动化的错误分类和用户提示

---

## 📱 用户界面

### 认证流程

1. **启动画面** - 检查本地认证状态
2. **登录页面** - 用户输入凭据
3. **主界面** - 认证成功后的应用界面
4. **错误处理** - 统一的错误显示机制

### 状态管理

- 使用Riverpod进行状态管理
- 响应式UI更新
- 全局认证状态同步

---

## 🧪 测试策略

### 单元测试

- ✅ AuthRepository测试
- ✅ TokenStorage测试
- ✅ SmartAuthInterceptor测试
- ✅ RefreshTokenUseCase测试

### 集成测试

- ✅ 完整认证流程测试
- ✅ Token刷新机制测试
- ✅ 401错误处理测试
- ✅ 并发请求安全性测试
- ✅ 性能测试

---

## 🔧 开发指南

### 添加新的认证功能

1. 在Domain层定义接口（`domain/repositories/`）
2. 在Domain层定义UseCase（`domain/usecases/`）
3. 在Data层实现具体逻辑（`data/repositories/`）
4. 在Presentation层添加UI（`presentation/pages/`）
5. 更新AuthProvider状态管理

### 调试认证问题

#### 检查清单

1. **检查Token存储状态**
   ```dart
   import 'package:arise_edx/core/logging/logger.dart';
   
   final token = await secureStorage.read(key: 'auth_token');
   Logger.debug('Token: $token');  // 注意：生产环境应避免记录敏感信息
   ```

2. **查看HTTP拦截器日志**
   - 启用PrettyDioLogger
   - 检查Authorization头是否正确添加

3. **验证刷新机制**
   - 检查refreshToken是否有效
   - 查看刷新成功/失败日志

4. **检查错误处理流程**
   - 确认401错误被正确拦截
   - 验证刷新后请求是否重试

### 常见问题

#### Q: Token刷新后请求仍然401？
A: 检查SmartAuthInterceptor是否正确更新了请求头的Token

#### Q: 多个401请求导致重复刷新？
A: SmartAuthInterceptor有并发保护，检查_isRefreshing标志

#### Q: 应用启动慢？
A: 确认启动时只读取本地缓存，没有网络请求

---

## 🎯 最佳实践

### DO ✅

- ✅ 使用SecureStorage存储敏感Token
- ✅ 实现被动刷新策略
- ✅ 处理并发刷新场景
- ✅ 提供清晰的用户反馈
- ✅ 记录详细的调试日志

### DON'T ❌

- ❌ 在URL中传递Token
- ❌ 使用定时器主动刷新Token
- ❌ 在客户端加密密码后传输
- ❌ 忽略Token过期检查
- ❌ 强制登出而不给用户提示

---

## 📚 相关文档

- [HTTP架构文档](./HTTP_ARCHITECTURE.md)
- [系统架构总览](./ARCHITECTURE.md)
- [移动端API接口文档](../api/移动端API接口.md)

---

**最后更新**: 2025-01-29
**版本**: v3.0 (合并AUTH_SYSTEM + TOKEN_MANAGEMENT)
**维护者**: AriseEdx Team
