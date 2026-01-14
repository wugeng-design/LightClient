# v2 其他 API 接口文档

> API v2 非 IM 相关接口

**最后更新**: 2026-01-13
**版本**: v2
**基础路径**: `/api/v2`

---

## 一、教学反馈

### 1. 提交教学反馈

**接口**: `POST /api/v2/teaching-feedbacks`

**权限**: 所有角色

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| typeId | int | 是 | 反馈类型 ID (1-6) |
| content | string | 是 | 反馈内容 |

**反馈类型 (typeId)**:

| 值 | 枚举名 | 说明 |
|----|--------|------|
| 1 | courseContent | 课程内容类 |
| 2 | teacherAndTeaching | 教师与教学类 |
| 3 | learningEffect | 学习效果类 |
| 4 | courseOperation | 课程运营与体验类 |
| 5 | serviceAndSupport | 服务与支持类 |
| 6 | otherSuggestion | 其他建议 |

**请求示例**:
```json
{
  "typeId": 1,
  "content": "课程内容非常精彩，建议增加更多实践案例"
}
```

**响应格式**: 标准 ApiResponse

```json
{
  "code": 0,
  "msg": "success",
  "data": null
}
```

**代码位置**: `lib/features/workspace/data/repositories/teaching_feedback_repository_impl.dart`

---

### 2. 获取教学反馈列表

**接口**: `GET /api/v2/teaching-feedbacks`

**权限**: 仅管理员和大使

**请求参数** (Query):

| 参数 | 类型 | 必填 | 默认值 | 说明 |
|------|------|------|--------|------|
| page | int | 否 | 1 | 页码 |
| pageSize | int | 否 | 20 | 每页数量 |

**响应参数**:

```json
{
  "code": 0,
  "msg": "success",
  "data": {
    "list": [
      {
        "id": 123,
        "content": "反馈内容",
        "typeId": 1,
        "typeName": "课程内容类",
        "submitterName": "张三",
        "submitterEmail": "zhangsan@example.com",
        "createdAt": 1704067200
      }
    ],
    "total": 100,
    "page": 1,
    "pageSize": 20
  }
}
```

**响应字段说明**:

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 反馈 ID |
| content | string | 反馈内容 |
| typeId | int | 反馈类型 ID (1-6) |
| typeName | string | 反馈类型名称 |
| submitterName | string | 提交者姓名 |
| submitterEmail | string | 提交者邮箱 |
| createdAt | int | 创建时间 (Unix 时间戳，秒) |
| total | int | 总记录数 |
| page | int | 当前页码 |
| pageSize | int | 每页数量 |

**代码位置**: `lib/features/workspace/data/repositories/teaching_feedback_repository_impl.dart`

---

## 二、API 索引

| 接口 | 方法 | 权限 | 说明 |
|------|------|------|------|
| `/api/v2/teaching-feedbacks` | POST | 所有角色 | 提交教学反馈 |
| `/api/v2/teaching-feedbacks` | GET | 管理员/大使 | 获取反馈列表 |

---

## 三、通用响应格式

所有 v2 API 使用统一响应格式：

```json
{
  "code": 0,        // 0 表示成功，非 0 表示错误
  "msg": "success", // 响应消息
  "data": {}        // 响应数据，可能为 null
}
```

**错误码**:

| code | 说明 |
|------|------|
| 0 | 成功 |
| 400 | 请求参数错误 |
| 401 | 未授权 |
| 403 | 无权限 |
| 500 | 服务器内部错误 |
