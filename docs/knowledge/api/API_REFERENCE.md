# 移动端 API 参考手册

> 简化版，仅包含接口定义和字段说明

---

## 公共定义

### 统一响应格式

| 字段 | 类型 | 说明 |
|------|------|------|
| code | int | 状态码，0 表示成功 |
| msg | string | 返回消息 |
| data | object/array | 返回数据 |
| timestamp | int | 时间戳（毫秒） |

### 通用错误码

| 错误码 | 常量 | 说明 |
|--------|------|------|
| 0 | Success | 成功 |
| 600000 | ErrServer | 服务器内部错误 |
| 600001 | ErrAuth | 认证失败 |
| 600002 | ErrNotFound | 资源未找到 |
| 600003 | ErrPanic | 系统开小差了 |
| 600004 | ErrToken | Token 无效 |
| 600005 | ErrForbidden | 未授权 |
| 600006 | ErrTooManyRequests | 请求过多 |
| 600007 | ErrParams | 参数错误 |
| 600008 | ErrVerificationCode | 验证码错误或过期 |
| 601001 | ErrUserInvalid | 用户异常 |
| 601002 | ErrUserNameOccupied | 用户名已被占用 |
| 601003 | ErrUserNotRight | 用户名或密码不正确 |
| 601004 | ErrUserNotActive | 用户未激活 |
| 601005 | ErrUserPassNotRight | 用户密码不正确 |

---

## 公共对象

### User（完整用户信息）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 用户 ID |
| jid | string | IM ID（XMPP JID） |
| email | string | 用户邮箱 |
| nickname | string | 用户昵称 |
| avatar | string | 头像 URL |
| gender | int | 性别：0-未设置，1-男，2-女 |
| roles | array[string] | 角色列表 |
| active | bool | 是否激活 |

**roles 可选值**: `student`, `class_monitor`, `teacher`, `senior_teacher`, `admin`, `super_admin`

### UserBrief（简要用户信息）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 用户 ID |
| jid | string | IM ID（XMPP JID） |
| nickname | string | 用户昵称 |
| avatar | string | 头像 URL |
| gender | int | 性别：0-未设置，1-男，2-女 |

> 注：教师信息（TeacherInfo）直接复用 UserBrief，没有 gender 时留空 0

### Attachment（附件）

| 字段 | 类型 | 说明 |
|------|------|------|
| filename | string | 文件名 |
| size | int | 文件大小（字节） |
| fullpath | string | 文件完整路径 |
| md5 | string | 文件 MD5 值 |

### Class（班级）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 班级 ID |
| gid | string | IM 群 JID |
| name | string | 班级名称 |
| startTime | int | 开始时间（Unix 秒） |
| endTime | int | 结束时间（Unix 秒） |
| status | int | 状态：1-未开始，2-进行中，3-已结束 |

### Course（课程）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 课程 ID |
| classId | int | 所属班级 ID |
| className | string | 班级名称（部分接口返回） |
| name | string | 课程名称 |
| description | string | 课程描述（部分接口返回） |
| status | int | 状态：1-未开始，2-进行中，3-已结束 |
| chapters | array[Chapter] | 章节列表（仅详情接口返回） |

### Chapter（章节）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 章节 ID |
| courseId | int | 所属课程 ID |
| classId | int | 所属班级 ID |
| name | string | 章节名称 |
| sort | int | 排序序号 |
| lessonCount | int | 小节数量 |
| Lessons | array[Lesson] | 小节列表 |

### Lesson（小节）

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 小节 ID |
| courseId | int | 所属课程 ID |
| courseName | string | 课程名称 |
| chapterId | int | 所属章节 ID |
| chapterName | string | 章节名称 |
| classId | int | 所属班级 ID |
| className | string | 班级名称 |
| name | string | 小节名称 |
| content | string | 小节内容（富文本） |
| remark | string | 备注 |
| lessonType | int | 类型：1-5 |
| discussMode | int | 讨论模式 |
| liveLink | string | 直播链接 |
| liveProvider | string | 直播服务商 |
| sort | int | 排序序号 |
| videoFile | object | 视频文件信息 |
| attachments | array[Attachment] | 附件列表（可为 null） |
| startTime | int | 开始时间（Unix 秒） |
| endTime | int | 结束时间（Unix 秒） |
| duration | int | 时长（秒） |
| teacher | UserBrief | 主讲老师信息 |
| seniorTeacher | UserBrief | 高级教师信息 |
| assistantTeacher | UserBrief | 助教信息 |
| status | int | 状态 |

