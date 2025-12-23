# 测试目录结构

## 📁 目录组织

```
test/
├── core/
│   └── http/
│       ├── auth_interceptor_test.dart    # 认证拦截器测试
│       ├── http_client_test.dart         # HTTP客户端测试
│       └── test_helper.dart              # 测试辅助工具
├── features/
│   ├── auth/
│   │   └── data/
│   │       └── datasources/
│   │           └── auth_remote_datasource_test.dart
│   ├── courses/
│   └── users/
├── shared/
│   └── providers/
│       └── shared_providers_test.dart
├── run_tests.sh                          # 测试运行脚本
└── README.md                             # 测试说明文档
```

## 🧪 测试分类

### **单元测试 (Unit Tests)**
- **位置**: `test/core/`, `test/features/`
- **目的**: 测试单个组件或类的功能
- **示例**: `auth_interceptor_test.dart`

### **集成测试 (Integration Tests)**
- **位置**: `test/integration/`
- **目的**: 测试多个组件之间的协作
- **示例**: 认证流程测试

### **Widget测试 (Widget Tests)**
- **位置**: `test/widget/`
- **目的**: 测试UI组件的渲染和交互
- **示例**: 登录页面测试

## 🔧 测试工具

### **TestHelper**
```dart
// 创建测试用的HTTP客户端
final httpClient = TestHelper.createTestHttpClient();

// 创建带认证的测试客户端
final authHttpClient = TestHelper.createAuthenticatedTestHttpClient(
  token: 'test_token_123',
);

// 清理测试环境
TestHelper.cleanup();
```

### **模拟数据生成**
```dart
// 生成测试用户数据
final userData = TestHelper.generateTestUserData();

// 生成测试token
final token = TestHelper.generateTestToken();

// 生成登录响应数据
final loginResponse = TestHelper.generateTestLoginResponse();
```

## 🚀 运行测试

### **运行所有测试**
```bash
flutter test
```

### **运行特定测试**
```bash
# 运行认证拦截器测试
flutter test test/core/http/auth_interceptor_test.dart

# 运行HTTP客户端测试
flutter test test/core/http/http_client_test.dart
```

### **运行测试并生成覆盖率报告**
```bash
flutter test --coverage
```

### **使用测试脚本**
```bash
# 运行测试脚本
./test/run_tests.sh
```

## 📊 测试覆盖率

### **目标覆盖率**
- **整体覆盖率**: ≥ 80%
- **核心模块覆盖率**: ≥ 90%
- **认证模块覆盖率**: ≥ 95%

### **覆盖率报告**
```bash
# 生成覆盖率报告
flutter test --coverage

# 查看覆盖率报告
genhtml coverage/lcov.info -o coverage/html
open coverage/html/index.html
```

## 🎯 测试最佳实践

### **1. 测试命名**
```dart
// ✅ 好的测试命名
test('应该在没有token时不添加Authorization header', () async {
  // 测试逻辑
});

// ❌ 不好的测试命名
test('test1', () async {
  // 测试逻辑
});
```

### **2. 测试结构**
```dart
void main() {
  group('AuthInterceptor Tests', () {
    late AuthInterceptor authInterceptor;
    
    setUp(() {
      // 测试前准备
      authInterceptor = AuthInterceptor();
    });
    
    tearDown(() {
      // 测试后清理
      TestHelper.cleanup();
    });
    
    test('应该正确添加认证头', () async {
      // 测试逻辑
    });
  });
}
```

### **3. 测试数据**
```dart
// ✅ 使用TestHelper生成测试数据
final testToken = TestHelper.generateTestToken();
final testUser = TestHelper.generateTestUserData();

// ❌ 硬编码测试数据
final testToken = 'hardcoded_token';
```

### **4. 模拟和存根**
```dart
// ✅ 使用Dio拦截器模拟HTTP响应
dio.interceptors.add(
  InterceptorsWrapper(
    onRequest: (options, handler) {
      final response = TestHelper.createMockResponse(
        requestOptions: options,
        statusCode: 200,
        data: {'message': 'success'},
      );
      handler.resolve(response);
    },
  ),
);
```

## 🔍 测试调试

### **调试单个测试**
```bash
# 运行特定测试并显示详细输出
flutter test test/core/http/auth_interceptor_test.dart --verbose
```

### **调试测试失败**
```dart
// 在测试中添加调试信息
test('应该正确处理认证', () async {
  print('🔍 调试信息: 开始测试认证');
  
  // 测试逻辑
  
  print('🔍 调试信息: 认证测试完成');
});
```

## 📝 测试文档

### **测试用例文档**
每个测试文件都应该包含：
1. **功能描述**: 测试的目的和范围
2. **测试场景**: 覆盖的测试场景
3. **预期结果**: 每个测试的预期结果
4. **依赖关系**: 测试的依赖和前置条件

### **测试报告**
- **测试结果**: 通过/失败的测试数量
- **覆盖率报告**: 代码覆盖率统计
- **性能指标**: 测试执行时间
- **质量指标**: 测试质量评估

## 🚨 注意事项

1. **测试隔离**: 每个测试应该独立运行，不依赖其他测试
2. **数据清理**: 测试后要清理测试数据，避免影响其他测试
3. **模拟数据**: 使用模拟数据，避免使用真实数据
4. **异步测试**: 正确处理异步操作，使用`await`等待结果
5. **错误处理**: 测试异常情况，确保错误处理正确

## 📚 相关资源

- [Flutter Testing Guide](https://docs.flutter.dev/testing)
- [Dart Testing Guide](https://dart.dev/guides/testing)
- [Mockito Documentation](https://pub.dev/packages/mockito)
- [Test Coverage Guide](https://docs.flutter.dev/testing#code-coverage)
