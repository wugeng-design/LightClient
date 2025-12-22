# API Client Capability

## MODIFIED Requirements

### Requirement: API 响应成功判断
客户端 MUST 使用 `code == 0` 判断 API 请求是否成功。

#### Scenario: 成功响应
- Given: API 返回 `{ "code": 0, "msg": "success", "data": {...} }`
- When: 客户端解析响应
- Then: `ApiResponse.isSuccess` 返回 `true`

#### Scenario: 失败响应
- Given: API 返回 `{ "code": 600001, "msg": "认证失败" }`
- When: 客户端解析响应
- Then: `ApiResponse.isSuccess` 返回 `false`

### Requirement: User.gender 字段类型
User 实体的 gender 字段 MUST 为整数类型，使用 0/1/2 表示未设置/男/女。

#### Scenario: 解析男性用户
- Given: API 返回 `{ "gender": 1 }`
- When: 解析 UserDto
- Then: `user.gender` 等于 `Gender.male`

#### Scenario: 解析女性用户
- Given: API 返回 `{ "gender": 2 }`
- When: 解析 UserDto
- Then: `user.gender` 等于 `Gender.female`

#### Scenario: 解析未设置性别
- Given: API 返回 `{ "gender": 0 }`
- When: 解析 UserDto
- Then: `user.gender` 等于 `Gender.unknown`

### Requirement: 班级列表响应格式
班级列表 API MUST 直接返回数组，不再使用包装对象。

#### Scenario: 获取班级列表
- Given: API 返回 `[{ "id": 1, "name": "班级A" }, ...]`
- When: 调用 `getClasses()`
- Then: 返回 `List<ClassInfoDto>`

### Requirement: 课程列表响应格式
课程列表 API MUST 直接返回数组，不再使用包装对象。

#### Scenario: 获取班级课程
- Given: API 返回 `[{ "id": 1, "title": "课程A" }, ...]`
- When: 调用 `getClassCourses(classId: 1)`
- Then: 返回 `List<CourseDto>`

### Requirement: 修改密码 API 路径
修改密码 API MUST 请求 `/api/v1/users/change-password` 路径。

#### Scenario: 调用修改密码
- Given: 用户已登录
- When: 调用 `changePassword(oldPassword, newPassword)`
- Then: 请求发送到 `/api/v1/users/change-password`

## REMOVED Requirements

### Requirement: User.createdAt 字段
User 实体 SHALL NOT 包含 `createdAt` 字段。

#### Scenario: 解析用户数据
- Given: API 返回用户数据（无 createdAt）
- When: 解析 UserDto
- Then: 解析成功，User 实体无 createdAt 字段

### Requirement: User.updatedAt 字段
User 实体 SHALL NOT 包含 `updatedAt` 字段。

#### Scenario: 解析用户数据
- Given: API 返回用户数据（无 updatedAt）
- When: 解析 UserDto
- Then: 解析成功，User 实体无 updatedAt 字段

### Requirement: 图片验证码 API
客户端 SHALL NOT 包含 getCaptcha 相关代码。

#### Scenario: 验证码功能移除
- Given: 客户端代码
- When: 编译项目
- Then: 无 getCaptcha 相关代码