> 注：不同接口返回的字段可能不完整，没有的字段为空

### 状态枚举

**通用状态** (Class/Course/Lesson):

| 值 | 说明 |
|----|------|
| 1 | 未开始 |
| 2 | 进行中 |
| 3 | 已结束 |

**lessonType 小节类型**:

| 值 | 说明 |
|----|------|
| 1 | 视频 |
| 2 | 文本 |
| 3 | 直播 |
| 4 | 讨论 |
| 5 | 作业 |

**feedbackType 反馈类型**:

| 值 | 说明 |
|----|------|
| 1 | 功能异常 |
| 2 | 产品建议 |
| 3 | 其他 |

**bizType 业务类型**:

| 值 | 说明 |
|----|------|
| 1 | 作业 |
| 2 | 反馈 |

---

## 认证 API

### POST `/api/v1/auth/login` - 登录

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| email | string | 是 | 用户邮箱 |
| password | string | 是 | 用户密码 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| accessToken | string | 访问令牌 |
| refreshToken | string | 刷新令牌 |
| expiresIn | int | 过期时间（秒） |
| user | User | 用户信息 |
| isFirstLogin | bool | 是否首次登录 |

---

### POST `/api/v1/auth/refresh-token` - 刷新令牌

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| refreshToken | string | 是 | 刷新令牌 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| accessToken | string | 新访问令牌 |
| refreshToken | string | 新刷新令牌 |
| expiresIn | int | 过期时间（秒） |

---

### POST `/api/v1/auth/send-verification-code` - 发送验证码

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| email | string | 是 | 用户邮箱 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| email | string | 脱敏后的邮箱 |
| expiresIn | int | 验证码有效期（秒） |
| code | int | 验证码（仅调试环境） |

---

### POST `/api/v1/auth/reset-password` - 重置密码

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| email | string | 是 | 用户邮箱 |
| verificationCode | string | 是 | 验证码（6 位） |
| newPassword | string | 是 | 新密码 |

**响应参数**: 无（data 为 null）

---

### POST `/api/v1/auth/logout` - 登出

**请求头**: `Authorization: Bearer <access_token>`

**响应参数**: 无（data 为 null）

---

### POST `/api/v1/auth/im-token` - 获取 IM 登录 Token

**请求头**: `Authorization: Bearer <access_token>`

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| token | string | IM 登录临时凭证 |

---

## 用户 API

### POST `/api/v1/users/change-password` - 修改密码

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| oldPassword | string | 是 | 旧密码 |
| newPassword | string | 是 | 新密码 |

**响应参数**: 无（data 为 null）

---

### POST `/api/v1/users/me` - 获取个人信息

**请求头**: `Authorization: Bearer <access_token>`

**响应参数**: User 对象

---

### POST `/api/v1/users/batch` - 批量获取用户

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| userIds | array[int] | 是 | 用户 ID 列表 |

**响应参数**: UserBrief 数组

---

### GET `/api/v1/contacts` - 获取联系人列表

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| classId | int | 否 | 班级 ID 筛选 |
| keyword | string | 否 | 名称搜索词 |
| cursor | int | 否 | 用户 ID 游标（分页） |
| limit | int | 否 | 每页数量 |

**响应参数**: UserBrief 数组

---

## 班级 API

### GET `/api/v1/classes` - 获取班级列表

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| status | int | 否 | 状态筛选：1/2/3 |

**响应参数**: Class 数组

---

### GET `/api/v1/classes/{classId}/members` - 获取班级成员

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| classId | int | 是 | 班级 ID |

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| roles | string | 否 | 人员类型筛选：student/teacher/senior_teacher/class_monitor |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| seniorTeacher | array[UserBrief] | 高级教师列表 |
| teacher | array[UserBrief] | 教师列表 |
| student | array[UserBrief] | 学生列表 |
| classMonitor | array[UserBrief] | 班长列表 |

---

### GET `/api/v1/classes/{classId}/courses` - 获取班级课程

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| classId | int | 是 | 班级 ID |

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| status | int | 否 | 状态筛选：1/2/3 |

**响应参数**: Course 数组

---

## 课程 API

### GET `/api/v1/courses` - 获取我的课程列表

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| status | int | 否 | 状态筛选：1/2/3 |

**响应参数**: Course 数组（含 className）

