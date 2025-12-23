# HTTP架构设计文档

## 📋 架构概述

基于Dio的HTTP客户端架构，提供统一的网络请求处理、认证管理和错误处理机制。

## 🏗️ 架构设计

### **HTTP层架构图**

```
┌─────────────────────────────────────────────────────────────┐
│                    HTTP Layer Architecture                  │
├─────────────────────────────────────────────────────────────┤
│  Presentation Layer (UI)                                   │
│  ┌─────────────────┐  ┌─────────────────┐                  │
│  │   AuthProvider  │  │  OtherProviders │                  │
│  └─────────────────┘  └─────────────────┘                  │
│           │                    │                          │
│           ▼                    ▼                          │
│  Domain Layer (Business Logic)                            │
│  ┌─────────────────┐  ┌─────────────────┐                  │
│  │   AuthUseCase   │  │  OtherUseCases  │                  │
│  └─────────────────┘  └─────────────────┘                  │
│           │                    │                          │
│           ▼                    ▼                          │
│  Data Layer (Repository Pattern)                          │
│  ┌─────────────────┐  ┌─────────────────┐                  │
│  │ AuthRepository  │  │ OtherRepositories│                  │
│  └─────────────────┘  └─────────────────┘                  │
│           │                    │                          │
│           ▼                    ▼                          │
│  Data Source Layer (HTTP Client)                         │
│  ┌─────────────────────────────────────────────────────┐   │
│  │                HttpClient                          │   │
│  │  ┌─────────────────┐  ┌─────────────────────────┐ │   │
│  │  │SmartAuthIntercept│  │     Dio (HTTP Client)   │ │   │
│  │  │                 │  │                         │ │   │
│  │  │ • Auto Auth     │  │ • Request/Response      │ │   │
│  │  │ • Token Refresh │  │ • Error Handling        │ │   │
│  │  │ • 401 Handling  │  │ • Interceptors          │ │   │
│  │  └─────────────────┘  └─────────────────────────┘ │   │
│  └─────────────────────────────────────────────────────┘   │
│           │                    │                          │
│           ▼                    ▼                          │
│  Infrastructure Layer                                      │
│  ┌─────────────────┐  ┌─────────────────┐                  │
│  │ HttpClientFactory│  │  TokenManager   │                  │
│  │                 │  │                 │                  │
│  │ • Dio Config    │  │ • Token Storage │                  │
│  │ • Interceptors   │  │ • Token Events  │                  │
│  │ • Base Options   │  │ • Lifecycle     │                  │
│  └─────────────────┘  └─────────────────┘                  │
└─────────────────────────────────────────────────────────────┘
```

### **数据流图**

```
┌─────────────────────────────────────────────────────────────┐
│                    HTTP Request Flow                        │
├─────────────────────────────────────────────────────────────┤
│  1. UI Component                                            │
│     │                                                       │
│     ▼                                                       │
│  2. AuthProvider (State Management)                        │
│     │                                                       │
│     ▼                                                       │
│  3. AuthUseCase (Business Logic)                           │
│     │                                                       │
│     ▼                                                       │
│  4. AuthRepository (Repository Pattern)                    │
│     │                                                       │
│     ▼                                                       │
│  5. AuthRemoteDataSource (Data Source)                     │
│     │                                                       │
│     ▼                                                       │
│  6. HttpClient (HTTP Client)                               │
│     │                                                       │
│     ▼                                                       │
│  7. SmartAuthInterceptor (Auto Auth Header)                │
│     │                                                       │
│     ▼                                                       │
│  8. Dio (HTTP Request)                                     │
│     │                                                       │
│     ▼                                                       │
│  9. Server Response                                        │
│     │                                                       │
│     ▼                                                       │
│ 10. Error Handling (401 → Token Expired)                   │
│     │                                                       │
│     ▼                                                       │
│ 11. Response Processing                                    │
│     │                                                       │
│     ▼                                                       │
│ 12. UI Update                                               │
└─────────────────────────────────────────────────────────────┘
```

## 🔧 核心组件分析

### **1. SmartAuthInterceptor (智能认证拦截器)**

**功能职责：**
- 自动为HTTP请求添加`Authorization`头
- 智能处理401未授权错误（自动刷新Token并重试）
- 使用Dio Lock机制处理请求排队
- refreshToken请求遇到401直接登出用户

**设计优势：**
- ✅ 自动化认证处理，减少重复代码
- ✅ 智能Token刷新，用户无感知
- ✅ 并发安全，避免重复刷新
- ✅ 解耦认证逻辑和业务逻辑

**代码示例：**
```dart
class SmartAuthInterceptor extends Interceptor {
  final Ref _ref;
  bool _isRefreshing = false;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    // 使用Dio Lock机制获取Token
    final token = await _ref.read(authProvider.notifier).getCurrentToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) {
      if (_isRefreshTokenRequest(err.requestOptions)) {
        // refreshToken请求遇到401，直接登出
        _ref.read(authProvider.notifier).logout();
        handler.next(err);
      } else {
        // 其他401请求，尝试刷新Token并重试
        _handle401Error(err, handler);
      }
    } else {
      handler.next(err);
    }
  }
}
```

### **2. HttpClient (HTTP客户端)**

**功能职责：**
- 提供简化的HTTP请求接口
- 封装Dio的复杂操作
- 处理响应数据转换

**设计优势：**
- ✅ 简化的API接口
- ✅ 类型安全的响应处理
- ✅ 统一的错误处理

