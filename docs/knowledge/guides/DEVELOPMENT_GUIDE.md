# 开发规范指南

> 📖 本文档整合了响应式设计、命名规范、Provider标准等开发规范。

## 📋 目录

1. [响应式设计](#响应式设计)
2. [命名规范](#命名规范)
3. [Provider命名标准](#provider命名标准)
4. [代码风格](#代码风格)
5. [Git工作流](#git工作流)

---

## 📱 响应式设计

### 断点策略

使用 **840dp** 作为统一断点：

| 设备类型 | 宽度范围 | 布局模式 |
|---------|---------|---------|
| 手机 | < 840dp | 移动端布局（Tab导航） |
| 平板/桌面 | ≥ 840dp | 桌面端布局（侧边栏导航） |

### 响应式工具类

```dart
class ResponsiveHelper {
  static bool isTabletMode(BuildContext context) {
    return MediaQuery.of(context).size.width >= 840;
  }
  
  static Widget adaptiveLayout({
    required Widget mobile,
    required Widget tablet,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 840) {
          return tablet;
        }
        return mobile;
      },
    );
  }
}
```

### 响应式实践

#### ✅ 推荐做法

```dart
// 使用LayoutBuilder
LayoutBuilder(
  builder: (context, constraints) {
    if (constraints.maxWidth >= 840) {
      return DesktopLayout();
    }
    return MobileLayout();
  },
)

// 使用responsive_framework
ResponsiveRowColumn(
  rowColumn: context.isDesktop,
  children: [...],
)
```

#### ❌ 不推荐做法

```dart
// 硬编码宽度
Container(width: 400, ...)

// 多个断点混乱
if (width < 600) ... // 不统一
else if (width < 900) ...
```

---

## 🏷️ 命名规范

### 文件命名

- **小写 + 下划线**: `user_profile.dart`, `auth_provider.dart`
- **清晰描述**: 文件名应反映其内容

### 类命名

- **大驼峰**: `UserProfile`, `AuthProvider`
- **明确用途**: `UserRepository`, `CourseCard`

### 变量命名

- **小驼峰**: `userName`, `isLoading`
- **布尔值**: 使用 `is`, `has`, `can` 前缀

```dart
// ✅ 好的命名
bool isAuthenticated;
bool hasPermission;
bool canEdit;

// ❌ 不好的命名
bool authenticated;
bool permission;
bool edit;
```

### 常量命名

- **大写 + 下划线**: `MAX_RETRY_COUNT`, `DEFAULT_TIMEOUT`

```dart
const int MAX_RETRY_COUNT = 3;
const Duration DEFAULT_TIMEOUT = Duration(seconds: 30);
```

### 私有成员

- **下划线前缀**: `_privateMethod()`, `_privateField`

---

## 🎯 Provider命名标准

### Provider类型命名

| Provider类型 | 命名格式 | 示例 |
|-------------|---------|------|
| **Provider** | `xxxProvider` | `userRepositoryProvider` |
| **StateNotifierProvider** | `xxxProvider` | `authProvider` |
| **FutureProvider** | `xxxProvider` | `homeUserProvider` |
| **StreamProvider** | `xxxStreamProvider` | `messagesStreamProvider` |

### 实例

```dart
// Repository Provider
final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepositoryImpl(...);
});

// State Provider
final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref);
});

// Future Provider
final homeUserProvider = FutureProvider<User>((ref) async {
  final repository = ref.watch(userRepositoryProvider);
  return await repository.getCurrentUser();
});
```

### Provider组织

```dart
// 按功能分组
// ============================================================================
// Authentication Providers
// ============================================================================

final authProvider = ...
final authStateProvider = ...

// ============================================================================
// User Data Providers
// ============================================================================

final userRepositoryProvider = ...
final currentUserProvider = ...
```

---

## 💅 代码风格

### 导入顺序

```dart
// 1. Dart核心库
import 'dart:async';
import 'dart:io';

// 2. Flutter框架
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// 3. 第三方包
import 'package:riverpod/riverpod.dart';
import 'package:go_router/go_router.dart';

// 4. 项目内部导入
import 'package:arise_edx/core/core.dart';
import 'package:arise_edx/shared/shared.dart';
```

### 代码组织

```dart
class MyWidget extends StatelessWidget {
  // 1. 常量
  static const double _padding = 16.0;
  
  // 2. 字段
  final String title;
  final VoidCallback? onTap;
  
  // 3. 构造函数
  const MyWidget({
    Key? key,
    required this.title,
    this.onTap,
  }) : super(key: key);
  
  // 4. 生命周期方法
  @override
  Widget build(BuildContext context) {
    return _buildContent(context);
  }
  
  // 5. 私有方法
  Widget _buildContent(BuildContext context) {
    ...
  }
}
```

### 注释规范

```dart
/// 用户仓库接口
///
/// 提供用户数据的CRUD操作。
/// 使用示例：
/// ```dart
/// final user = await userRepository.getCurrentUser();
/// ```
abstract class UserRepository {
  /// 获取当前登录用户
  ///
  /// 如果未登录则抛出[UnauthorizedException]
  Future<User> getCurrentUser();
}
```

---

## 🌳 Git工作流

### 分支策略

- **main**: 生产环境分支
- **develop**: 开发分支
- **feature/xxx**: 功能分支
- **fix/xxx**: Bug修复分支

### 提交信息规范

```
<type>(<scope>): <subject>

<body>

<footer>
```

**Type类型**:
- `feat`: 新功能
- `fix`: Bug修复
- `docs`: 文档更新
- `style`: 代码格式
- `refactor`: 重构
- `test`: 测试
- `chore`: 构建/工具

**示例**:
```
feat(auth): add biometric login support

- Add fingerprint authentication
- Add face ID support for iOS
- Update login UI with biometric option

Closes #123
```

---

## 📝 文档更新机制

### 文档与代码同步

当代码发生以下变更时，必须更新文档：

| 变更类型 | 需要更新的文档 |
|---------|---------------|
| 新增Feature | ARCHITECTURE.md |
| 修改API | 移动端API接口.md |
| 架构调整 | ARCHITECTURE.md |
| 新增共享数据 | ARCHITECTURE.md (Shared模块部分) |

### 文档检查清单

- [ ] 代码变更是否影响架构？
- [ ] 是否新增或修改API？
- [ ] 是否需要更新开发指南？
- [ ] 技术栈是否有变化？

---

## 🎯 最佳实践

### DO ✅

- ✅ 使用有意义的变量名
- ✅ 保持函数简短单一职责
- ✅ 添加必要的注释
- ✅ 遵循响应式设计规范
- ✅ 使用const构造函数
- ✅ 及时提交代码

### DON'T ❌

- ❌ 硬编码魔法数字
- ❌ 过度嵌套
- ❌ 忽略Lint警告
- ❌ 提交未格式化的代码
- ❌ 包含调试代码

---

**最后更新**: 2025-01-29  
**版本**: v2.0 (合并RESPONSIVE + NAMING + PROVIDER规范)  
**维护团队**: AriseEdx开发组
