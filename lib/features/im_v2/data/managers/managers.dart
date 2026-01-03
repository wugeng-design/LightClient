/// IM 模块 Manager 层
///
/// Manager 层位于 Repository 和 Infrastructure 之间，
/// 按 XMPP 协议能力边界划分职责
///
/// 架构位置：
/// ```
/// Domain Layer
/// ┌──────────────────────────────────────────────┐
/// │  UseCase → Repository (interface)            │
/// └──────────────────────────────────────────────┘
///                     ↓ implements
/// Data Layer
/// ┌──────────────────────────────────────────────┐
/// │  Repository Impl → Manager                   │
/// │                    ├─ RosterManager          │
/// │                    ├─ MucManager             │
/// │                    ├─ MamManager             │
/// │                    ├─ ClassSyncManager       │
/// │                    └─ RetryManager           │
/// └──────────────────────────────────────────────┘
///                     ↓ uses
/// Infrastructure Layer
/// ┌──────────────────────────────────────────────┐
/// │  DAO, XmppConnection, EventBus               │
/// └──────────────────────────────────────────────┘
/// ```
///
/// 设计原则：
/// - 单一职责：每个 Manager 只处理一种 XMPP 能力
/// - 可测试：抽象接口支持 mock
/// - 可组合：DataSyncOrchestrator 协调各 Manager
/// - 可取消：支持 CancellationToken 中断
library;

export 'retry_manager.dart';
export 'roster_manager.dart';
export 'mam_manager.dart';
export 'class_sync_manager.dart';
export 'muc_manager.dart';
