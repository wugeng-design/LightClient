# XMPP 内容审核与敏感词过滤方案

> 适用于 AriseEdx IM 功能的内容安全方案

---

## 一、方案概述

### 1.1 审核层级

```
┌─────────────────────────────────────────────────────────┐
│                     内容审核架构                         │
├─────────────────────────────────────────────────────────┤
│                                                         │
│  ┌─────────┐    ┌─────────────┐    ┌─────────────────┐ │
│  │ 客户端  │───▶│  ejabberd   │───▶│  审核服务       │ │
│  │ 预检查  │    │  Hook拦截   │    │  (异步/同步)    │ │
│  └─────────┘    └─────────────┘    └─────────────────┘ │
│       │               │                    │           │
│       ▼               ▼                    ▼           │
│  ┌─────────┐    ┌─────────────┐    ┌─────────────────┐ │
│  │本地词库 │    │ 服务端词库  │    │ AI/第三方API   │ │
│  │ 快速过滤│    │ 精确匹配    │    │ 深度审核       │ │
│  └─────────┘    └─────────────┘    └─────────────────┘ │
│                                                         │
└─────────────────────────────────────────────────────────┘
```

### 1.2 处理策略

| 策略 | 适用场景 | 优点 | 缺点 |
|------|----------|------|------|
| **同步拦截** | 高风险词（涉政/涉黄） | 即时阻断 | 影响发送体验 |
| **异步审核** | 中低风险内容 | 不影响体验 | 可能已被查看 |
| **客户端预检** | 常见敏感词 | 减少服务端压力 | 词库易被绕过 |

---

## 二、ejabberd 服务端方案

### 2.1 方案 A：ejabberd Hook 模块（推荐）

创建自定义 ejabberd 模块，在消息路由前拦截检查。

**文件**: `mod_content_filter.erl`

```erlang
-module(mod_content_filter).
-behaviour(gen_mod).

-export([start/2, stop/1, depends/2, mod_options/1, mod_doc/0]).
-export([filter_packet/1]).

-include("xmpp.hrl").
-include("logger.hrl").

start(Host, _Opts) ->
    ejabberd_hooks:add(user_send_packet, Host, ?MODULE, filter_packet, 50),
    ok.

stop(Host) ->
    ejabberd_hooks:delete(user_send_packet, Host, ?MODULE, filter_packet, 50),
    ok.

%% 消息过滤主逻辑
filter_packet({#message{body = Body} = Pkt, State} = Acc) ->
    case check_content(Body) of
        {ok, safe} ->
            Acc;
        {ok, warning, Reason} ->
            %% 记录告警，但允许发送
            log_warning(Pkt, Reason),
            Acc;
        {error, blocked, Reason} ->
            %% 阻止发送，返回错误
            log_blocked(Pkt, Reason),
            {stop, {drop, State}}
    end;
filter_packet(Acc) ->
    Acc.

%% 内容检查
check_content([]) -> {ok, safe};
check_content(Body) ->
    Text = extract_text(Body),
    case call_filter_api(Text) of
        {ok, Result} -> Result;
        {error, _} -> {ok, safe}  % API 失败时放行
    end.

%% 调用外部审核 API
call_filter_api(Text) ->
    URL = get_filter_api_url(),
    Body = jsx:encode(#{<<"text">> => Text}),
    case httpc:request(post, {URL, [], "application/json", Body},
                       [{timeout, 1000}], []) of
        {ok, {{_, 200, _}, _, RespBody}} ->
            parse_response(RespBody);
        _ ->
            {error, api_failed}
    end.
```

**ejabberd.yml 配置**:

```yaml
modules:
  mod_content_filter:
    filter_api_url: "http://localhost:8080/api/content/check"
    block_categories:
      - political
      - porn
      - violence
    warn_categories:
      - ad
      - abuse
```

### 2.2 方案 B：HTTP API 钩子

ejabberd 支持通过 HTTP API 回调外部服务：

**ejabberd.yml 配置**:

```yaml
modules:
  mod_http_api: {}

api_permissions:
  "content filter":
    who: all
    what:
      - send_message_hook

# 或使用 mod_http_upload 的 external_service 模式
```

