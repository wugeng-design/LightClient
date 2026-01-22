# 角色系统更新文档

**更新日期：** 2025-01-21
**版本：** v2.0

## 概述

客户端角色系统已更新，与服务器角色定义保持一致。

---

## 角色定义

### 服务器角色标识（Go 后端）

```go
const (
    RoleIdentitySuperAdmin     = "super_admin"
    RoleIdentityAdmin          = "admin"
    RoleIdentityStudent        = "student"
    RoleIdentityTeacher        = "teacher"
    RoleIdentitySeniorTeacher  = "senior_teacher"  // 已废弃
    RoleIdentityClassMonitor   = "class_monitor"   // 已废弃
    RoleIdentityBackendStaff   = "backend_staff"
    RoleIdentityOrgStaff       = "org_staff"
)
```

### 客户端角色枚举（Flutter）

**文件：** `lib/shared/domain/enums/user_role.dart`

```dart
enum UserRole {
  student('student'),              // 学员
  teacher('teacher'),              // 教师
  backendStaff('backend_staff'),   // 后台员工
  orgStaff('org_staff'),           // 机构员工
  admin('admin'),                  // 管理员
  superAdmin('super_admin'),       // 超级管理员

  // 已废弃（保留用于向后兼容）
  @Deprecated('This role is deprecated')
  seniorTeacher('senior_teacher'), // 高级教师
  @Deprecated('This role is deprecated')
  classMonitor('class_monitor'),   // 班长
}
```

---

## 角色权重

| 角色 | 字符串值 | 权重 | 中文名称 | 状态 |
|------|---------|------|---------|------|
| student | `student` | 10 | 学员 | ✅ 活跃 |
| classMonitor | `class_monitor` | 20 | 班长 | ⚠️ 已废弃 |
| teacher | `teacher` | 30 | 教师 | ✅ 活跃 |
| seniorTeacher | `senior_teacher` | 40 | 高级教师 | ⚠️ 已废弃 |
| backendStaff | `backend_staff` | 50 | 后台员工 | ✅ 新增 |
| orgStaff | `org_staff` | 60 | 机构员工 | ✅ 新增 |
| finance | `finance` | 70 | 财务 | ✅ 新增 |
| admin | `admin` | 90 | 管理员 | ✅ 活跃 |
| superAdmin | `super_admin` | 100 | 超级管理员 | ✅ 活跃 |

---

## User 实体新增方法

**文件：** `lib/shared/domain/entities/user.dart`

### 基础角色判断

```dart
// ✅ 新增
bool get isBackendStaff   // 是否是后台员工
bool get isOrgStaff       // 是否是机构员工
bool get isFinance        // 是否是财务
bool get isSuperAdmin     // 是否是超级管理员

// ✅ 保留
bool get isStudent        // 是否是学员
bool get isTeacher        // 是否是教师
bool get isAdmin          // 是否是管理员（admin 或 superAdmin）

// ⚠️ 已废弃
@Deprecated('This role is deprecated')
bool get isClassMonitor   // 是否是班长
@Deprecated('This role is deprecated')
bool get isSeniorTeacher  // 是否是高级教师
```

### 组合角色判断

```dart
/// 是否具有员工角色（后台员工、机构员工）
bool get isStaff => isBackendStaff || isOrgStaff;

/// 是否具有管理权限（员工、管理员、超级管理员）
bool get hasManagementPermission => isStaff || isAdmin;
```

---

## Riverpod Providers

**文件：** `lib/shared/utils/role_utils.dart`

### 新增 Providers

```dart
/// 是否是后台员工 Provider
final isBackendStaffProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isBackendStaff ?? false;
});

/// 是否是机构员工 Provider
final isOrgStaffProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isOrgStaff ?? false;
});

/// 是否是财务 Provider
final isFinanceProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isFinance ?? false;
});

/// 是否具有员工角色 Provider
final isStaffProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.isStaff ?? false;
});

/// 是否具有管理权限 Provider
final hasManagementPermissionProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user?.hasManagementPermission ?? false;
});
```

### 已有 Providers

```dart
final currentUserProvider          // 当前用户
final isTeacherProvider           // 是否是教师
final isStudentProvider           // 是否是学生
final isAdminProvider             // 是否是管理员

@Deprecated('This role is deprecated')
final isSeniorTeacherProvider     // 是否是高级教师（已废弃）
```

---

## RoleUtils 静态方法

```dart
class RoleUtils {
  // ✅ 新增
  static bool isBackendStaff(User? user);
  static bool isOrgStaff(User? user);
  static bool isFinance(User? user);
  static bool isStaff(User? user);

  // ✅ 保留
  static bool isTeacher(User? user);
  static bool isStudent(User? user);
  static bool isAdmin(User? user);

  // ✅ 更新
  static String getRoleDisplayName(User? user);        // 获取主要角色名称
  static String getAllRolesDisplayName(User? user);    // 获取所有角色名称
}
```

---

## 使用示例

### 1. 在 Widget 中使用 Provider

```dart
class MyWidget extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBackendStaff = ref.watch(isBackendStaffProvider);
    final isStaff = ref.watch(isStaffProvider);
    final hasManagementPermission = ref.watch(hasManagementPermissionProvider);

    if (hasManagementPermission) {
      return Text('您有管理权限');
    }

    if (isStaff) {
      return Text('员工专属功能');
    }

    return Text('普通用户');
  }
}
```

### 2. 直接使用 User 实体

