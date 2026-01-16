# IM 群组管理 API 文档 (APP端)

## 概述

IM 群组管理系统提供群组发现、群成员管理、群设置等功能，支持与 Ejabberd IM 服务器同步。

- **接口版本**: v2
- **认证方式**: Bearer Token
- **基础路径**: `/api/v2/im`

---

## 目录

- [一、会话发现](#一会话发现)
- [二、群管理](#二群管理)
- [三、群成员操作](#三群成员操作)
- [四、社区](#四社区)
- [五、常量定义](#五常量定义)
- [六、错误码定义](#六错误码定义)

---

## 接口汇总

| 模块 | 接口 | 方法 | 认证 | 说明 |
|------|------|------|------|------|
| 会话发现 | /api/v2/im/conversations | GET | 是 | 获取我的群组列表 |
| 会话发现 | /api/v2/im/conversations/:id | GET | 是 | 获取群组详情 |
| 会话发现 | /api/v2/im/conversations/by-jid/:roomBareJid | GET | 是 | 通过roomBareJid获取群组详情 |
| 会话发现 | /api/v2/im/conversations/:id/members | GET | 是 | 获取群成员列表 |
| 群管理 | /api/v2/im/conversations | POST | 是 | 创建群组（仅管理员） |
| 群管理 | /api/v2/im/conversations/:id | PUT | 是 | 更新群信息 |
| 群管理 | /api/v2/im/conversations/:id/mute-all | PUT | 是 | 设置全员禁言 |
| 群管理 | /api/v2/im/conversations/:id/members | POST | 是 | 添加群成员 |
| 群管理 | /api/v2/im/conversations/:id/members/:userId | DELETE | 是 | 移除群成员 |
| 群管理 | /api/v2/im/conversations/:id/members/batch | DELETE | 是 | 批量移除群成员 |
| 群管理 | /api/v2/im/conversations/:id/members/:userId/role | PUT | 是 | 设置成员角色 |
| 群管理 | /api/v2/im/conversations/:id/members/:userId/mute | PUT | 是 | 禁言成员 |
| 群管理 | /api/v2/im/conversations/:id/transfer | PUT | 是 | 转让群主 |
| 群管理 | /api/v2/im/conversations/:id | DELETE | 是 | 解散群组 |
| 群成员操作 | /api/v2/im/conversations/:id/quit | POST | 是 | 退出群组 |
| 群成员操作 | /api/v2/im/conversations/:id/my-nickname | PUT | 是 | 修改群内昵称 |
| 社区 | /api/v2/im/communities/:id | GET | 是 | 获取社区详情 |

---

# 一、会话发现

## 1. 获取我的群组列表

**请求路径**: `GET /api/v2/im/conversations`

**请求头**: `Authorization: Bearer <access_token>`

**请求参数** (Query):

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| type | int | 否 | 会话类型: 0-普通单聊 1-普通群聊 2-公告群聊 3-班级群聊 4-系统单聊 |
| source | int | 否 | 会话来源: 已废弃，固定为0 |
| communityId | int | 否 | 社区ID |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| conversationList | array[Conversation] | 群组列表 |
| communityList | array[Community] | 社区列表（去重） |

**Conversation 对象**:

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 群组ID |
| communityId | int | 社区ID（临时群/单聊可为NULL） |
| name | string | 群名称 |
| type | int | 会话类型: 0-普通单聊 1-普通群聊 2-公告群聊 3-班级群聊 4-系统单聊 |
| source | int | 会话来源: 已废弃，固定为0 |
| sourceId | int | 来源ID（班级群存班级ID，系统单聊存系统账号类型ID，社区群存社区ID，可为NULL） |
| avatar | string | 群头像 |
| memberCount | int | 成员数量 |
| memberVersion | int | 成员版本号(增量同步) |
| muteAll | bool | 是否全员禁言 |
| myRole | int | 我的角色: 0-普通成员 1-管理员 2-群主 |
| myMuted | bool | 我是否被禁言 |
| roomBareJid | string | 群组BareJID |

**Community 对象**:

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 社区ID |
| name | string | 社区名称 |
| type | int | 社区类型: 1-培训社区 2-合作社区 3-员工社区 |
| typeName | string | 社区类型名称 |

**响应示例**:
```json
{
    "code": 0,
    "msg": "获取成功",
    "data": {
        "conversationList": [
            {
                "id": 1,
                "communityId": 1,
                "name": "2024级计算机1班",
                "type": 1,
                "source": 1,
                "sourceId": 123,
                "avatar": "https://example.com/avatar.jpg",
                "memberCount": 45,
                "memberVersion": 1703577600,
                "muteAll": false,
                "myRole": 0,
                "myMuted": false,
                "roomBareJid": "conv_2kF9xMnP@conference.im.example.com"
            },
            {
                "id": 2,
                "communityId": null,
                "name": "临时讨论群",
                "type": 1,
                "source": 2,
                "sourceId": null,
                "avatar": "",
                "memberCount": 5,
                "memberVersion": 1703577800,
                "muteAll": false,
                "myRole": 1,
                "myMuted": false,
                "roomBareJid": ""
            }
        ],
        "communityList": [
            {
                "id": 1,
                "name": "计算机学院",
                "type": 1,
                "typeName": "培训社区"
            }
        ]
    },
    "timestamp": 1703577600000
}
```

---

## 2. 获取群组详情

**请求路径**: `GET /api/v2/im/conversations/:id`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**响应参数**: Conversation 对象（与群列表返回结构一致）

**响应示例**:
```json
{
    "code": 0,
    "msg": "获取成功",
    "data": {
        "id": 1,
        "communityId": 1,
        "name": "2024级计算机1班",
        "type": 1,
        "source": 1,
        "sourceId": 123,
        "avatar": "https://example.com/avatar.jpg",
        "memberCount": 45,
        "memberVersion": 1703577600,
        "muteAll": false,
        "myRole": 2,
        "myMuted": false,
        "roomBareJid": "conv_2kF9xMnP@conference.im.example.com"
    },
    "timestamp": 1703577600000
}
```

---

## 3. 通过roomBareJid获取群组详情

**请求路径**: `GET /api/v2/im/conversations/by-jid/:roomBareJid`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| roomBareJid | string | 是 | 群组BareJID |

**响应参数**: Conversation 对象（与群列表返回结构一致）

**响应示例**:
```json
{
    "code": 0,
    "msg": "获取成功",
    "data": {
        "id": 1,
        "communityId": 1,
        "name": "2024级计算机1班",
        "type": 1,
        "source": 1,
        "sourceId": 123,
        "avatar": "https://example.com/avatar.jpg",
        "memberCount": 45,
        "memberVersion": 1703577600,
        "muteAll": false,
        "myRole": 2,
        "myMuted": false,
        "roomBareJid": "conv_2kF9xMnP@conference.im.example.com"
    },
    "timestamp": 1703577600000
}
```

---

## 4. 获取群成员列表

**请求路径**: `GET /api/v2/im/conversations/:id/members`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求参数** (Query):

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| version | int | 否 | 版本号(增量同步，不传返回全量) |
| page | int | 否 | 页码，默认 1 |
| pageSize | int | 否 | 每页数量，默认 20 |

**响应参数**:

| 字段 | 类型 | 说明 |
|------|------|------|
| total | int | 总数 |
| version | int | 当前版本号 |
| hasMore | bool | 是否还有更多 |
| list | array[Member] | 成员列表 |

**Member 对象**:

| 字段 | 类型 | 说明 |
|------|------|------|
| userId | int | 用户ID（用于移除/设置角色/禁言/添加成员等操作） |
| userName | string | 用户名称 |
| userAvatar | string | 用户头像 |
| bareJid | string | 用户IM BareJID（混淆格式，不可预测） |
| role | int | 角色: 0-普通成员 1-管理员 2-群主 |
| roleName | string | 角色名称 |
| nickname | string | 群内昵称 |
| muted | bool | 是否被禁言 |
| joinedAt | int | 加入时间 |

**响应示例**:
```json
{
    "code": 0,
    "msg": "获取成功",
    "data": {
        "total": 45,
        "version": 1703577600,
        "hasMore": true,
        "list": [
            {
                "userId": 100,
                "userName": "张老师",
                "userAvatar": "https://example.com/avatar1.jpg",
                "bareJid": "3xK7mNpQ@im.example.com",
                "role": 2,
                "roleName": "群主",
                "nickname": "张老师",
                "muted": false,
                "joinedAt": 1703577600000
            },
            {
                "userId": 101,
                "userName": "李明",
                "userAvatar": "https://example.com/avatar2.jpg",
                "bareJid": "4yL8nOrR@im.example.com",
                "role": 1,
                "roleName": "管理员",
                "nickname": "班长",
                "muted": false,
                "joinedAt": 1703577600000
            },
            {
                "userId": 102,
                "userName": "王小华",
                "userAvatar": "https://example.com/avatar3.jpg",
                "bareJid": "5zM9oPsS@im.example.com",
                "role": 0,
                "roleName": "成员",
                "nickname": "",
                "muted": false,
                "joinedAt": 1703577800000
            }
        ]
    },
    "timestamp": 1703577600000
}
```

---

# 二、群管理

> 以下接口需要管理员权限
> **注意**：当前版本中不维护"群主"概念，所有管理操作均由管理员执行。

## 0. 创建群组

**请求路径**: `POST /api/v2/im/conversations`

**请求头**: `Authorization: Bearer <access_token>`

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| communityId | int | 否 | 社区ID（可选，为空时创建临时群） |
| name | string | 是 | 群名称（最大100字符） |
| type | int | 否 | 会话类型: 0-单聊 1-普通群 2-公告群，默认1 |
| avatar | string | 否 | 群头像URL |
| memberUserIds | array[int] | 否 | 成员用户ID列表 |

**请求示例 - 创建社区群**:
```json
{
    "communityId": 1,
    "name": "项目讨论群",
    "type": 1,
    "avatar": "https://example.com/avatar.jpg",
    "memberUserIds": [101, 102, 103]
}
```

**请求示例 - 创建临时群（不绑定社区）**:
```json
{
    "name": "临时讨论群",
    "type": 1,
    "memberUserIds": [101, 102]
}
```

**响应参数**: ConversationDetail 对象（同群详情接口）

**响应示例 - 社区群**:
```json
{
    "code": 0,
    "msg": "创建成功",
    "data": {
        "id": 10,
        "name": "项目讨论群",
        "type": 1,
        "typeName": "普通群",
        "source": 2,
        "sourceName": "临时群",
        "avatar": "https://example.com/avatar.jpg",
        "announcement": "",
        "ownerUserId": 100,
        "memberCount": 4,
        "memberVersion": 1,
        "maxMembers": 500,
        "muteAll": false,
        "myRole": 1,
        "myMuted": false,
        "roomBareJid": "",
        "createdAt": 1735600000,
        "community": {
            "id": 1,
            "name": "计算机学院",
            "type": 1,
            "typeName": "培训社区"
        }
    },
    "timestamp": 1735600000000
}
```

**响应示例 - 临时群（不绑定社区）**:
```json
{
    "code": 0,
    "msg": "创建成功",
    "data": {
        "id": 11,
        "name": "临时讨论群",
        "type": 1,
        "typeName": "普通群",
        "source": 2,
        "sourceName": "临时群",
        "avatar": "",
        "announcement": "",
        "ownerUserId": 100,
        "memberCount": 3,
        "memberVersion": 1,
        "maxMembers": 500,
        "muteAll": false,
        "myRole": 1,
        "myMuted": false,
        "roomBareJid": "",
        "createdAt": 1735600000
    },
    "timestamp": 1735600000000
}
```

**业务规则**:
- **权限校验**（两种场景）：
  - 社区群（communityId有值）：校验用户是否是**社区管理员**
  - 临时群（communityId为空）：校验用户是否是**业务管理员**（admin/super_admin角色）
- 非管理员返回错误（错误码605107：没有权限建群，仅管理员可创建群组）
- APP端创建的群组**不自动添加业务管理员**
- 群成员仅包含：当前用户（创建者，设为管理员）+ 参数中的成员（普通成员）
- 社区群：添加的成员必须都是社区成员
- 群来源默认为临时群(source=2)

---

## 1. 更新群信息

**请求路径**: `PUT /api/v2/im/conversations/:id`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| name | string | 否 | 群名称 |
| avatar | string | 否 | 群头像 |
| announcement | string | 否 | 群公告 |

**请求示例**:
```json
{
    "name": "2024级计算机1班交流群",
    "announcement": "群规：\n1. 禁止发广告\n2. 文明交流"
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "更新成功",
    "data": {},
    "timestamp": 1703577600000
}
```

---

## 2. 设置全员禁言

**请求路径**: `PUT /api/v2/im/conversations/:id/mute-all`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| muteAll | bool | 是 | 是否全员禁言 |

**请求示例**:
```json
{
    "muteAll": true
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "设置成功",
    "data": {},
    "timestamp": 1703577600000
}
```

---

## 3. 添加群成员

**请求路径**: `POST /api/v2/im/conversations/:id/members`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| userIds | array[int] | 是 | 用户ID列表 |

**请求示例**:
```json
{
    "userIds": [103, 104, 105]
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "添加成功",
    "data": {},
    "timestamp": 1703577600000
}
```

---

## 4. 移除群成员

**请求路径**: `DELETE /api/v2/im/conversations/:id/members/:userId`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |
| userId | int | 是 | 目标用户ID |

**响应示例**:
```json
{
    "code": 0,
    "msg": "移除成功",
    "data": {},
    "timestamp": 1703577600000
}
```

**说明**:
- 管理员可以移除任何非管理员成员
- 不能移除自己（使用退出接口）

---

## 4.1 批量移除群成员

**请求路径**: `DELETE /api/v2/im/conversations/:id/members/batch`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求体**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| userIds | array | 是 | 待删除的用户ID列表（1-100个） |

**请求示例**:
```json
{
    "userIds": [105, 106, 107]
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "批量移除成功",
    "data": {},
    "timestamp": 1703577600000
}
```

**说明**:
- 仅群主/管理员可以操作
- 支持一次性删除1-100个成员
- 成员不存在时自动跳过，不影响其他成员删除
- 批量删除后群成员版本号递增一次
- 实际删除数量会反映到群成员数量中
- 适用场景：清理僵尸账号、批量移除违规用户、群组重组

**错误响应**:
```json
{
    "code": 40003,
    "msg": "无权限操作",
    "data": {},
    "timestamp": 1703577600000
}
```

---

## 5. 设置成员角色

**请求路径**: `PUT /api/v2/im/conversations/:id/members/:userId/role`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |
| userId | int | 是 | 目标用户ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| role | int | 是 | 角色: 0-普通成员 1-管理员 |

**请求示例**:
```json
{
    "role": 1
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "设置成功",
    "data": {},
    "timestamp": 1703577600000
}
```

**说明**:
- 管理员可以设置其他成员的角色
- 仅支持设置为普通成员(0)或管理员(1)

---

## 6. 禁言成员

**请求路径**: `PUT /api/v2/im/conversations/:id/members/:userId/mute`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |
| userId | int | 是 | 目标用户ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| muted | bool | 是 | 是否禁言 |
| duration | int | 否 | 禁言时长(秒)，0表示永久 |

**请求示例**:
```json
{
    "muted": true,
    "duration": 3600
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "设置成功",
    "data": {},
    "timestamp": 1703577600000
}
```

---

## 7. 转让群主

**请求路径**: `PUT /api/v2/im/conversations/:id/transfer`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| newOwnerUserId | int | 是 | 新群主用户ID |

**请求示例**:
```json
{
    "newOwnerUserId": 101
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "转让成功",
    "data": {},
    "timestamp": 1703577600000
}
```

**说明**:
- 管理员可以执行此操作
- 由于不维护群主概念，此接口仅更新数据库中的owner_user_id字段

---

## 8. 解散群组

**请求路径**: `DELETE /api/v2/im/conversations/:id`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**响应示例**:
```json
{
    "code": 0,
    "msg": "解散成功",
    "data": {},
    "timestamp": 1703577600000
}
```

**说明**:
- 管理员可以解散群组
- 解散后群组状态变为已解散，Ejabberd房间会被销毁

---

# 三、群成员操作

## 1. 退出群组

**请求路径**: `POST /api/v2/im/conversations/:id/quit`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**响应示例**:
```json
{
    "code": 0,
    "msg": "退出成功",
    "data": {},
    "timestamp": 1703577600000
}
```

**说明**:
- 任何成员均可退出群组

---

## 2. 修改群内昵称

**请求路径**: `PUT /api/v2/im/conversations/:id/my-nickname`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 群组ID |

**请求参数**:

| 字段 | 类型 | 必填 | 说明 |
|------|------|------|------|
| nickname | string | 是 | 群内昵称 |

**请求示例**:
```json
{
    "nickname": "小明"
}
```

**响应示例**:
```json
{
    "code": 0,
    "msg": "修改成功",
    "data": {},
    "timestamp": 1703577600000
}
```

---

# 四、社区

## 1. 获取社区详情

**请求路径**: `GET /api/v2/im/communities/:id`

**请求头**: `Authorization: Bearer <access_token>`

**路径参数**:

| 参数名 | 类型 | 必填 | 说明 |
|--------|------|------|------|
| id | int | 是 | 社区ID |

**响应参数**: Community 对象

| 字段 | 类型 | 说明 |
|------|------|------|
| id | int | 社区ID |
| name | string | 社区名称 |
| type | int | 社区类型: 1-培训社区 2-合作社区 3-员工社区 |
| typeName | string | 社区类型名称 |

**响应示例**:
```json
{
    "code": 0,
    "msg": "获取成功",
    "data": {
        "id": 1,
        "name": "计算机学院",
        "type": 1,
        "typeName": "培训社区"
    },
    "timestamp": 1703577600000
}
```

---

# 五、常量定义

## 会话类型 (type)

| 值 | 说明 |
|----|------|
| 0 | 普通单聊 |
| 1 | 普通群聊 |
| 2 | 公告群聊 |
| 3 | 班级群聊 |
| 4 | 系统单聊 |

**字段使用说明：**
- **普通单聊**: `type=0, source_id=NULL`
- **普通群聊**: `type=1, source_id=NULL或社区ID`
- **公告群聊**: `type=2, source_id=NULL或社区ID`
- **班级群聊**: `type=3, source_id=班级ID`
- **系统单聊**: `type=4, source_id=系统账号类型ID`

## 会话来源 (source) - 已废弃

> **注意**: source字段已废弃，不再使用。使用type字段即可区分会话类型。

| 值 | 说明 |
|----|------|
| 0 | 无来源(已废弃) |
| 1 | 班级群(已废弃) |
| 2 | 临时群(已废弃) |
| 3 | 社区群(已废弃) |
| 4 | 系统消息单聊(已废弃) |

## 系统账号类型

| 值 | UserID | 名称 | 说明 |
|----|--------|------|------|
| 1 | 1001 | 系统通知 | 发送系统级通知消息 |
| 2 | 1002 | 课程提醒 | 发送课程相关提醒 |
| 3 | 1003 | 作业通知 | 发送作业相关通知 |

**系统消息单聊说明：**
- 使用IM单聊作为系统消息通知渠道
- 成员：系统账号 + 用户（固定2人）
- 自动创建：首次给用户发送某类型系统消息时自动创建对应单聊
- 消息关联：课程ID、作业ID等业务关联信息在消息层面维护，不在会话层面

## 社区类型 (community type)

| 值 | 说明 |
|----|------|
| 1 | 培训社区 |
| 2 | 合作社区 |
| 3 | 员工社区 |

## 成员角色 (role)

| 值 | 说明 |
|----|------|
| 0 | 普通成员 |
| 1 | 管理员 |
| 2 | 群主（保留字段，业务中不使用） |

> **注意**：当前版本中不维护"群主"概念，所有管理操作均由管理员执行。

## 同步状态 (syncStatus)

| 值 | 说明 |
|----|------|
| 0 | 待同步 |
| 1 | 已同步 |
| 2 | 同步失败 |

---

# 六、错误码定义

## 公共错误码

| 错误码 | 说明 |
|--------|------|
| 0 | 成功 |
| 600004 | Token无效（未登录） |
| 600007 | 参数错误 |

## IM模块错误码

### 社区相关 (605000 ~ 605099)

| 错误码 | 说明 |
|--------|------|
| 605001 | 社区不存在 |
| 605002 | 社区已解散 |
| 605003 | 用户已是社区成员 |
| 605004 | 社区成员不存在 |
| 605005 | 不能移除社区创建者 |
| 605006 | 该机构已存在此类型的社区 |

### 群组相关 (605100 ~ 605199)

| 错误码 | 说明 |
|--------|------|
| 605101 | 群组不存在 |
| 605102 | 群组已解散 |
| 605103 | 用户已是群成员 |
| 605104 | 群成员不存在 |
| 605105 | 不能移除群主 |
| 605106 | 用户不是社区成员，无法加入群组 |
| 605107 | 没有权限建群，仅管理员可创建群组 |

---

**最后更新**: 2026-01-09

**版本更新说明 (V7)**:
- **重要变更**: Type字段语义调整，合并了原Type+Source的职责
- 新Type定义: 0-普通单聊, 1-普通群聊, 2-公告群聊, 3-班级群聊(新增), 4-系统单聊(新增)
- Source字段废弃，不再使用，接口仍返回但固定为0
- SourceID字段用于关联业务数据: 班级群聊存班级ID，系统单聊存系统账号类型ID
- 移除id字段from AppMemberResponse，成员操作改用userId
- 群详情接口返回结构改用AppConversationResponse
- 新增通过roomBareJid获取群详情接口
- 新增获取社区详情接口
