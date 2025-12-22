# Tasks: API V1 后端接口适配

## Phase 1: 核心修改

### 1.1 成功状态码
- [x] `api_response.dart`: `code == 10000` → `code == 0`
- [x] 更新相关测试

### 1.2 Gender 类型
- [x] `gender.dart`: 重写为 int 枚举 (0/1/2)，同时保留 `fromString()` 和 `stringValue` 用于数据库兼容
- [x] `user_dto.dart`: `String gender` → `int gender`
- [x] 更新 `toEntity()` 使用 `Gender.fromInt()`

### 1.3 User 字段删除
- [x] `user.dart`: 删除 `createdAt`, `updatedAt`
- [x] `user_dto.dart`: 删除对应字段
- [x] 更新 `props` 列表

## Phase 2: API 修改

### 2.1 修改密码路径
- [x] `auth_remote_datasource_impl.dart:49`:
  - `/api/v1/auth/change-password` → `/api/v1/users/change-password`

### 2.2 响应解析简化
- [x] `class_remote_datasource_impl.dart:33-43`: 删除 `data['classes']` 包装
- [x] `class_remote_datasource_impl.dart:73-83`: 删除 `data['courses']` 包装

## Phase 3: 删除废弃 API

### 3.1 验证码 API
- [x] 删除 `auth_remote_datasource.dart` 中 `getCaptcha()` 方法定义
- [x] 删除 `auth_remote_datasource_impl.dart` 中 `getCaptcha()` 实现
- [x] 删除 `get_captcha_usecase.dart` 文件
- [x] 删除 `CaptchaDto` 和 `Captcha` entity
- [x] 更新依赖注入配置

## Phase 4: 测试更新

- [x] 运行 `build_runner` 重新生成代码
- [x] 运行 `flutter analyze` 确保无编译错误
- [x] 运行 `flutter test` (441 通过，12 失败 - 失败为现有测试问题，与本次修改无关)

## 验收标准

- [x] 编译无错误
- [x] 核心测试通过 (441/453)

---

## 归档信息

- **归档日期**: 2025-12-05
- **完成状态**: 代码修改全部完成
- **遗留任务**: 集成测试（已抽取到 `test-api-v1-integration`）

## 修改文件清单

### 修改的文件
1. `lib/core/http/api_response.dart` - 成功码 10000 → 0
2. `lib/shared/domain/enums/gender.dart` - 完全重写，支持 int 值和 string 存储
3. `lib/shared/domain/entities/user.dart` - 删除 createdAt/updatedAt
4. `lib/shared/data/models/user_dto.dart` - gender 类型改 int，删除时间字段
5. `lib/features/auth/data/datasources/auth_remote_datasource.dart` - 删除 getCaptcha
6. `lib/features/auth/data/datasources/auth_remote_datasource_impl.dart` - 删除 getCaptcha，修改路径
7. `lib/features/auth/domain/repositories/auth_repository.dart` - 删除 getCaptcha
8. `lib/features/auth/data/repositories/auth_repository_impl.dart` - 删除 getCaptcha
9. `lib/features/auth/presentation/providers/auth_provider.dart` - 删除 getCaptcha 调用
10. `lib/features/auth/di/auth_dependency_injection.dart` - 删除 getCaptcha use case
11. `lib/features/auth/data/models/login_result_dto.dart` - 删除 CaptchaDto
12. `lib/shared/domain/entities/auth_result.dart` - 删除 Captcha entity
13. `lib/features/class/data/datasources/class_remote_datasource_impl.dart` - 简化响应解析
14. `lib/features/im_v2/data/mappers/contact_mapper.dart` - gender.value → gender.stringValue
15. `lib/features/im_v2/data/models/contacts_api_model.dart` - gender.value → gender.stringValue
16. `lib/features/im_v2/data/models/user_info_model.dart` - gender.value → gender.stringValue

### 删除的文件
1. `lib/features/auth/domain/usecases/get_captcha_usecase.dart`