---

## 三、独立审核服务方案

### 3.1 服务架构

```
┌──────────────────────────────────────────────────────────┐
│                    内容审核微服务                         │
├──────────────────────────────────────────────────────────┤
│                                                          │
│  ┌─────────────┐     ┌─────────────┐     ┌────────────┐ │
│  │  HTTP API   │────▶│  审核引擎   │────▶│  词库管理  │ │
│  │  /check     │     │             │     │            │ │
│  └─────────────┘     └─────────────┘     └────────────┘ │
│         │                   │                   │       │
│         ▼                   ▼                   ▼       │
│  ┌─────────────┐     ┌─────────────┐     ┌────────────┐ │
│  │   Redis     │     │ 第三方 API  │     │  PostgreSQL│ │
│  │  (缓存)     │     │ (可选)      │     │  (记录)    │ │
│  └─────────────┘     └─────────────┘     └────────────┘ │
│                                                          │
└──────────────────────────────────────────────────────────┘
```

### 3.2 审核服务 API 设计

**POST /api/content/check**

请求：
```json
{
  "text": "消息内容",
  "user_id": "user123",
  "room_jid": "class_001@conference.example.com",
  "message_type": "groupchat"
}
```

响应：
```json
{
  "safe": false,
  "action": "block",         // block | warn | pass
  "category": "political",   // 违规类别
  "matched_words": ["xxx"],  // 命中的敏感词
  "suggestion": "替换后的内容" // 可选：替换建议
}
```

### 3.3 Python 实现示例

```python
# content_filter_service.py
from flask import Flask, request, jsonify
import re
from typing import List, Tuple
import redis

app = Flask(__name__)
redis_client = redis.Redis(host='localhost', port=6379, db=0)

# 敏感词分类
SENSITIVE_WORDS = {
    'political': ['词1', '词2'],      # 涉政
    'porn': ['词3', '词4'],           # 涉黄
    'violence': ['词5', '词6'],       # 暴力
    'ad': ['词7', '词8'],             # 广告
    'abuse': ['词9', '词10'],         # 辱骂
}

# 处理策略
ACTIONS = {
    'political': 'block',
    'porn': 'block',
    'violence': 'block',
    'ad': 'warn',
    'abuse': 'warn',
}

class ContentFilter:
    def __init__(self):
        self._build_pattern()

    def _build_pattern(self):
        """构建正则匹配模式（支持变体）"""
        self.patterns = {}
        for category, words in SENSITIVE_WORDS.items():
            # 添加常见变体处理
            variants = []
            for word in words:
                # 原词
                variants.append(word)
                # 空格分隔变体
                variants.append(r'\s*'.join(list(word)))
                # 特殊符号替换变体
                variants.append(self._add_symbol_variants(word))

            pattern = '|'.join(variants)
            self.patterns[category] = re.compile(pattern, re.IGNORECASE)

    def _add_symbol_variants(self, word: str) -> str:
        """处理符号替换变体，如 "敏感" -> "敏*感" """
        return r'[\s\*\.\-_]*'.join(list(word))

    def check(self, text: str) -> Tuple[bool, str, List[str]]:
        """
        检查文本
        返回: (是否安全, 动作, 命中词列表)
        """
        if not text:
            return True, 'pass', []

        # 预处理：去除特殊字符干扰
        clean_text = self._preprocess(text)

        for category, pattern in self.patterns.items():
            matches = pattern.findall(clean_text)
            if matches:
                action = ACTIONS.get(category, 'warn')
                return False, action, matches

        return True, 'pass', []

    def _preprocess(self, text: str) -> str:
        """预处理文本，去除干扰字符"""
        # 去除零宽字符
        text = re.sub(r'[\u200b-\u200f\u2028-\u202f]', '', text)
        # 全角转半角
        text = self._full_to_half(text)
        return text

    def _full_to_half(self, text: str) -> str:
        """全角转半角"""
        result = []
        for char in text:
            code = ord(char)
            if 0xFF01 <= code <= 0xFF5E:
                result.append(chr(code - 0xFEE0))
            elif code == 0x3000:
                result.append(' ')
            else:
                result.append(char)
        return ''.join(result)

filter_instance = ContentFilter()

@app.route('/api/content/check', methods=['POST'])
def check_content():
    data = request.json
    text = data.get('text', '')
    user_id = data.get('user_id', '')

    # 检查缓存（相同内容不重复检查）
    cache_key = f"content_check:{hash(text)}"
    cached = redis_client.get(cache_key)
    if cached:
        return jsonify(eval(cached))

    # 执行检查
    safe, action, matched = filter_instance.check(text)

    result = {
        'safe': safe,
        'action': action,
        'matched_words': matched,
        'category': '' if safe else 'detected'
    }

    # 缓存结果（5分钟）
    redis_client.setex(cache_key, 300, str(result))

    # 记录违规日志
    if not safe:
        log_violation(user_id, text, matched, action)

    return jsonify(result)

def log_violation(user_id: str, text: str, matched: List[str], action: str):
    """记录违规日志到数据库"""
    # TODO: 写入 PostgreSQL
    print(f"[VIOLATION] user={user_id}, action={action}, matched={matched}")

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=8080)
```