```dart
final user = ref.watch(currentUserProvider);

if (user?.isBackendStaff ?? false) {
  print('后台员工');
}

if (user?.isOrgStaff ?? false) {
  print('机构员工');
}

if (user?.isStaff ?? false) {
  print('员工（后台或机构）');
}

if (user?.hasManagementPermission ?? false) {
  print('具有管理权限');
}
```

### 3. 使用静态方法（纯函数场景）

```dart
if (RoleUtils.isBackendStaff(user)) {
  print('后台员工');
}

if (RoleUtils.isStaff(user)) {
  print('员工');
}

// 获取角色显示名称
final roleName = RoleUtils.getRoleDisplayName(user);  // "后台员工"
final allRoles = RoleUtils.getAllRolesDisplayName(user);  // "教师、后台员工"
```

### 4. 权限检查示例

```dart
/// 工作台权限检查示例
bool _canAccessAdminPanel(User? user) {
  // 只有管理员和员工可以访问管理面板
  return user?.hasManagementPermission ?? false;
}

bool _canManageUsers(User? user) {
  // 只有后台员工和管理员可以管理用户
  return (user?.isBackendStaff ?? false) || (user?.isAdmin ?? false);
}

bool _canViewFinancialData(User? user) {
  // 只有机构员工、管理员、超级管理员可以查看财务数据
  return (user?.isOrgStaff ?? false) || (user?.isAdmin ?? false);
}

/// 财务角色权限控制示例（工作台）
/// 财务角色只能访问资料中心，其他功能不可见
Widget _buildWorkspaceView(User? user) {
  if (user?.isFinance ?? false) {
    // 财务只显示资料中心
    return _buildFinanceView();
  } else if (user?.isTeacher ?? false) {
    // 教师显示完整工作台
    return _buildTeacherView();
  } else {
    // 学生显示学习视图
    return _buildStudentView();
  }
}
```

---

## 迁移指南

### 从旧版本迁移

#### 1. 废弃的 seniorTeacher 角色

**旧代码：**
```dart
if (user?.isSeniorTeacher ?? false) {
  // ...
}
```

**建议：**
- 如果服务器仍返回 `senior_teacher`，代码仍可正常工作（有废弃警告）
- 建议联系后端团队更新为新的角色定义

#### 2. 废弃的 classMonitor 角色

**旧代码：**
```dart
if (user?.isClassMonitor ?? false) {
  // ...
}
```

**建议：**
- 如果服务器仍返回 `class_monitor`，代码仍可正常工作（有废弃警告）
- 建议联系后端团队移除该角色

#### 3. 使用新的员工角色

**新代码：**
```dart
// 检查是否是后台员工
if (user?.isBackendStaff ?? false) {
  // 后台员工专属功能
}

// 检查是否是机构员工
if (user?.isOrgStaff ?? false) {
  // 机构员工专属功能
}

// 检查是否是任意类型员工
if (user?.isStaff ?? false) {
  // 员工通用功能
}

// 检查是否具有管理权限（员工 + 管理员）
if (user?.hasManagementPermission ?? false) {
  // 管理功能
}
```

---

## 服务器 API 返回示例

### 登录接口返回

```json
{
  "code": 0,
  "data": {
    "user": {
      "id": 123,
      "email": "user@example.com",
      "nickname": "张三",
      "roles": ["teacher", "backend_staff"],  // ✅ 多角色
      "active": true
    },
    "accessToken": "...",
    "refreshToken": "..."
  }
}
```

### 客户端解析

```dart
// UserDto 自动解析
final roles = user.roles;  // ["teacher", "backend_staff"]

// 转换为枚举
final roleEnums = roles.map(UserRole.fromString).toList();
// [UserRole.teacher, UserRole.backendStaff]

// 判断角色
user.isTeacher         // true
user.isBackendStaff    // true
user.isStaff           // true
user.hasManagementPermission  // true
```

---

## 注意事项

### 1. 多角色支持

用户可以同时拥有多个角色，例如：
- `["teacher", "backend_staff"]` - 既是教师又是后台员工
- `["teacher", "admin"]` - 既是教师又是管理员

### 2. 权限判断顺序

建议按权重从高到低判断：
```dart
if (user.isSuperAdmin) {
  // 超级管理员逻辑
} else if (user.isAdmin) {
  // 管理员逻辑
} else if (user.isStaff) {
  // 员工逻辑
} else if (user.isTeacher) {
  // 教师逻辑
} else {
  // 学生逻辑
}
```

### 3. 废弃角色的兼容性

- `seniorTeacher` 和 `classMonitor` 已标记为 `@Deprecated`
- 仍可正常使用，但会有编译警告
- 建议联系后端团队迁移到新角色体系

### 4. Provider 更新

角色 Provider 会自动响应 `authState` 变化：
- 用户登录 → Provider 更新
- 用户登出 → Provider 重置
- 角色变更 → Provider 实时更新

---

## 相关文件

- `lib/shared/domain/enums/user_role.dart` - 角色枚举定义
- `lib/shared/domain/entities/user.dart` - 用户实体及角色判断方法
- `lib/shared/utils/role_utils.dart` - 角色工具类和 Providers
- `lib/shared/data/models/user_dto.dart` - 服务器数据模型

---

## 更新历史

| 日期 | 版本 | 更新内容 |
|------|------|---------|
| 2025-01-21 | v2.0 | 新增 backendStaff 和 orgStaff 角色，废弃 seniorTeacher 和 classMonitor |
| 2025-01-XX | v1.0 | 初始版本，包含 6 个基础角色 |

---

**最后更新**: 2025-01-21
**负责人**: 开发团队