---

### GET `/api/v1/courses/{courseId}` - 获取课程详情

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| courseId | int | 是 | 课程 ID |

**响应参数**: Course 对象（含 chapters）

---

## 小节 API

### GET `/api/v1/lessons/homepage` - 首页小节列表

**请求头**: `Authorization: Bearer <access_token>`

**响应参数**: Lesson 数组

---

### GET `/api/v1/lessons/{lessonId}` - 小节详情

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| lessonId | int | 是 | 小节 ID |

**响应参数**: Lesson 对象（完整字段）

---

### POST `/api/v1/lessons/works` - 创建作业

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| classId | int | 是 | 班级 ID |
| courseId | int | 是 | 课程 ID |
| chapterId | int | 是 | 章节 ID |
| name | string | 是 | 作业名称 |
| content | string | 是 | 作业要求（富文本） |
| startTime | int | 是 | 开始时间（Unix 秒） |
| endTime | int | 是 | 结束时间（Unix 秒） |
| teacherId | int | 是 | 主讲老师 ID |
| attachments | array[Attachment] | 否 | 附件列表 |

**响应参数**: 无（data 为 null）

---

### GET `/api/v1/lessons/myworks` - 我创建的作业

**请求头**: `Authorization: Bearer <access_token>`

**响应参数**: Lesson 数组

---

## 文件 API

### POST `/api/v1/files/upload` - 文件上传

用于：作业附件、反馈日志文件

**请求头**:
- `Authorization: Bearer <access_token>`
- `Content-Type: multipart/form-data`

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| file | File | 是 | 上传的文件 |
| bizType | int | 否 | 业务类型：1-作业，2-反馈 |

**响应参数**: Attachment 对象

---

### POST `/api/v1/files/upload-image` - 图片上传

用于：反馈图片、作业图片

**请求头**:
- `Authorization: Bearer <access_token>`
- `Content-Type: multipart/form-data`

**请求参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| file | File | 是 | 上传的图片 |
| bizType | int | 否 | 业务类型：1-作业，2-反馈 |

**响应参数**: Attachment 对象

---

## 视频 API

### GET `/api/v2/video/play-by-md5/{md5}` - 通过 MD5 获取视频播放信息

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| md5 | string | 是 | 原始视频文件 MD5 值 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| videoId | string | 视频 ID |
| title | string | 视频标题 |
| coverUrl | string | 封面图 URL |
| duration | number | 视频时长（秒） |
| status | string | 转码状态（见下表） |
| createdAt | string | 创建时间（ISO 8601） |
| outputs | array[VideoOutput] | 转码输出列表 |

**VideoOutput 对象**:

| 字段 | 类型 | 说明 |
|------|------|------|
| profileName | string | 清晰度名称（流畅/标清/高清/超清） |
| url | string | 播放地址（HLS/MP4） |
| format | string | 视频格式（hls/mp4） |
| resolution | string | 分辨率（如：1920x1080） |
| bitrate | int | 比特率（kbps） |
| duration | number | 时长（秒） |
| fileSize | int | 文件大小（字节） |

**视频状态码 (status)**:

| 状态码 | 说明 |
|--------|------|
| completed | 转码完成，可以播放 |
| processing | 转码中，请稍后 |
| pending | 等待转码 |
| failed | 转码失败 |

**使用场景**:
- 录播课视频播放
- 资料中心视频文件播放

**注意事项**:
1. 仅当 `status` 为 `completed` 时才有可用的播放地址
2. `outputs` 数组包含多个清晰度，客户端可根据网络状况选择
3. 推荐优先选择 HLS 格式（format: "hls"），启动速度更快

---

## 反馈 API

### POST `/api/v1/feedbacks` - 提交反馈

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| type | int | 是 | 反馈类型：1-功能异常，2-产品建议，3-其他 |
| description | string | 是 | 问题描述 |
| images | array[string] | 否 | 图片 URL 列表 |
| logUrl | string | 否 | 日志文件 URL |

**响应参数**: 无（data 为 null）

---

## 协议 API

### GET `/api/v1/agreement/user` - 用户协议

**请求头**: `Authorization: Bearer <access_token>`（可选）

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| content | string | 协议内容（HTML 格式） |
| version | string | 版本号 |
| updatedAt | int | 更新时间（Unix 秒） |

---

### GET `/api/v1/agreement/privacy` - 隐私政策

