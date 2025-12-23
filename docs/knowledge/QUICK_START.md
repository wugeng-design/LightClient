# 快速开始指南

> 📖 本文档帮助新开发者快速上手AriseEdx项目。

## 📋 目录

1. [环境准备](#环境准备)
2. [项目结构](#项目结构)
3. [首次运行](#首次运行)
4. [添加新Feature](#添加新feature)
5. [添加Shared数据](#添加shared数据)
6. [常见问题](#常见问题)

---

## 💻 环境准备

### 必需工具

详细技术栈信息请参考 [技术栈文档](./TECH_STACK.md)

- **Flutter**: 3.30.0+ (master channel)
- **IDE**: VS Code 或 Android Studio
- **Git**: 最新版本

### 安装步骤

```bash
# 1. 克隆项目
git clone <repository-url>
cd ariseEdx

# 2. 安装依赖
flutter pub get

# 3. 生成代码（如果需要）
flutter pub run build_runner build --delete-conflicting-outputs

# 4. 检查环境
flutter doctor
```

### 平台要求

- **Android**: minSdk 30 (Android 11+)
- **iOS**: 13.0+

---

## 📁 项目结构

```
arise_edx/lib/
├── core/               # 核心功能（HTTP、Utils）
│   ├── http/          # 网络层（Dio配置、拦截器）
│   └── utils/         # 工具类
│
├── shared/            # 共享业务数据（完整Clean Architecture）
│   ├── domain/        # 业务实体、Repository接口
│   ├── data/          # 数据实现、DTO、DataSource
│   └── widgets/       # 共享UI组件
│
├── features/          # 功能模块（仅Presentation层）
│   ├── auth/          # 认证（完整Clean Architecture）
│   ├── home/          # 首页（仅UI）
│   ├── schedule/      # 日程（仅UI）
│   └── workspace/     # 工作区（仅UI）
│
└── app/               # 应用入口
    ├── router/        # 路由配置
    └── theme/         # 主题配置
```

### 核心设计理念

1. **Shared模块** = 业务数据中心，完整三层架构
2. **Feature模块** = UI展示层，只有presentation
3. **Auth模块** = 独立认证系统，完整三层架构

---

## 🚀 首次运行

### 1. 配置API地址

编辑 `arise_edx/lib/core/http/dio_client.dart`:

```dart
static const String baseUrl = 'https://your-api.com';
```

### 2. 运行应用

```bash
# Android
flutter run -d android

# iOS
flutter run -d ios

# Web
flutter run -d chrome
```

### 3. 登录测试

使用测试账号或参考API文档创建账号。

---

## ➕ 添加新Feature

### 步骤

#### 1. 确认数据层

检查Shared模块是否已有所需数据：

```bash
# 检查实体
ls arise_edx/lib/shared/domain/entities/

# 检查Repository
ls arise_edx/lib/shared/data/repositories/
```

如果没有，先在Shared中实现（参考下一节）。

#### 2. 创建Feature目录

```bash
mkdir -p arise_edx/lib/features/my_feature/presentation/{pages,widgets,providers}
```

#### 3. 创建Provider

`my_feature_provider.dart`:

```dart
import 'package:riverpod/riverpod.dart';
import '../../../shared/shared.dart';

// 数据Provider - 从Shared获取
final myFeatureDataProvider = FutureProvider<Data>((ref) async {
  final repository = ref.watch(dataRepositoryProvider);
  return await repository.getData();
});

// 状态Provider
final myFeatureStateProvider = StateProvider<MyFeatureState>((ref) {
  return MyFeatureState.initial();
});
```

#### 4. 创建页面

`my_feature_page.dart`:

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MyFeaturePage extends ConsumerWidget {
  const MyFeaturePage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(myFeatureDataProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Feature')),
      body: dataAsync.when(
        data: (data) => _buildContent(data),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(child: Text('错误: $error')),
      ),
    );
  }

  Widget _buildContent(Data data) {
    // 实现UI
  }
}
```

#### 5. 添加路由

在 `app/router/app_router.dart` 中添加路由配置。

### 详细指南

参考 [Feature开发模板](./implementations/FEATURE_TEMPLATE.md)

---

## 📊 添加Shared数据

### 何时添加到Shared？

当数据会被**多个Feature**使用时，应该添加到Shared模块。

### 步骤

#### 1. 创建Entity

`shared/domain/entities/my_data.dart`:

```dart
class MyData {
  final String id;
  final String name;
  final DateTime createdAt;

  const MyData({
    required this.id,
    required this.name,
    required this.createdAt,
  });
}
```

#### 2. 创建Repository接口

`shared/domain/repositories/my_data_repository.dart`:

```dart
abstract class MyDataRepository {
  Future<MyData> getMyData(String id);
  Future<List<MyData>> getAllMyData();
}
```

#### 3. 创建DTO模型

`shared/data/models/my_data_model.dart`:

```dart
import '../../domain/entities/my_data.dart';

class MyDataModel {
  final String id;
  final String name;
  final DateTime createdAt;

  MyDataModel({
    required this.id,
    required this.name,
    required this.createdAt,
  });

  factory MyDataModel.fromJson(Map<String, dynamic> json) {
    return MyDataModel(
      id: json['id'],
      name: json['name'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }

  MyData toEntity() {
    return MyData(
      id: id,
      name: name,
      createdAt: createdAt,
    );
  }
}
```

#### 4. 实现DataSource

`shared/data/datasources/my_data_remote_datasource.dart`:

```dart
import 'package:dio/dio.dart';
import '../models/my_data_model.dart';

class MyDataRemoteDataSource {
  final Dio dio;

  MyDataRemoteDataSource(this.dio);

  Future<MyDataModel> getMyData(String id) async {
    final response = await dio.get('/api/v1/my-data/$id');
    return MyDataModel.fromJson(response.data['data']);
  }

  Future<List<MyDataModel>> getAllMyData() async {
    final response = await dio.get('/api/v1/my-data');
    final List<dynamic> data = response.data['data'];
    return data.map((json) => MyDataModel.fromJson(json)).toList();
  }
}
```

#### 5. 实现Repository

`shared/data/repositories/my_data_repository_impl.dart`:

```dart
import '../../domain/entities/my_data.dart';
import '../../domain/repositories/my_data_repository.dart';
import '../datasources/my_data_remote_datasource.dart';

class MyDataRepositoryImpl implements MyDataRepository {
  final MyDataRemoteDataSource remoteDataSource;

  MyDataRepositoryImpl(this.remoteDataSource);

  @override
  Future<MyData> getMyData(String id) async {
    final model = await remoteDataSource.getMyData(id);
    return model.toEntity();
  }

  @override
  Future<List<MyData>> getAllMyData() async {
    final models = await remoteDataSource.getAllMyData();
    return models.map((model) => model.toEntity()).toList();
  }
}
```

#### 6. 注册Provider

`shared/providers/my_data_provider.dart`:

```dart
import 'package:riverpod/riverpod.dart';
import '../domain/repositories/my_data_repository.dart';
import '../data/repositories/my_data_repository_impl.dart';
import '../data/datasources/my_data_remote_datasource.dart';

final myDataDataSourceProvider = Provider<MyDataRemoteDataSource>((ref) {
  final dio = ref.watch(dioProvider);
  return MyDataRemoteDataSource(dio);
});

final myDataRepositoryProvider = Provider<MyDataRepository>((ref) {
  final dataSource = ref.watch(myDataDataSourceProvider);
  return MyDataRepositoryImpl(dataSource);
});
```

---

## ❓ 常见问题

### Q: Feature应该包含什么？

**A**: 只包含presentation层（pages/widgets/providers），不实现domain和data层。

### Q: 数据应该放在哪里？

**A**: 如果数据会被多个Feature使用，放在Shared模块；如果只在一个Feature使用且不涉及业务逻辑，可以考虑Feature内部状态。

### Q: 如何获取数据？

**A**: Feature通过Riverpod的Provider从Shared的Repository获取数据：

```dart
final myDataProvider = FutureProvider<MyData>((ref) async {
  final repository = ref.watch(myDataRepositoryProvider);
  return await repository.getMyData('id');
});
```

### Q: 响应式设计如何处理？

**A**: 使用LayoutBuilder和840dp断点。

详见 [开发规范指南 - 响应式设计](./guides/DEVELOPMENT_GUIDE.md#响应式设计)

### Q: 如何调试网络请求？

**A**:
1. 启用PrettyDioLogger（已配置）
2. 检查Console输出
3. 使用Charles/Proxyman抓包

### Q: Token刷新是如何工作的？

**A**: 被动刷新策略：
- 应用启动时检查Token是否过期，过期则刷新
- API请求返回401时自动刷新并重试
- 不使用定时器

详见 [认证系统完整指南](./architecture/AUTH_GUIDE.md)

### Q: 如何添加新的API端点？

**A**:
1. 在对应的DataSource中添加方法
2. 更新Repository接口和实现
3. Feature通过Provider使用

参考 [移动端API接口文档](./api/移动端API接口.md)

### Q: 运行时出现build_runner错误？

**A**:
```bash
flutter pub run build_runner clean
flutter pub run build_runner build --delete-conflicting-outputs
```

### Q: 如何运行测试？

**A**:
```bash
# 运行所有测试
flutter test

# 运行特定测试
flutter test test/features/auth/auth_provider_test.dart
```

---

## 📚 相关文档

- [系统架构](./architecture/ARCHITECTURE.md)
- [Feature开发模板](./implementations/FEATURE_TEMPLATE.md)
- [开发规范](./guides/DEVELOPMENT_GUIDE.md)
- [认证系统指南](./architecture/AUTH_GUIDE.md)
- [移动端API接口文档](./api/移动端API接口.md)

---

## 🎯 下一步

1. **阅读架构文档** - 理解项目整体设计
2. **运行示例** - 熟悉Home/Schedule等Feature
3. **实现第一个Feature** - 按照模板添加新功能
4. **参与代码审查** - 学习最佳实践

---

**最后更新**: 2025-01-29
**版本**: v1.0
**维护团队**: AriseEdx开发组
