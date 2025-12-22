# Design: API V1 后端接口适配

## 技术方案

> 原则：直接升级，不做向后兼容

### 1. 成功状态码修改

```dart
// api_response.dart
bool get isSuccess => code == 0;  // 直接改
```

### 2. Gender 类型修改

```dart
// gender.dart - 完全重写
enum Gender {
  unknown(0),
  male(1),
  female(2);

  const Gender(this.value);
  final int value;

  static Gender fromInt(int value) {
    return Gender.values.firstWhere(
      (e) => e.value == value,
      orElse: () => Gender.unknown,
    );
  }
}

// user_dto.dart
final int gender;  // String → int

User toEntity() => User(
  gender: Gender.fromInt(gender),
  // ...
);
```

### 3. 响应结构扁平化

```dart
// class_remote_datasource_impl.dart
final apiResponse = ApiResponse.fromJson(
  response.data!,
  (json) => (json as List<dynamic>)
      .map((e) => ClassInfoDto.fromJson(e as Map<String, dynamic>))
      .toList(),
);
```

删除 `data['classes']` 和 `data['courses']` 包装层解析。

### 4. User 字段移除

```dart
// user.dart - 直接删除字段
class User extends Equatable {
  const User({
    required this.id,
    required this.email,
    required this.nickname,
    required this.avatar,
    required this.gender,
    required this.roles,
    required this.active,
    // 删除 createdAt
    // 删除 updatedAt
  });
  // ...
}

// user_dto.dart - 同步删除
```

### 5. 废弃 API 删除

直接删除以下内容：
- `AuthRemoteDatasource.getCaptcha()`
- `AuthRemoteDatasourceImpl.getCaptcha()`
- `GetCaptchaUseCase`
- `CaptchaDto`（如有）

### 6. API 路径修改

```dart
// auth_remote_datasource_impl.dart
await _dio.post('/api/v1/users/change-password', ...);  // 直接改路径
```

## 修改文件清单

| 文件 | 修改 |
|------|------|
| `api_response.dart` | `10000` → `0` |
| `gender.dart` | 重写为 int 枚举 |
| `user.dart` | 删除 createdAt/updatedAt |
| `user_dto.dart` | gender: String→int, 删除 createdAt/updatedAt |
| `auth_remote_datasource.dart` | 删除 getCaptcha 方法 |
| `auth_remote_datasource_impl.dart` | 删除 getCaptcha, 改 change-password 路径 |
| `get_captcha_usecase.dart` | 删除文件 |
| `class_remote_datasource_impl.dart` | 简化响应解析 |
