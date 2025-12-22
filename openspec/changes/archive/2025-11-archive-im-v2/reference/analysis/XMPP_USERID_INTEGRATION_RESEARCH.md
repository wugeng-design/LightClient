# XMPP与业务系统UserId集成调研报告

> **调研目标**: 确定AriseEdx业务系统的数字userId能否直接用作XMPP JID，避免维护映射表
> **调研时间**: 2025-11-20
> **结论**: ✅ 可以直接使用，无需映射

---

## 📋 目录

1. [核心问题](#核心问题)
2. [AriseEdx现状](#ariseedx现状)
3. [XMPP JID规范调研](#xmpp-jid规范调研)
4. [ejabberd外部认证调研](#ejabberd外部认证调研)
5. [集成方案](#集成方案)
6. [实施建议](#实施建议)

---

## 核心问题

**问题**: AriseEdx业务系统和XMPP服务器是否可以使用同一套userId体系？

**背景**:
- AriseEdx使用**数字ID**作为userId（`int id`，如 `12345`）
- XMPP使用**JID**作为用户标识（`localpart@domain/resource`）
- 需要确定是否需要维护userId→JID的映射表

**意义**:
- ✅ **无映射**: 系统简单，userId和JID一一对应
- ❌ **需映射**: 增加存储成本，同步复杂度，查询开销

---

## AriseEdx现状

### 用户实体定义

**文件**: `arise_edx/lib/shared/domain/entities/user.dart`

```dart
class User extends Equatable {
  final int id;              // ⭐ 数字ID（主键）
  final String email;        // 邮箱
  final String nickname;     // 昵称
  final List<UserRole> roles; // 角色列表
  // ...
}
```

**UserId特征**:
- 类型: `int`（数字）
- 范围: 正整数（1, 2, 3, ..., 12345, ...）
- 格式: 纯数字，无特殊字符
- 唯一性: 全局唯一（数据库主键）

**示例**:
```
用户A: id = 1001
用户B: id = 1002
用户C: id = 2024
```

---

## XMPP JID规范调研

### JID结构

**标准格式**: `localpart@domain/resource`

```
示例: alice@example.com/mobile
      ^^^^^ ^^^^^^^^^^^ ^^^^^^
        |        |         |
    localpart  domain  resource

组成部分:
- localpart: 用户标识（可选，bare JID时为空）
- domain: XMPP服务器域名（必须）
- resource: 客户端资源标识（可选，bare JID时为空）
```

**Bare JID vs Full JID**:
- Bare JID: `alice@example.com`（用于标识用户）
- Full JID: `alice@example.com/mobile`（用于标识特定客户端）

### Localpart规范

**权威标准**: RFC 7622（取代了RFC 6122）

**规则**:
1. **字符集**: 必须符合 **UsernameCaseMapped profile of PRECIS IdentifierClass**（RFC 7613）
2. **禁止字符**（即使PRECIS允许，XMPP也明确禁止）:
   ```
   " (引号, U+0022)
   & (与符号, U+0026)
   ' (单引号, U+0027)
   / (斜杠, U+002F)
   : (冒号, U+003A)
   < > (尖括号, U+003C, U+003E)
   @ (at符号, U+0040)
   ```

3. **允许字符**: 包括但不限于
   - 小写字母: a-z
   - 大写字母: A-Z（会被转为小写）
   - **数字: 0-9** ✅
   - 部分符号: `-`, `_`, `.` 等

### 🎯 关键发现：纯数字Localpart

**问题**: 是否可以使用纯数字（如 `12345`）作为localpart？

**答案**: ✅ **可以**

**依据**:
1. RFC 7622明确列出了**禁止字符**列表
2. 数字 `0-9`（U+0030 - U+0039）**不在禁止列表中**
3. 规范没有要求localpart必须包含字母
4. UsernameCaseMapped profile允许数字字符

**示例合法JID**:
```
12345@example.com        ✅ 合法
1001@ariseedx.com        ✅ 合法
2024@chat.ariseedx.com   ✅ 合法
```

**参考**:
- [RFC 7622 - XMPP: Address Format](https://datatracker.ietf.org/doc/html/rfc7622)
- Section 3.3: Localpart

---

## ejabberd外部认证调研

### 外部认证机制

**ejabberd支持**: ✅ **External Authentication**

**原理**:
- ejabberd不存储用户凭证
- 认证请求委托给**外部脚本**
- 外部脚本可以查询**任意数据库**（MySQL, PostgreSQL, etc.）

**配置示例**:

```yaml
# ejabberd.yml
auth_method: external
extauth_program: "/opt/ejabberd/auth/ariseedx_auth.py"
extauth_pool_size: 3
auth_use_cache: false
```

### 外部认证脚本协议

**通信方式**: stdin/stdout（标准输入输出）

**请求格式**（ejabberd → 脚本）:
```
auth:<username>:<server>:<password>
```

**响应格式**（脚本 → ejabberd）:
```
1  # 成功
0  # 失败
```

**其他命令**:
- `isuser:<username>:<server>` - 检查用户是否存在
- `setpass:<username>:<server>:<password>` - 修改密码（可选）

### AriseEdx外部认证脚本示例

**文件**: `ariseedx_auth.py`

```python
#!/usr/bin/env python3
import sys
import psycopg2  # 或 mysql.connector

# 连接AriseEdx数据库
conn = psycopg2.connect(
    host="localhost",
    database="ariseedx",
    user="ariseedx_user",
    password="password"
)

def authenticate(user_id, server, password):
    """
    验证用户
    - user_id: 数字ID（如 "12345"）
    - server: XMPP域名（如 "chat.ariseedx.com"）
    - password: 用户密码
    """
    cursor = conn.cursor()

    # 查询AriseEdx users表
    cursor.execute(
        "SELECT id FROM users WHERE id = %s AND password = crypt(%s, password) AND active = true",
        (int(user_id), password)
    )

    result = cursor.fetchone()
    cursor.close()

    return result is not None

def is_user(user_id, server):
    """
    检查用户是否存在
    """
    cursor = conn.cursor()
    cursor.execute(
        "SELECT id FROM users WHERE id = %s AND active = true",
        (int(user_id),)
    )
    result = cursor.fetchone()
    cursor.close()
    return result is not None

# 主循环
while True:
    try:
        data = sys.stdin.readline().strip()
        if not data:
            break

        parts = data.split(':')
        command = parts[0]

        if command == 'auth' and len(parts) == 4:
            user_id, server, password = parts[1], parts[2], parts[3]
            success = authenticate(user_id, server, password)
            sys.stdout.write('1\n' if success else '0\n')
            sys.stdout.flush()

        elif command == 'isuser' and len(parts) == 3:
            user_id, server = parts[1], parts[2]
            exists = is_user(user_id, server)
            sys.stdout.write('1\n' if exists else '0\n')
            sys.stdout.flush()

        else:
            sys.stdout.write('0\n')
            sys.stdout.flush()

    except Exception as e:
        sys.stdout.write('0\n')
        sys.stdout.flush()
```

### 外部认证优势

| 特性 | 说明 | 价值 |
|------|------|------|
| **单一数据源** | 用户数据只存在AriseEdx数据库 | 避免数据不一致 |
| **无需同步** | ejabberd实时查询AriseEdx数据库 | 简化架构 |
| **统一认证** | 使用AriseEdx的密码策略 | 用户体验一致 |
| **灵活扩展** | 可加入额外业务逻辑（角色检查等） | 满足复杂需求 |

### 参考文档

- [ejabberd Authentication Guide](https://docs.ejabberd.im/admin/configuration/authentication/)
- [ejabberd External Auth Scripts](https://www.ejabberd.im/extauth/index.html)

---

## 集成方案

### ✅ 推荐方案：直接使用数字ID，无映射

**架构图**:

```
┌─────────────────────────────────────────────────────────────┐
│                    AriseEdx应用                              │
│                                                             │
│  ┌──────────────┐                                           │
│  │ User Entity  │                                           │
│  │  id: 12345   │                                           │
│  └──────┬───────┘                                           │
│         │                                                   │
│         ▼                                                   │
│  ┌──────────────┐      构造JID                              │
│  │ IM Module    │──────────────────┐                        │
│  └──────────────┘                  │                        │
│                                    │                        │
└────────────────────────────────────┼────────────────────────┘
                                     │
                                     ▼
                JID: "12345@chat.ariseedx.com"
                                     │
                                     │ XMPP消息
                                     ▼
┌─────────────────────────────────────────────────────────────┐
│                  ejabberd XMPP服务器                         │
│                                                             │
│  ┌──────────────────────────────────────┐                  │
│  │    External Auth Script              │                  │
│  │                                      │                  │
│  │  auth:12345:chat.ariseedx.com:pwd    │                  │
│  │         ▼                            │                  │
│  │  查询AriseEdx数据库                   │                  │
│  │  SELECT * FROM users WHERE id=12345  │                  │
│  │         ▼                            │                  │
│  │  返回: 1 (成功) 或 0 (失败)           │                  │
│  └──────────────────────────────────────┘                  │
│                                                             │
└─────────────────────────────────────────────────────────────┘
                                     ▲
                                     │
                                     │ SQL查询
                                     ▼
┌─────────────────────────────────────────────────────────────┐
│                 AriseEdx数据库（PostgreSQL）                 │
│                                                             │
│  users表:                                                   │
│  ┌────┬───────┬──────────┬──────────┬────────┐             │
│  │ id │ email │ nickname │ password │ active │             │
│  ├────┼───────┼──────────┼──────────┼────────┤             │
│  │1001│...    │ Alice    │ hash...  │ true   │             │
│  │1002│...    │ Bob      │ hash...  │ true   │             │
│  │12345...    │ Charlie  │ hash...  │ true   │             │
│  └────┴───────┴──────────┴──────────┴────────┘             │
│                                                             │
└─────────────────────────────────────────────────────────────┘
```

### 数据流

#### 1. 用户登录流程

```
1. 用户在AriseEdx应用登录
   - 输入邮箱/密码
   - 获取User实体（id: 12345）

2. IM模块初始化
   - 构造JID: "12345@chat.ariseedx.com"
   - 连接ejabberd服务器

3. ejabberd认证
   - 调用外部脚本: auth:12345:chat.ariseedx.com:password
   - 脚本查询AriseEdx数据库
   - 返回认证结果

4. 连接成功
   - 用户上线
   - 可以收发消息
```

#### 2. 发送消息流程

```
用户A (id: 1001) 给用户B (id: 1002) 发消息:

1. AriseEdx应用
   - 知道目标用户的userId: 1002
   - 构造目标JID: "1002@chat.ariseedx.com"

2. 发送消息
   - From: 1001@chat.ariseedx.com
   - To: 1002@chat.ariseedx.com
   - Body: "Hello"

3. ejabberd路由
   - 查找用户1002是否在线
   - 投递消息

4. AriseEdx应用接收
   - 解析From JID: "1001@chat.ariseedx.com"
   - 提取userId: 1001
   - 查询用户信息（昵称、头像等）
```

### JID构造和解析

**辅助类**: `JidHelper`（已在im_v2中实现）

```dart
// arise_edx/lib/features/im_v2/core/helpers/jid_helper.dart

class JidHelper {
  /// 从业务userId构造Bare JID
  ///
  /// [userId] 业务系统的数字ID
  /// [domain] XMPP服务器域名
  ///
  /// Returns: "12345@chat.ariseedx.com"
  static String fromUserId(int userId, String domain) {
    return '$userId@$domain';
  }

  /// 从JID提取业务userId
  ///
  /// [jid] 可以是bare JID或full JID
  ///
  /// Returns: 12345
  static int? toUserId(String jid) {
    final bareJid = toBareJid(jid);
    final localpart = bareJid.split('@').first;
    return int.tryParse(localpart);
  }

  /// 验证JID格式
  static bool isValidJid(String jid) {
    // 检查格式: localpart@domain 或 localpart@domain/resource
    final pattern = RegExp(r'^[^@/]+@[^@/]+(/[^@/]+)?$');
    return pattern.hasMatch(jid);
  }
}
```

**使用示例**:

```dart
// 登录时构造JID
final user = await authRepository.getCurrentUser();
final jid = JidHelper.fromUserId(user.id, 'chat.ariseedx.com');
// jid = "12345@chat.ariseedx.com"

await xmppConnection.connect(
  jid: jid,
  password: password,
);

// 接收消息时解析userId
void onMessageReceived(ParsedMessage msg) {
  final senderId = JidHelper.toUserId(msg.fromJid);
  // senderId = 12345

  final sender = await userRepository.getUserById(senderId);
  // 显示发送者昵称、头像
}
```

### 配置管理

**ImConfig**: 统一管理XMPP域名

```dart
// arise_edx/lib/features/im_v2/core/config/im_config.dart

class ImConfig {
  // XMPP服务器域名（环境变量）
  static const xmppDomain = String.fromEnvironment(
    'XMPP_DOMAIN',
    defaultValue: 'chat.ariseedx.com', // 开发环境默认值
  );

  // 从userId构造JID
  static String buildJid(int userId) {
    return JidHelper.fromUserId(userId, xmppDomain);
  }
}
```

**环境配置**:

```bash
# 开发环境
flutter run --dart-define=XMPP_DOMAIN=chat.dev.ariseedx.com

# 生产环境
flutter build apk --dart-define=XMPP_DOMAIN=chat.ariseedx.com
```

---

## 实施建议

### 阶段1: ejabberd服务器配置（DevOps负责）

**任务**:
1. 安装ejabberd服务器
2. 配置域名: `chat.ariseedx.com`
3. 编写外部认证脚本（Python/Node.js）
4. 配置ejabberd使用外部认证
5. 开放防火墙端口（5222: 客户端连接，5280: HTTP API）

**配置文件**: `ejabberd.yml`

```yaml
hosts:
  - "chat.ariseedx.com"

# 外部认证
auth_method: external
extauth_program: "/opt/ejabberd/auth/ariseedx_auth.py"
extauth_pool_size: 3
auth_use_cache: false

# 监听端口
listen:
  -
    port: 5222
    module: ejabberd_c2s
    max_stanza_size: 262144
    shaper: c2s_shaper
    access: c2s
  -
    port: 5280
    module: ejabberd_http
    request_handlers:
      "/api": mod_http_api

# 模块
modules:
  mod_carbons: {}       # 多设备同步
  mod_mam: {}           # 消息归档
  mod_roster: {}        # 好友列表
  mod_ping: {}          # 心跳
  mod_disco: {}         # 服务发现
  mod_vcard: {}         # 用户信息
```

**外部认证脚本**（参考上面的Python示例）

### 阶段2: AriseEdx应用集成（你负责）

**任务**:
1. 配置XMPP域名（ImConfig）
2. 使用JidHelper构造/解析JID
3. 连接ejabberd使用数字ID作为localpart
4. 测试登录、发送/接收消息

**修改点**:

**1. ImConfig添加域名配置**（已有，只需确认）

```dart
// arise_edx/lib/features/im_v2/core/config/im_config.dart

class ImConfig {
  static const xmppDomain = String.fromEnvironment(
    'XMPP_DOMAIN',
    defaultValue: 'chat.ariseedx.com',
  );

  static String buildJid(int userId) => '$userId@$xmppDomain';
  static int? parseUserId(String jid) => JidHelper.toUserId(jid);
}
```

**2. ConnectUseCase使用数字ID**

```dart
// arise_edx/lib/features/im_v2/domain/usecases/connect_usecase.dart

class ConnectUseCase {
  final ImRepository _imRepository;
  final AuthRepository _authRepository;

  Future<Result<void>> execute() async {
    // 1. 获取当前用户
    final user = await _authRepository.getCurrentUser();

    // 2. 构造JID（使用数字ID）
    final jid = ImConfig.buildJid(user.id);
    // jid = "12345@chat.ariseedx.com"

    // 3. 连接
    return await _imRepository.connect(
      jid: jid,
      password: user.xmppPassword, // 需要添加xmpp密码字段
    );
  }
}
```

**3. 消息接收时解析userId**

```dart
// arise_edx/lib/features/im_v2/domain/processors/message_processor.dart

class MessageProcessor {
  List<ImEvent> process(ParsedMessage stanza) {
    // 解析发送者userId
    final senderId = ImConfig.parseUserId(stanza.fromJid);
    if (senderId == null) {
      // 无效JID，跳过
      return [];
    }

    // 创建消息事件
    return [
      MessageReceived(
        messageId: stanza.messageId,
        fromUserId: senderId,  // ⭐ 业务userId
        body: stanza.body,
        timestamp: stanza.timestamp,
      ),
    ];
  }
}
```

### 阶段3: 用户密码管理

**问题**: XMPP需要单独的密码还是复用业务密码？

**方案A**: 复用业务密码 ⭐ 推荐

```dart
// User实体不需要修改
// 外部认证脚本直接验证AriseEdx的密码hash

优点:
- 用户体验好（同一个密码）
- 实现简单
- 无需额外存储

缺点:
- XMPP密码泄露会影响业务账号
```

**方案B**: 独立XMPP密码

```dart
// User实体添加字段
class User {
  final int id;
  final String password;      // 业务密码
  final String xmppPassword;  // XMPP密码（自动生成）
}

优点:
- 隔离风险
- 可以独立重置XMPP密码

缺点:
- 需要额外存储
- 用户不知道XMPP密码（需要自动管理）
```

**推荐**: 使用**方案A**（复用业务密码），ejabberd外部认证脚本验证AriseEdx的密码hash

### 阶段4: 测试验证

**测试清单**:

- [ ] **JID构造测试**
  ```dart
  test('fromUserId constructs valid JID', () {
    final jid = ImConfig.buildJid(12345);
    expect(jid, equals('12345@chat.ariseedx.com'));
  });
  ```

- [ ] **JID解析测试**
  ```dart
  test('parseUserId extracts user ID from JID', () {
    final userId = ImConfig.parseUserId('12345@chat.ariseedx.com');
    expect(userId, equals(12345));
  });
  ```

- [ ] **连接测试**（集成测试）
  - 使用真实userId登录
  - 验证连接成功
  - 验证在线状态

- [ ] **消息测试**（集成测试）
  - 用户A (id: 1001) 发送消息给用户B (id: 1002)
  - 验证消息送达
  - 验证发送者ID正确解析

- [ ] **边界情况测试**
  - 无效JID（非数字localpart）
  - 不存在的userId
  - JID格式错误

---

## 总结

### ✅ 核心结论

1. **XMPP JID可以使用纯数字localpart** ✅
   - RFC 7622没有禁止
   - AriseEdx的数字ID（如 `12345`）完全合规

2. **ejabberd支持外部认证** ✅
   - 可以查询AriseEdx数据库
   - 无需在ejabberd中存储用户

3. **不需要映射表** ✅
   - 直接使用 `userId@domain` 作为JID
   - 架构简单，无同步问题

### 🎯 推荐方案

**直接使用数字ID，无映射**

```
业务系统userId: 12345
      ↓
XMPP JID: 12345@chat.ariseedx.com
      ↓
ejabberd外部认证 → 查询AriseEdx数据库
```

### 📊 方案对比

| 方案 | 优点 | 缺点 | 推荐度 |
|------|------|------|--------|
| **直接使用数字ID** | 简单、无同步、无存储开销 | 无 | ⭐⭐⭐⭐⭐ |
| **维护映射表** | JID可自定义 | 复杂、存储开销、同步问题 | ⭐ |
| **使用邮箱作localpart** | 可读性好 | 邮箱可能变更、隐私问题 | ⭐⭐ |

### 📝 实施检查清单

- [ ] **ejabberd配置**（DevOps）
  - [ ] 安装ejabberd
  - [ ] 配置域名 `chat.ariseedx.com`
  - [ ] 编写外部认证脚本
  - [ ] 测试认证流程

- [ ] **AriseEdx应用集成**（你）
  - [ ] ImConfig配置XMPP域名
  - [ ] JidHelper构造/解析JID
  - [ ] ConnectUseCase使用数字ID
  - [ ] 消息处理解析userId
  - [ ] 单元测试
  - [ ] 集成测试

- [ ] **文档更新**
  - [ ] 更新PHASE_11_IMPLEMENTATION_PLAN.md（ConnectUseCase示例）
  - [ ] 更新SDK_REUSABILITY_ANALYSIS.md（移除映射相关内容）

### ⚠️ 注意事项

1. **JID小写**: XMPP服务器可能会将localpart转为小写
   - 数字不受影响
   - 如果将来支持字母localpart，需注意大小写

2. **域名配置**:
   - 开发环境: `chat.dev.ariseedx.com`
   - 生产环境: `chat.ariseedx.com`
   - 使用环境变量区分

3. **密码管理**:
   - 推荐复用业务密码（方案A）
   - 外部认证脚本验证密码hash

4. **性能优化**:
   - ejabberd外部认证脚本使用连接池
   - 考虑启用auth_cache（短期缓存）

---

## 参考资料

### XMPP规范
- [RFC 7622 - XMPP: Address Format](https://datatracker.ietf.org/doc/html/rfc7622)
- [RFC 7613 - PRECIS: UsernameCaseMapped](https://datatracker.ietf.org/doc/html/rfc7613)
- [XEP-0029: Definition of Jabber Identifiers](https://xmpp.org/extensions/xep-0029.html)

### ejabberd文档
- [ejabberd Authentication Guide](https://docs.ejabberd.im/admin/configuration/authentication/)
- [ejabberd External Auth Scripts](https://www.ejabberd.im/extauth/index.html)

### 代码参考
- `arise_edx/lib/features/im_v2/core/helpers/jid_helper.dart` - JID工具类
- `arise_edx/lib/features/im_v2/core/config/im_config.dart` - IM配置

---

**文档维护**: 此文档应在以下情况更新:
- ejabberd服务器配置完成后
- 外部认证脚本实现后
- 集成测试完成后
- 发现新的技术限制时