---

## 四、客户端预检方案

### 4.1 本地敏感词库

在客户端维护一个轻量级敏感词库，用于发送前预检。

**文件**: `lib/features/im_v2/data/services/content_filter_service.dart`

```dart
/// 内容过滤服务
class ContentFilterService {
  static ContentFilterService? _instance;

  // 本地敏感词库（加密存储，定期从服务器更新）
  Set<String> _sensitiveWords = {};

  // 正则模式
  final List<RegExp> _patterns = [];

  static ContentFilterService get instance {
    _instance ??= ContentFilterService._();
    return _instance!;
  }

  ContentFilterService._() {
    _initDefaultPatterns();
  }

  void _initDefaultPatterns() {
    // 基础违规模式
    _patterns.addAll([
      // URL 检测（防止钓鱼链接）
      RegExp(r'https?://[^\s]+', caseSensitive: false),
      // 手机号检测
      RegExp(r'1[3-9]\d{9}'),
      // 连续重复字符（可能是刷屏）
      RegExp(r'(.)\1{9,}'),
    ]);
  }

  /// 从服务器更新词库
  Future<void> updateWordList() async {
    try {
      // TODO: 从服务器获取加密词库
      // final response = await _api.getSensitiveWords();
      // _sensitiveWords = decrypt(response.words);
    } catch (e) {
      // 更新失败，使用本地缓存
    }
  }

  /// 检查内容
  ContentCheckResult check(String text) {
    if (text.isEmpty) {
      return ContentCheckResult.safe();
    }

    // 1. 检查敏感词
    for (final word in _sensitiveWords) {
      if (text.contains(word)) {
        return ContentCheckResult(
          safe: false,
          action: FilterAction.warn,
          reason: '包含敏感词',
        );
      }
    }

    // 2. 检查正则模式
    for (final pattern in _patterns) {
      if (pattern.hasMatch(text)) {
        return ContentCheckResult(
          safe: false,
          action: FilterAction.warn,
          reason: '内容格式异常',
        );
      }
    }

    return ContentCheckResult.safe();
  }

  /// 替换敏感词为 ***
  String mask(String text) {
    var result = text;
    for (final word in _sensitiveWords) {
      result = result.replaceAll(word, '*' * word.length);
    }
    return result;
  }
}

/// 检查结果
class ContentCheckResult {
  final bool safe;
  final FilterAction action;
  final String? reason;

  ContentCheckResult({
    required this.safe,
    this.action = FilterAction.pass,
    this.reason,
  });

  factory ContentCheckResult.safe() => ContentCheckResult(safe: true);
}

enum FilterAction {
  pass,   // 通过
  warn,   // 警告（允许发送，但记录）
  block,  // 阻止
}
```

### 4.2 发送前检查

**文件**: `lib/features/im_v2/data/coordinators/send_coordinator.dart`