**代码示例：**
```dart
class HttpClient {
  final Dio _dio;

  Future<HttpResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
    CancelToken? cancelToken,
  }) async {
    return _executeRequest<T>(
      () => _dio.get(path, queryParameters: queryParameters, cancelToken: cancelToken),
      fromJson,
    );
  }
}
```

### **3. HttpClientFactory (HTTP客户端工厂)**

**功能职责：**
- 创建和配置Dio实例
- 管理拦截器添加
- 提供环境相关配置

**设计优势：**
- ✅ 集中化配置管理
- ✅ 支持不同环境
- ✅ 单例模式确保一致性

**代码示例：**
```dart
class HttpClientFactory {
  static Dio createDio({
    String? baseUrl,
    bool enableAuth = true,
    bool enableLogging = true,
  }) {
    final dio = Dio();
    
    // 基础配置
    dio.options = BaseOptions(
      baseUrl: baseUrl ?? '',
      connectTimeout: const Duration(seconds: 30),
      // ... 其他配置
    );

    // 添加拦截器
    if (enableAuth) {
      dio.interceptors.add(SmartAuthInterceptor(ref));
    }

    return dio;
  }
}
```

### **4. AuthProvider (认证状态管理器)**

**功能职责：**
- 管理全局认证状态
- 提供Token获取和刷新接口
- 处理登录、登出逻辑
- 被动刷新策略（启动时和401错误时）

**设计优势：**
- ✅ Riverpod状态管理，响应式
- ✅ 统一的认证状态来源
- ✅ 与SmartAuthInterceptor协同工作

**代码示例：**
```dart
class AuthProvider extends StateNotifier<AuthState> {
  final Ref _ref;

  AuthProvider(this._ref) : super(const AuthState(status: AuthStatus.loading));

  Future<String?> getCurrentToken() async {
    if (state.isAuthenticated && state.token != null) {
      return state.token;
    }
    return null;
  }

  Future<void> handle401RefreshToken() async {
    // 401错误时被动刷新Token
    if (state.refreshToken == null) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }

    try {
      final newSession = await _refreshToken(state.refreshToken!);
      state = state.copyWith(
        token: newSession.token,
        refreshToken: newSession.refreshToken,
      );
    } catch (e) {
      // 刷新失败，改为未登录态
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }
}
```

## 📊 设计优势

### **1. 智能认证处理**
- SmartAuthInterceptor自动添加认证头
- 401错误时自动刷新Token并重试
- 并发安全，避免重复刷新
- 避免手动传递token的重复代码

### **2. 被动刷新策略**
- 只在启动时和401错误时刷新Token
- 避免不必要的网络请求
- 用户无感知的Token维护

### **3. 清晰的依赖注入**
- `HttpClientFactory`专门负责HTTP配置
- `AuthProvider`管理全局认证状态
- 职责分离，便于维护
- 支持不同环境的配置

### **4. 完善的测试覆盖**
- 独立的测试目录结构
- 完整的测试工具和辅助类
- 支持单元测试和集成测试

## 🚀 性能优化

### **1. 单例模式**
- `HttpClientFactory`使用单例模式，避免重复创建Dio实例
- `AuthProvider`全局单例，统一认证状态

### **2. 拦截器优化**
- SmartAuthInterceptor智能处理401错误
- 并发安全，避免重复刷新Token
- 日志拦截器可配置开启/关闭

### **3. 被动刷新优化**
- 不使用定时器，节省系统资源
- 只在必要时刷新Token
- 统一的错误映射，减少重复代码

## 🔍 测试策略

### **测试覆盖范围**
- ✅ SmartAuthInterceptor功能测试
- ✅ HTTP客户端基本功能测试
- ✅ 401错误处理和Token刷新测试
- ✅ 并发请求安全性测试
- ✅ AuthProvider状态管理测试

### **测试工具**
- `TestHelper`: 提供测试用的HTTP客户端
- `MockData`: 生成测试数据
- `TestRunner`: 自动化测试运行

## 📈 改进建议

### **1. 短期优化**
- [ ] 添加请求重试机制
- [ ] 实现请求缓存策略
- [ ] 优化错误日志记录

### **2. 中期优化**
- [ ] 添加请求/响应压缩
- [ ] 实现请求队列管理
- [ ] 添加性能监控

### **3. 长期优化**
- [ ] 支持GraphQL
- [ ] 实现离线缓存
- [ ] 添加请求分析工具

## 🎯 总结

### **架构特点**

✅ **设计合理** - 当前HTTP架构具有以下优势：

1. **架构清晰**: 职责分离明确，各组件功能单一
2. **代码简洁**: 减少重复代码，提高开发效率
3. **错误处理**: 统一的错误处理机制，提高系统稳定性
4. **测试完善**: 完整的测试体系，保证代码质量
5. **可维护性**: 模块化设计，便于后续维护和扩展

### **核心特性**

1. **智能认证处理**: SmartAuthInterceptor自动添加认证头和处理401错误
2. **被动刷新策略**: 只在启动时和401错误时刷新Token，节省资源
3. **并发安全**: 避免重复刷新Token，队列管理等待请求
4. **依赖注入优化**: 使用工厂模式集中管理HTTP客户端配置
5. **测试结构完善**: 规范的测试目录结构
6. **错误处理统一**: 统一的错误处理和认证管理

### **技术优势**

- ✅ 简化的HTTP请求接口
- ✅ 智能的认证处理（自动刷新Token）
- ✅ 被动刷新策略（节省资源）
- ✅ 统一的错误处理机制
- ✅ 完整的测试覆盖