**请求头**: `Authorization: Bearer <access_token>`（可选）

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| content | string | 协议内容（HTML 格式） |
| version | string | 版本号 |
| updatedAt | int | 更新时间（Unix 秒） |

---

## 用户 API（补充）

### POST `/api/v1/users/batch-jid` - 通过 JID 批量获取用户

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| jids | array[string] | 是 | 用户 JID 列表（最多 50 个） |

**响应参数**: MemberInfo 数组

**MemberInfo 对象**:

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 用户 ID |
| bareJid | string | 用户 XMPP BareJID |
| nickname | string | 用户昵称 |
| avatar | string | 头像 URL |
| gender | int | 性别：0-未设置，1-男，2-女 |

> 注：与 `/api/v1/users/batch` 不同，此接口返回的数据结构不含 email, roles, active 字段

---

### POST `/api/v1/users/deactivate` - 注销账户

**请求头**: `Authorization: Bearer <access_token>`

**响应参数**: 无（data 为 null）

**说明**: 注销当前登录用户的账户，操作不可逆

---

## 文件 API（补充）

### POST `/api/v1/files/access-url` - 获取文件临时访问 URL

用于：获取对象存储文件的临时访问链接（带签名）

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| md5 | string | 是 | 文件 MD5 值 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| url | string | 临时访问 URL（带签名，有效期有限） |

**使用场景**:
- 文件 URL 中包含 md5 参数时，需要调用此接口获取临时访问链接
- 临时链接有有效期限制，过期后需重新获取

---

## 视频 API

### GET `/api/v1/video/play-by-md5/{md5}` - 通过 MD5 获取视频信息

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| md5 | string | 是 | 视频文件 MD5 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| videoId | string | 视频 ID |
| title | string | 视频标题 |
| coverUrl | string | 封面图 URL |
| duration | float | 视频时长（秒） |
| status | string | 状态：completed/processing/failed |
| createdAt | string | 创建时间（ISO 8601） |
| outputs | array[VideoOutput] | 转码输出列表 |

**VideoOutput 对象**:

| 字段 | 类型 | 说明 |
|------|------|------|
| profileName | string | 清晰度：流畅/标清/高清/超清 |
| url | string | 播放 URL |
| format | string | 格式：mp4 等 |
| resolution | string | 分辨率：640x480, 1280x720 等 |
| bitrate | int | 码率（kbps） |
| duration | float | 时长（秒） |
| fileSize | int | 文件大小（字节） |

---

## API 索引

| 模块 | 方法 | 路径 | 说明 |
|------|------|------|------|
| Auth | POST | `/api/v1/auth/login` | 登录 |
| Auth | POST | `/api/v1/auth/refresh-token` | 刷新令牌 |
| Auth | POST | `/api/v1/auth/send-verification-code` | 发送验证码 |
| Auth | POST | `/api/v1/auth/reset-password` | 重置密码 |
| Auth | POST | `/api/v1/auth/logout` | 登出 |
| Auth | POST | `/api/v1/auth/im-token` | 获取 IM 登录 Token |
| User | POST | `/api/v1/users/change-password` | 修改密码 |
| User | POST | `/api/v1/users/me` | 获取个人信息 |
| User | POST | `/api/v1/users/batch` | 批量获取用户 |
| User | GET | `/api/v1/contacts` | 获取联系人 |
| Class | GET | `/api/v1/classes` | 获取班级列表 |
| Class | GET | `/api/v1/classes/{classId}/members` | 获取班级成员 |
| Class | GET | `/api/v1/classes/{classId}/courses` | 获取班级课程 |
| Course | GET | `/api/v1/courses` | 获取我的课程 |
| Course | GET | `/api/v1/courses/{courseId}` | 获取课程详情 |
| Lesson | GET | `/api/v1/lessons/homepage` | 首页小节列表 |
| Lesson | GET | `/api/v1/lessons/{lessonId}` | 小节详情 |
| Lesson | POST | `/api/v1/lessons/works` | 创建作业 |
| Lesson | GET | `/api/v1/lessons/myworks` | 我的作业列表 |
| File | POST | `/api/v1/files/upload` | 文件上传 |
| File | POST | `/api/v1/files/upload-image` | 图片上传 |
| Video | GET | `/api/v2/video/play-by-md5/{md5}` | 获取视频播放信息 |
| Feedback | POST | `/api/v1/feedbacks` | 提交反馈 |

---

**最后更新**: 2026-01-15