```dart
/// 在发送消息前增加内容检查
Future<void> sendMessage(String text, String toJid) async {
  // 1. 客户端预检
  final checkResult = ContentFilterService.instance.check(text);

  if (!checkResult.safe) {
    switch (checkResult.action) {
      case FilterAction.block:
        throw ContentBlockedException(checkResult.reason ?? '内容包含违规信息');
      case FilterAction.warn:
        // 记录但继续发送
        _logWarning(text, checkResult.reason);
        break;
      case FilterAction.pass:
        break;
    }
  }

  // 2. 正常发送
  await _xmppConnection.sendMessage(text, toJid);
}
```

---

## 五、告警与管理后台

### 5.1 告警通知

```dart
/// 敏感词告警通知
class ContentAlertService {
  /// 发送告警到管理后台
  Future<void> sendAlert({
    required String userId,
    required String content,
    required String matchedWord,
    required String roomJid,
  }) async {
    await _api.post('/admin/alerts/content', {
      'user_id': userId,
      'content': content,
      'matched_word': matchedWord,
      'room_jid': roomJid,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }
}
```

### 5.2 管理后台功能

| 功能 | 说明 |
|------|------|
| 敏感词库管理 | 添加/删除/分类敏感词 |
| 违规记录查看 | 按用户/时间/类型查看违规记录 |
| 用户处罚 | 禁言/封号/警告 |
| 消息撤回 | 管理员可撤回违规消息 |
| 统计报表 | 违规趋势、高频词统计 |

---

## 六、第三方审核服务（可选）

### 6.1 阿里云内容安全

```python
# 阿里云内容安全 API
from aliyunsdkcore.client import AcsClient
from aliyunsdkgreen.request.v20180509 import TextScanRequest

def check_with_aliyun(text: str) -> dict:
    client = AcsClient(ACCESS_KEY_ID, ACCESS_KEY_SECRET, 'cn-shanghai')

    request = TextScanRequest.TextScanRequest()
    request.set_content({
        "scenes": ["antispam"],
        "tasks": [{"content": text}]
    })

    response = client.do_action_with_exception(request)
    return json.loads(response)
```

### 6.2 腾讯云文本安全

```python
# 腾讯云文本安全 API
from tencentcloud.tms.v20201229 import tms_client, models

def check_with_tencent(text: str) -> dict:
    client = tms_client.TmsClient(cred, "ap-guangzhou")

    req = models.TextModerationRequest()
    req.Content = base64.b64encode(text.encode()).decode()

    resp = client.TextModeration(req)
    return resp
```

---

## 七、实施建议

### 7.1 分阶段实施

| 阶段 | 内容 | 优先级 |
|------|------|--------|
| Phase 1 | 客户端基础预检 + 服务端词库匹配 | P0 |
| Phase 2 | 举报功能 + 管理后台 | P1 |
| Phase 3 | 接入第三方 AI 审核 | P2 |

### 7.2 词库来源

1. **开源词库**：https://github.com/fighting41love/funNLP
2. **行业词库**：教育行业特定敏感词
3. **自定义词库**：根据运营反馈持续更新

### 7.3 性能优化

- 使用 AC 自动机或 Trie 树优化匹配性能
- 高频词结果缓存
- 异步处理非关键审核

---

## 八、合规要求

| 法规 | 要求 |
|------|------|
| 《网络安全法》 | 建立内容审核机制 |
| 《互联网信息服务管理办法》 | 发现违法信息应立即删除 |
| App Store 4.2 | 用户生成内容需有过滤机制 |
| Google Play | UGC 应用需内容审核 |

---

## 九、文件清单

实施此方案需创建/修改的文件：

```
# 客户端
lib/features/im_v2/data/services/
├── content_filter_service.dart    # 内容过滤服务
└── content_alert_service.dart     # 告警服务

# 服务端（ejabberd 模块）
ejabberd_modules/
└── mod_content_filter.erl         # ejabberd Hook 模块

# 独立审核服务
content_filter_service/
├── app.py                         # Flask 服务
├── filter_engine.py               # 过滤引擎
├── word_list/                     # 词库目录
│   ├── political.txt
│   ├── porn.txt
│   └── ...
└── requirements.txt
```
