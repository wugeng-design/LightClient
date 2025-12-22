# Proposal: API V1 后端接口适配

## Why

后端 API 进行了重大更新（2025-12-03），客户端需要适配以下破坏性变更：

1. **成功状态码变更**: `10000` → `0`
2. **错误码体系重构**: 新增完整的错误码定义
3. **API 路径变更**: 修改密码接口迁移到 users 模块
4. **字段类型变更**: `User.gender` 从字符串改为整数
5. **响应结构变更**: 班级/课程列表返回扁平化数组
6. **API 删除**: 图片验证码接口移除

如果不适配，客户端将无法正确解析 API 响应，导致登录失败、数据解析错误等问题。

## What Changes

### 1. 成功状态码 (破坏性)

| 位置 | 修改 |
|------|------|
| `shared/data/models/api_response.dart:29` | `code == 10000` → `code == 0` |

### 2. API 路径变更

| API | 旧路径 | 新路径 |
|-----|--------|--------|
| 修改密码 | `/api/v1/auth/change-password` | `/api/v1/users/change-password` |

**影响文件**: `auth/data/datasources/auth_remote_datasource_impl.dart:49`

### 3. User.gender 类型变更

| 项目 | 旧版 | 新版 |
|------|------|------|
| 类型 | `String` ("male"/"female"/"unknown") | `int` (0=未设置, 1=男, 2=女) |

**影响文件**:
- `shared/domain/enums/gender.dart`
- `shared/data/models/user_dto.dart:26`

### 4. 响应结构扁平化

| API | 旧版 | 新版 |
|-----|------|------|
| 班级列表 | `{ "classes": [...] }` | 直接数组 `[...]` |
| 课程列表 | `{ "courses": [...] }` | 直接数组 `[...]` |

**影响文件**:
- `shared/data/datasources/impl/class_remote_datasource_impl.dart:37,77`

### 5. User 字段移除

新版 API 不再返回以下字段：
- `createdAt`
- `updatedAt`

**影响文件**:
- `shared/domain/entities/user.dart`
- `shared/data/models/user_dto.dart`

### 6. API 删除

| API | 说明 |
|-----|------|
| `GET /api/v1/auth/captcha` | 获取图片验证码 (已移除) |

**影响文件**:
- `auth/data/datasources/auth_remote_datasource.dart`
- `auth/data/datasources/auth_remote_datasource_impl.dart:55-64`
- `auth/domain/usecases/get_captcha_usecase.dart`

## Impact

### 影响范围

- **Core 层**: API 响应解析逻辑
- **Auth 模块**: 修改密码路径、验证码 API
- **Shared 模块**: User 实体和 DTO、班级/课程数据源

### 风险评估

| 风险 | 等级 | 缓解措施 |
|------|------|---------|
| 成功码判断失败 | 🔴 高 | 优先修改，添加单元测试 |
| Gender 解析失败 | 🟡 中 | 兼容 int/string 双格式 |
| 响应解析失败 | 🟡 中 | 添加类型判断防御 |

### 不涉及

- IM 模块 (独立的 XMPP 通信)
- UI 组件 (无变更)
- 本地数据库结构 (无变更)

## References

- [API 变更日志](../../docs/knowledge/api/API_CHANGELOG_2025-12-03.md)
- [移动端 API 接口文档](../../docs/knowledge/api/移动端API接口.md)
