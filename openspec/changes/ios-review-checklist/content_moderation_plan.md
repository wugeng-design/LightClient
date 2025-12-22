# IM 内容审核方案说明

> 服务端实施文档 - 客户端无需改动

---

## 一、架构概览

```
┌─────────┐      ┌───────────┐      ┌─────────────────┐
│  客户端  │─────▶│  ejabberd │─────▶│  内容审核服务    │
└─────────┘      └───────────┘      └─────────────────┘
                       │                     │
                       │              ┌──────┴──────┐
                       ▼              ▼             ▼
                  通过才转发      本地词库       云API
                  否则拒绝       (DFA匹配)     (可选)
```

**核心原则**：所有消息必须经过服务端审核，客户端无法绑过。

---

## 二、技术选型

| 组件 | 推荐 | 备选 | 说明 |
|------|------|------|------|
| 审核服务语言 | Go | Python/Java | Go 性能最佳 |
| 匹配算法 | DFA | AC自动机 | 10万词库 <1ms |
| ejabberd对接 | HTTP回调 | Erlang模块 | HTTP更易维护 |
| 云服务 | 腾讯云 | 阿里云/网易 | 可选，提升准确率 |

---

## 三、方案对比

| 方案 | 成本 | 准确率 | 维护量 | 推荐度 |
|------|------|--------|--------|--------|
| 纯自建词库 | ¥0 | 85% | 需维护词库 | ★★★ |
| 纯云服务 | ¥1500/月 | 99% | 零维护 | ★★★★ |
| **混合模式** | ¥200/月 | 95%+ | 低 | ★★★★★ |

### 推荐：混合模式

```
本地 DFA 过滤（第一层）
    │
    ├── 命中敏感词 → 直接拦截（免费）
    │
    └── 未命中 → 可选送云审核（按量付费）
```

---

## 四、开源资源

### 词库来源

| 项目 | 地址 | 词条数 |
|------|------|--------|
| funNLP | github.com/fighting41love/funNLP | 10万+ |
| sensitive-stop-words | github.com/fwwdn/sensitive-stop-words | 2万+ |
| mgck | github.com/chason777777/mgck | 5万+ |

### 过滤库

| 语言 | 项目 | Stars |
|------|------|-------|
| Go | github.com/importcjj/sensitive | 1k+ |
| Java | github.com/houbb/sensitive-word | 3.5k+ |
| Python | github.com/observerss/textfilter | 800+ |

---

## 五、实施步骤

### Phase 1：基础过滤（1-2天）

```
1. 部署内容审核服务
   ├── 使用 Go/Python 实现 HTTP 服务
   ├── 集成 DFA 算法库
   └── 加载开源词库

2. ejabberd 配置
   └── mod_filter_external 指向审核服务

3. 测试验证
   └── 发送敏感词消息，验证拦截
```

### Phase 2：管理后台（2-3天）

```
1. 词库管理 API
   ├── 添加/删除敏感词
   ├── 分类管理（涉政/涉黄/广告等）
   └── 批量导入导出

2. 违规记录
   ├── 记录违规消息
   ├── 用户违规统计
   └── 导出报表
```

### Phase 3：云服务接入（可选，1天）

```
1. 开通腾讯云/阿里云内容安全
2. 审核服务增加云 API 调用
3. 配置混合策略
```

---

## 六、ejabberd 配置示例

```yaml
# ejabberd.yml

modules:
  mod_filter_external:
    url: "http://content-filter:8080/api/check"
    timeout: 1000  # 1秒超时
    on_error: allow  # API故障时放行
```

---

## 七、审核服务 API 规范

### 请求（ejabberd → 审核服务）

```
POST /api/check
Content-Type: application/json

{
  "from": "user1@domain.com",
  "to": "user2@domain.com",
  "body": "消息内容",
  "type": "chat"  // chat | groupchat
}
```

### 响应（审核服务 → ejabberd）

```json
// 允许发送
{
  "allow": true
}

// 拒绝发送
{
  "allow": false,
  "reason": "包含敏感词",
  "matched": ["xxx"]
}
```

---

## 八、云服务接入

### 腾讯云文本安全

- 控制台：console.cloud.tencent.com/tms
- 免费额度：1万条/月
- 计费：¥1.1/千条

### 阿里云内容安全

- 控制台：yundun.console.aliyun.com
- 免费额度：1万条/月
- 计费：¥1.5/千条

---

## 九、性能指标

| 指标 | 目标值 |
|------|--------|
| 单次检查延迟 | <10ms（本地）/ <100ms（云） |
| 词库规模 | 支持 10万+ 词条 |
| 并发能力 | 1000+ QPS（单实例） |
| 可用性 | 99.9%（API故障时放行） |

---

## 十、合规要求

| 法规 | 要求 |
|------|------|
| 《网络安全法》 | 建立内容审核机制 |
| 《互联网信息服务管理办法》 | 发现违法信息应立即删除 |
| App Store Guideline 1.2 | UGC 需有过滤机制 |
| Google Play Policy | UGC 应用需内容审核 |

---

## 十一、后续扩展

- [ ] 图片审核（OCR + 鉴黄）
- [ ] 语音审核（ASR + 文本检测）
- [ ] 用户举报功能
- [ ] 自动封禁策略
- [ ] 审核数据分析看板
