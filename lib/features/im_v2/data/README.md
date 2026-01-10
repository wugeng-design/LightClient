# IM Data Layer

IM 模块数据层，采用混合分层架构。

## 目录结构

```
data/
├── repositories/        [公开] Repository 实现
├── adapters/            [公开] Domain 适配器
├── module/              [公开] 模块管理入口
│
├── protocol/            [内部] XMPP 协议处理
├── features/            [内部] 业务功能
├── infrastructure/      [内部] 基础设施
│
├── mappers/             [内部] 数据映射
└── models/              [内部] 数据模型
```

## 公开 API

外部代码只应导入以下内容：

```dart
// Repository 实现（供 DI 绑定）
import 'data/repositories/...';

// Domain 适配器
import 'data/adapters/...';

// 模块管理器
import 'data/module/im_module_manager.dart';
```

## 依赖方向

```
repositories/  ──┐
adapters/     ───┼──→  features/  ──→  protocol/  ──→  infrastructure/
module/       ──┘          │              │
                           └──→  mappers/models/  ←──┘
```

## 层级说明

| 层级 | 目录 | 职责 |
|------|------|------|
| 公开层 | repositories/, adapters/, module/ | 对外接口实现 |
| 业务层 | features/ | 领域业务逻辑 |
| 协议层 | protocol/ | XMPP 协议处理 |
| 基础设施 | infrastructure/ | 数据库、连接、存储 |
