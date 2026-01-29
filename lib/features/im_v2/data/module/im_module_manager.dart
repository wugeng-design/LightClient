/// IM 模块管理器
///
/// 统一管理 IM 模块所有核心组件的生命周期。
///
/// 设计目标：
/// 1. 显式的创建顺序控制
/// 2. 账号切换检测（防止使用错误账号）
/// 3. 连接状态监控
/// 4. 组件健康状态检查
/// 5. 统一的销毁顺序
///
/// 组件层级：
/// ```
/// Layer 0: 基础设施 (EventBus, Config, AppLifecycleService)
/// Layer 1: 数据层 (Database, PersistenceQueue)
/// Layer 2: 状态管理 (TransientStateManager, EventDispatcher)
/// Layer 3: 解析处理 (Parsers, Processors)
/// Layer 4: 接收层 (MessageReceiver, PresenceReceiver, IQReceiver)
/// Layer 5: 通信层 (XmppConnection, SendCoordinator, MessageSerializer)
/// Layer 6: Handler 层 (ReceiptHandler, SubscriptionHandler, TokenRefreshHandler)
/// ```
///
/// 关于 DataSyncOrchestrator：
/// - 属于"业务编排层"，不是"核心 XMPP 基础设施"
/// - 依赖很多业务组件（ClassSyncManager、API fetchers）
/// - 通过回调机制集成，而非直接管理：
///   - onConnectedCallback → DataSyncOrchestrator.startSync()
///   - onDisconnectedCallback → DataSyncOrchestrator.stopSync()
/// - 这样可以保持 ImModuleManager 聚焦于核心 XMPP 组件
///
/// 使用方式：
/// ```dart
/// final manager = ImModuleManager();
///
/// // 初始化（用户登录时）
/// await manager.initialize(ImModuleInitParams(
///   userId: 123,
///   userBareJid: 'user@domain',
///   config: imConfig,
///   databaseFactory: (userId) => createDatabase(userId),
///   connectionFactory: ({eventBus, config}) => XmppConnection(...),
///   onConnectedCallback: () => dataSyncOrchestrator.startSync(),
///   onDisconnectedCallback: () => dataSyncOrchestrator.stopSync(),
///   getImTokenCallback: () => authService.getImToken(),
/// ));
///
/// // 连接
/// await manager.connect(ImConnectParams(...));
///
/// // 断开（用户登出时）
/// await manager.shutdown();
/// ```
library;

import 'dart:async';

import 'package:whixp/whixp.dart' show Message, Presence, IQ;

import 'package:arise_edx/core/services/app_lifecycle_service.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/state/transient_state_manager.dart';
import 'package:arise_edx/features/im_v2/core/events/event_dispatcher.dart';

import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_connection.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_reconnect_manager.dart'
    show DisconnectReason;
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/message_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/presence_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/iq_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/parsers/message_parser.dart';
import 'package:arise_edx/features/im_v2/data/protocol/parsers/presence_parser.dart';
import 'package:arise_edx/features/im_v2/data/protocol/parsers/iq_parser.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/message_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/presence_processor.dart';
import 'package:arise_edx/features/im_v2/data/protocol/processors/iq_processor.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/module/handlers/receipt_handler.dart';
import 'package:arise_edx/features/im_v2/data/module/handlers/xmpp_push_handler.dart';
import 'package:arise_edx/features/im_v2/data/features/contacts/handlers/subscription_handler.dart';
import 'package:arise_edx/features/im_v2/data/module/handlers/im_token_refresh_handler.dart';
import 'package:arise_edx/features/im_v2/data/features/messaging/senders/roster_sender.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

// ===========================================================================
// 状态枚举
// ===========================================================================

/// IM 模块状态
enum ImModuleState {
  /// 未初始化
  uninitialized,

  /// 正在初始化
  initializing,

  /// 已初始化（组件就绪，但未连接）
  initialized,

  /// 正在连接
  connecting,

  /// 已连接
  connected,

  /// 正在断开
  disconnecting,

  /// 已断开（组件仍然就绪）
  disconnected,

  /// 正在关闭
  shuttingDown,

  /// 已关闭（组件已销毁）
  shutdown,

  /// 错误状态
  error,
}

// ===========================================================================
// 初始化参数
// ===========================================================================

/// IM 模块初始化参数（简化版）
///
/// 只包含业务参数，工厂在 ImModuleManager 构造时注入
class ImModuleInitParams {
  /// 业务用户 ID
  final int userId;

  /// 用户 bare JID (user@server.com)
  final String userBareJid;

  /// 数据同步启动回调（可选）
  ///
  /// 连接成功后调用，用于启动 DataSyncOrchestrator
  final Future<void> Function()? onConnectedCallback;

  /// 数据同步停止回调（可选）
  ///
  /// 断开连接时调用，用于停止 DataSyncOrchestrator
  final Future<void> Function()? onDisconnectedCallback;

  /// 检查是否是当前活跃会话（可选）
  ///
  /// 用于判断收到新消息时是否需要增加未读数。
  /// 如果用户正在查看该会话，则不增加未读数。
  final bool Function(String conversationBareJid)? isActiveConversation;

  const ImModuleInitParams({
    required this.userId,
    required this.userBareJid,
    this.onConnectedCallback,
    this.onDisconnectedCallback,
    this.isActiveConversation,
  });
}

/// 数据库依赖（由 databaseFactory 返回）
class DatabaseDependencies {
  /// 持久化队列
  final PersistenceQueue persistenceQueue;

  /// 数据库实例
  ///
  /// Phase R27: ImModuleManager 拥有并管理数据库生命周期
  /// UI 层通过 ImModuleManager.database getter 访问
  final dynamic database;  // 使用 dynamic 避免循环依赖

  /// 关闭数据库回调
  final Future<void> Function() closeDatabase;

  const DatabaseDependencies({
    required this.persistenceQueue,
    required this.database,
    required this.closeDatabase,
  });
}

/// 连接参数
class ImConnectParams {
  /// 完整 JID (user@server.com/resource)
  final String fullJid;

  /// 密码/Token
  final String password;

  /// WebSocket URL
  final String websocketUrl;

  /// 连接超时
  final Duration timeout;

  const ImConnectParams({
    required this.fullJid,
    required this.password,
    required this.websocketUrl,
    this.timeout = const Duration(seconds: 30),
  });
}

// ===========================================================================
// 健康状态
// ===========================================================================

/// IM 模块健康状态
class ImModuleHealth {
  final bool eventBusReady;
  final bool databaseReady;
  final bool persistenceQueueReady;
  final bool receiversReady;
  final bool sendCoordinatorReady;
  final bool connectionReady;
  final String? connectedJid;
  final String? error;

  const ImModuleHealth({
    this.eventBusReady = false,
    this.databaseReady = false,
    this.persistenceQueueReady = false,
    this.receiversReady = false,
    this.sendCoordinatorReady = false,
    this.connectionReady = false,
    this.connectedJid,
    this.error,
  });

  bool get isHealthy =>
      eventBusReady &&
      databaseReady &&
      persistenceQueueReady &&
      receiversReady &&
      sendCoordinatorReady;

  @override
  String toString() {
    return 'ImModuleHealth('
        'eventBus=$eventBusReady, '
        'db=$databaseReady, '
        'queue=$persistenceQueueReady, '
        'receivers=$receiversReady, '
        'sendCoordinator=$sendCoordinatorReady, '
        'connection=$connectionReady, '
        'jid=$connectedJid)';
  }
}

// ===========================================================================
// ImModuleManager
// ===========================================================================

/// 数据库工厂类型
typedef DatabaseFactory = Future<DatabaseDependencies> Function(int userId);

/// XmppConnection 工厂类型
typedef ConnectionFactory = XmppConnection Function({
  required EventBus eventBus,
  required ImConfig config,
});

/// AppLifecycleService 工厂类型（可选，用于共用全局服务）
typedef LifecycleServiceFactory = AppLifecycleService Function();

/// IM 模块管理器
///
/// 统一管理 IM 模块所有核心组件的生命周期
///
/// 设计原则：
/// - 工厂在构造时注入（Provider 层做一次）
/// - initialize/connect 只接收业务参数
/// - 核心逻辑是纯 Dart，工厂实现在 Flutter 层
class ImModuleManager {
  // =========================================================================
  // 工厂依赖（构造时注入）
  // =========================================================================

  /// 数据库工厂
  final DatabaseFactory _databaseFactory;

  /// XmppConnection 工厂
  final ConnectionFactory _connectionFactory;

  /// IM 配置
  final ImConfig _injectedConfig;

  /// 获取 IM Token 回调（用于 Token 刷新）
  final Future<String> Function()? _injectedGetImTokenCallback;

  /// 获取推送参数回调（用于 XMPP 推送注册）
  final Future<XmppPushParams?> Function()? _injectedGetPushParamsCallback;

  /// 外部注入的生命周期服务（可选，用于共用全局服务）
  final AppLifecycleService? _injectedLifecycleService;

  /// 是否拥有生命周期服务的所有权（自己创建的需要自己销毁）
  bool _ownsLifecycleService = false;

  // =========================================================================
  // 构造函数
  // =========================================================================

  /// 创建 ImModuleManager
  ///
  /// 工厂在此注入，之后 initialize/connect 只需要业务参数
  ///
  /// [databaseFactory] 数据库创建工厂（依赖 Flutter 平台）
  /// [connectionFactory] XmppConnection 创建工厂
  /// [config] IM 配置
  /// [getImTokenCallback] 获取 IM Token 的回调（可选，用于 Token 刷新）
  /// [getPushParamsCallback] 获取推送参数的回调（可选，用于 XMPP 推送注册）
  /// [lifecycleService] 外部生命周期服务（可选，不传则自己创建）
  ImModuleManager({
    required DatabaseFactory databaseFactory,
    required ConnectionFactory connectionFactory,
    required ImConfig config,
    Future<String> Function()? getImTokenCallback,
    Future<XmppPushParams?> Function()? getPushParamsCallback,
    AppLifecycleService? lifecycleService,
  })  : _databaseFactory = databaseFactory,
        _connectionFactory = connectionFactory,
        _injectedConfig = config,
        _injectedGetImTokenCallback = getImTokenCallback,
        _injectedGetPushParamsCallback = getPushParamsCallback,
        _injectedLifecycleService = lifecycleService {
    // 🔥 Phase R25: 在构造时就创建 EventBus
    // EventBus 是轻量级对象，提前创建可以让 connectionProvider 等组件
    // 在 ImModuleManager.initialize() 之前就能访问它
    _eventBus = EventBus();
    imLog('ImModuleManager 构造完成，EventBus 已就绪', tag: 'ImModule');
  }
  // =========================================================================
  // 状态
  // =========================================================================

  ImModuleState _state = ImModuleState.uninitialized;
  ImModuleState get state => _state;

  /// 当前初始化的用户 ID
  int? _currentUserId;
  int? get currentUserId => _currentUserId;

  /// 当前初始化的用户 bare JID
  String? _currentUserBareJid;
  String? get currentUserBareJid => _currentUserBareJid;

  /// 已连接的 JID
  String? _connectedJid;
  String? get connectedJid => _connectedJid;

  // =========================================================================
  // Layer 0: 基础设施
  // =========================================================================

  /// 事件总线
  EventBus? _eventBus;
  EventBus? get eventBus => _eventBus;

  /// 配置
  ImConfig? _config;
  ImConfig? get config => _config;

  /// 应用生命周期服务
  AppLifecycleService? _lifecycleService;

  /// 生命周期事件订阅
  StreamSubscription<AppLifecycleEvent>? _lifecycleSubscription;

  // =========================================================================
  // Layer 1: 数据层
  // =========================================================================

  /// 数据库实例
  ///
  /// Phase R27: ImModuleManager 拥有并管理数据库的完整生命周期
  /// - initialize() 时创建（通过 databaseFactory）
  /// - shutdown() 时关闭（通过 _closeDatabase）
  /// - UI 层通过此 getter 访问（而非独立创建）
  dynamic _database;
  dynamic get database => _database;

  /// 数据库状态流
  ///
  /// Phase R27.1: 修复状态同步问题
  /// 通知 UI 层数据库状态变化，确保 appDatabaseProvider 实时同步
  final _databaseController = StreamController<dynamic>.broadcast();
  Stream<dynamic> get databaseStream => _databaseController.stream;

  /// 持久化队列
  PersistenceQueue? _persistenceQueue;
  PersistenceQueue? get persistenceQueue => _persistenceQueue;

  /// 关闭数据库回调
  Future<void> Function()? _closeDatabase;

  // =========================================================================
  // Layer 2: 状态管理
  // =========================================================================

  /// 瞬态状态管理器
  TransientStateManager? _transientStateManager;
  TransientStateManager? get transientStateManager => _transientStateManager;

  /// 事件分发器
  EventDispatcher? _eventDispatcher;
  EventDispatcher? get eventDispatcher => _eventDispatcher;

  // =========================================================================
  // Layer 3: 解析处理层
  // =========================================================================

  MessageParser? _messageParser;
  PresenceParser? _presenceParser;
  IQParser? _iqParser;

  MessageProcessor? _messageProcessor;
  PresenceProcessor? _presenceProcessor;
  IQProcessor? _iqProcessor;

  // =========================================================================
  // Layer 4: 接收层
  // =========================================================================

  MessageReceiver? _messageReceiver;
  PresenceReceiver? _presenceReceiver;
  IQReceiver? _iqReceiver;

  MessageReceiver? get messageReceiver => _messageReceiver;
  PresenceReceiver? get presenceReceiver => _presenceReceiver;
  IQReceiver? get iqReceiver => _iqReceiver;

  // =========================================================================
  // Layer 5: 通信层
  // =========================================================================

  /// XMPP 连接
  XmppConnection? _xmppConnection;
  XmppConnection? get xmppConnection => _xmppConnection;

  /// 消息序列化器
  MessageSerializer? _messageSerializer;
  MessageSerializer? get messageSerializer => _messageSerializer;

  /// 发送协调器
  SendCoordinator? _sendCoordinator;
  SendCoordinator? get sendCoordinator => _sendCoordinator;

  // =========================================================================
  // Layer 6: Sender 和 Handler 层
  // =========================================================================

  /// Roster 发送器
  RosterSender? _rosterSender;
  RosterSender? get rosterSender => _rosterSender;

  /// 回执处理器
  ReceiptHandler? _receiptHandler;
  ReceiptHandler? get receiptHandler => _receiptHandler;

  /// 订阅请求处理器
  SubscriptionHandler? _subscriptionHandler;
  SubscriptionHandler? get subscriptionHandler => _subscriptionHandler;

  /// Token 刷新处理器
  ImTokenRefreshHandler? _tokenRefreshHandler;
  ImTokenRefreshHandler? get tokenRefreshHandler => _tokenRefreshHandler;

  /// XMPP 推送处理器 (XEP-0357)
  XmppPushHandler? _xmppPushHandler;
  XmppPushHandler? get xmppPushHandler => _xmppPushHandler;

  // =========================================================================
  // 回调
  // =========================================================================

  Future<void> Function()? _onConnectedCallback;
  Future<void> Function()? _onDisconnectedCallback;
  Future<String> Function()? _getImTokenCallback;
  bool Function(String conversationBareJid)? _isActiveConversation;

  /// 最近一次连接参数（用于 Token 刷新重连）
  ImConnectParams? _lastConnectParams;

  // =========================================================================
  // 流订阅
  // =========================================================================

  StreamSubscription<Message>? _messageSubscription;
  StreamSubscription<Presence>? _presenceSubscription;
  StreamSubscription<IQ>? _iqSubscription;
  StreamSubscription<ConnectionStateChanged>? _connectionStateSubscription;

  // =========================================================================
  // 状态流
  // =========================================================================

  final _stateController = StreamController<ImModuleState>.broadcast();
  Stream<ImModuleState> get stateStream => _stateController.stream;

  // =========================================================================
  // 初始化
  // =========================================================================

  /// 初始化 IM 模块
  ///
  /// 创建所有核心组件，但不连接
  Future<bool> initialize(ImModuleInitParams params) async {
    // 状态检查
    if (_state != ImModuleState.uninitialized &&
        _state != ImModuleState.shutdown) {
      if (_currentUserId == params.userId) {
        imLogWarn('同一用户重复初始化，跳过', tag: 'ImModule');
        return true;
      }

      imLogWarn(
        '用户切换: $_currentUserId → ${params.userId}，先关闭旧模块',
        tag: 'ImModule',
      );
      await shutdown();
    }

    _setState(ImModuleState.initializing);
    imLog('开始初始化 (userId=${params.userId})', tag: 'ImModule');

    try {
      // 保存业务参数
      _currentUserId = params.userId;
      _currentUserBareJid = params.userBareJid;
      _config = _injectedConfig; // 使用构造时注入的配置
      _onConnectedCallback = params.onConnectedCallback;
      _onDisconnectedCallback = params.onDisconnectedCallback;
      _getImTokenCallback = _injectedGetImTokenCallback; // 使用构造时注入的回调
      _isActiveConversation = params.isActiveConversation;

      // === Layer 0: 基础设施 ===
      // 🔥 Phase R25: EventBus 已在构造函数中创建，但 shutdown 后可能为 null
      if (_eventBus == null) {
        _eventBus = EventBus();
        imLog('Layer 0: 重新创建 EventBus（shutdown 后）', tag: 'ImModule');
      } else {
        imLog('Layer 0: EventBus 已就绪（构造时创建）', tag: 'ImModule');
      }

      // 使用注入的生命周期服务或创建新的
      if (_injectedLifecycleService != null) {
        _lifecycleService = _injectedLifecycleService;
        _ownsLifecycleService = false;
        imLog('Layer 0: 使用外部注入的 LifecycleService', tag: 'ImModule');
      } else {
        _lifecycleService = AppLifecycleService();
        _lifecycleService!.onLog = (msg) => imLog(msg, tag: 'ImModule');
        _lifecycleService!.start();
        _ownsLifecycleService = true;
        imLog('Layer 0: 创建并启动 LifecycleService', tag: 'ImModule');
      }

      // 订阅生命周期事件
      _lifecycleSubscription = _lifecycleService!.events.listen((event) {
        switch (event) {
          case AppResumedLifecycleEvent():
            onAppResumed(backgroundDuration: event.backgroundDuration);
          case NetworkRestoredLifecycleEvent():
            onNetworkRestored();
          case AppPausedLifecycleEvent():
          case NetworkLostLifecycleEvent():
          case AppDetachingLifecycleEvent():
            // 目前不需要处理
            break;
        }
      });

      // === Layer 1: 数据层 ===
      imLog('Layer 1: 创建数据库和持久化队列', tag: 'ImModule');
      final dbDeps = await _databaseFactory(params.userId); // 使用构造时注入的工厂
      _persistenceQueue = dbDeps.persistenceQueue;
      _database = dbDeps.database;  // Phase R27: 保存数据库引用
      _closeDatabase = dbDeps.closeDatabase;

      // Phase R27.1: 通知数据库状态变化
      _databaseController.add(_database);
      imLog('Layer 1: 数据库状态已发送到 databaseStream', tag: 'ImModule');

      // === Layer 2: 状态管理 ===
      imLog('Layer 2: 创建状态管理器', tag: 'ImModule');
      _transientStateManager = TransientStateManager();
      _eventDispatcher = EventDispatcher(
        transientState: _transientStateManager!,
        eventBus: _eventBus!,
      );

      // === Layer 3: 解析处理层 ===
      imLog('Layer 3: 创建解析器和处理器', tag: 'ImModule');
      _messageParser = MessageParser();
      _presenceParser = PresenceParser();
      _iqParser = IQParser();
      _messageProcessor = MessageProcessor(
        params.userBareJid,
        isActiveConversation: _isActiveConversation,
      );
      _presenceProcessor = PresenceProcessor();
      _iqProcessor = IQProcessor();

      // === Layer 4: 接收层 ===
      imLog('Layer 4: 创建接收器', tag: 'ImModule');
      _messageReceiver = MessageReceiver(
        parser: _messageParser!,
        processor: _messageProcessor!,
        persistenceQueue: _persistenceQueue!,
        eventDispatcher: _eventDispatcher!,
        eventBus: _eventBus!,
      );
      _presenceReceiver = PresenceReceiver(
        parser: _presenceParser!,
        processor: _presenceProcessor!,
        persistenceQueue: _persistenceQueue!,
        eventDispatcher: _eventDispatcher!,
        eventBus: _eventBus!,
      );
      _iqReceiver = IQReceiver(
        parser: _iqParser!,
        processor: _iqProcessor!,
        persistenceQueue: _persistenceQueue!,
        eventDispatcher: _eventDispatcher!,
        eventBus: _eventBus!,
      );

      _messageReceiver!.initialize();
      _presenceReceiver!.initialize();
      _iqReceiver!.initialize();

      // === Layer 5: 通信层 ===
      imLog('Layer 5: 创建通信组件', tag: 'ImModule');
      _xmppConnection = _connectionFactory( // 使用构造时注入的工厂
        eventBus: _eventBus!,
        config: _injectedConfig,
      );

      _messageSerializer = MessageSerializer();

      _sendCoordinator = SendCoordinator(
        queue: _persistenceQueue!,
        serializer: _messageSerializer!,
        send: _xmppConnection!.send,
        eventBus: _eventBus!,
        config: _injectedConfig,
        isConnectionAvailable: () => _xmppConnection?.isConnected ?? false,
        notifySendFailure: (_) {
          // 发送失败时可以触发重连
          imLogWarn('发送失败，可能需要重连', tag: 'ImModule');
        },
      );

      // === Layer 6: Sender 和 Handler 层 ===
      imLog('Layer 6: 创建 Sender 和 Handler', tag: 'ImModule');

      // RosterSender - 用于订阅管理
      _rosterSender = RosterSender(eventBus: _eventBus!);

      // ReceiptHandler - 回执处理
      _receiptHandler = ReceiptHandler(
        eventBus: _eventBus!,
        serializer: _messageSerializer!,
        send: _xmppConnection!.send,
        config: _injectedConfig,
        userBareJid: params.userBareJid, // 绑定用户，防止用户切换后处理旧用户事件
      );

      // SubscriptionHandler - 订阅请求处理
      _subscriptionHandler = SubscriptionHandler(
        eventBus: _eventBus!,
        rosterSender: _rosterSender!,
        userBareJid: params.userBareJid, // 绑定用户，防止用户切换后处理旧用户事件
      );

      // ImTokenRefreshHandler - Token 刷新处理（可选）
      // 🔧 修复：初始化时就启动监听，确保首次连接认证失败也能处理
      if (_getImTokenCallback != null) {
        _tokenRefreshHandler = ImTokenRefreshHandler(
          eventBus: _eventBus!,
          getImToken: _getImTokenCallback!,
          connect: _handleTokenRefreshConnect,
          userBareJid: params.userBareJid, // 绑定用户，防止用户切换后处理旧用户事件
        );
        _tokenRefreshHandler!.start(); // 立即启动，监听认证失败事件
      }

      // 订阅连接状态变化
      _subscribeToConnectionState();

      // 🔧 Phase R24: 数据库初始化完成，重置可用状态
      // 场景：用户切换、应用重启、数据库迁移后，确保持久化队列可以正常工作
      _persistenceQueue?.resetDatabaseAvailability();
      imLog('数据库可用状态已重置', tag: 'ImModule');

      _setState(ImModuleState.initialized);
      imLogSuccess('初始化完成', tag: 'ImModule');
      return true;
    } catch (e, stack) {
      imLogError('初始化失败', tag: 'ImModule', error: e, stackTrace: stack);
      _setState(ImModuleState.error);
      await _cleanupComponents();
      return false;
    }
  }

  // =========================================================================
  // 连接管理
  // =========================================================================

  /// 连接到 XMPP 服务器
  Future<bool> connect(ImConnectParams params) async {
    // 允许从 initialized、disconnected 或 error 状态重新连接
    // error 状态：认证失败等错误后，用户手动点击连接按钮重试
    if (_state != ImModuleState.initialized &&
        _state != ImModuleState.disconnected &&
        _state != ImModuleState.error) {
      imLogWarn('无法连接: 当前状态=$_state', tag: 'ImModule');
      return false;
    }

    if (_xmppConnection == null) {
      imLogError('无法连接: 组件未初始化', tag: 'ImModule');
      return false;
    }

    _setState(ImModuleState.connecting);
    imLog('开始连接 (jid=${params.fullJid})', tag: 'ImModule');

    // 存储连接参数（用于 Token 刷新重连）
    _lastConnectParams = params;

    try {
      // 订阅 XMPP 流（在连接前订阅，确保不丢消息）
      _subscribeToXmppStreams();

      // 🔧 Phase R24: Handler 在连接成功后启动
      // 原因：Handler 可能需要发送消息，应该在连接建立后再启动
      // 启动逻辑移至 _onConnectionStateChanged(connected)

      // 连接
      await _xmppConnection!.connect(
        fullJid: params.fullJid,
        password: params.password,
        websocketUrl: params.websocketUrl,
        timeout: params.timeout,
      );

      // 连接成功由 _onConnectionStateChanged 处理
      return true;
    } catch (e, stack) {
      imLogError('连接失败', tag: 'ImModule', error: e, stackTrace: stack);
      _setState(ImModuleState.error);
      _cancelXmppStreamSubscriptions();
      return false;
    }
  }

  /// 断开连接（但不销毁组件）
  Future<void> disconnect() async {
    if (_state != ImModuleState.connected &&
        _state != ImModuleState.connecting) {
      imLog('无需断开: 当前状态=$_state', tag: 'ImModule');
      return;
    }

    _setState(ImModuleState.disconnecting);
    imLog('开始断开连接', tag: 'ImModule');

    try {
      // 🔧 Phase R24: 修复断开顺序
      // 正确顺序：先停止接收和发送 → 断开连接 → 停止数据同步
      //
      // 注意：流订阅的取消由 _cleanupComponents() 统一处理
      //      这样 shutdown() 调用 disconnect() 时不会重复清理

      // 1. 停止 Handler（不再发送新请求）
      // 注意：这里不注销 XMPP 推送！
      // - disconnect() 是临时断开（网络问题、重连等），用户仍需接收推送
      // - 只有 shutdown()（用户主动登出）时才注销推送
      _tokenRefreshHandler?.dispose();
      _subscriptionHandler?.dispose();
      _receiptHandler?.dispose();

      // 🔧 Phase R24: TODO - 发送 XMPP 下线消息
      // 在断开连接前，向服务器发送 unavailable presence
      // 格式: <presence type="unavailable"/>
      // 目的: 通知好友用户已下线
      // await _xmppConnection?.sendUnavailablePresence();

      // 2. 断开 XMPP 连接（发送 unavailable presence）
      //    whixp 内部会停止接收新消息
      await _xmppConnection?.disconnect();

      // 3. 调用断开回调（此时确保不会再有新消息）
      //    停止 DataSyncOrchestrator，确保不再处理同步任务
      await _onDisconnectedCallback?.call();

      _connectedJid = null;
      _setState(ImModuleState.disconnected);
      imLogSuccess('已断开', tag: 'ImModule');
    } catch (e, stack) {
      imLogError('断开出错', tag: 'ImModule', error: e, stackTrace: stack);
      _setState(ImModuleState.error);
    }
  }

  // =========================================================================
  // 关闭
  // =========================================================================

  /// 完全关闭 IM 模块
  ///
  /// 🔧 Phase R24: 两阶段优雅关闭
  /// - 第一阶段：停止接收、过滤队列、写入关键操作
  /// - 第二阶段：断开连接、清理组件
  Future<void> shutdown() async {
    if (_state == ImModuleState.uninitialized ||
        _state == ImModuleState.shutdown) {
      return;
    }

    _setState(ImModuleState.shuttingDown);
    imLog('开始两阶段关闭', tag: 'ImModule');

    try {
      // ===== 第一阶段：优雅关闭准备 =====
      imLog('第一阶段：准备关闭（停止接收、过滤队列）', tag: 'ImModule');

      // 1. 停止 Receiver 接收新消息（清空缓冲区）
      _messageReceiver?.prepareShutdown();
      _presenceReceiver?.prepareShutdown();
      _iqReceiver?.prepareShutdown();
      imLog('Receiver 已停止接收', tag: 'ImModule');

      // 2. 持久化队列过滤并处理关键操作（最多等待 5 秒）
      await _persistenceQueue?.prepareShutdown();
      imLog('关键操作已处理', tag: 'ImModule');

      // ===== 第二阶段：断开和清理 =====
      imLog('第二阶段：断开连接和清理组件', tag: 'ImModule');

      // 3. 🔧 XEP-0357: 用户登出时注销 XMPP 推送
      // 必须在 XMPP 断开前执行，否则无法发送 disable IQ
      // 注意：只有 shutdown()（用户主动登出）时才注销，disconnect() 不注销
      if (_xmppConnection?.isConnected ?? false) {
        await _xmppPushHandler?.disablePush();
      }
      _xmppPushHandler?.dispose();
      _xmppPushHandler = null;

      // 4. 断开 XMPP 连接
      if (_state == ImModuleState.connected ||
          _state == ImModuleState.connecting) {
        await disconnect();
      }

      // 4. 统一清理所有组件（包括流订阅）
      await _cleanupComponents();

      _currentUserId = null;
      _currentUserBareJid = null;
      _connectedJid = null;

      _setState(ImModuleState.shutdown);
      imLogSuccess('两阶段关闭完成', tag: 'ImModule');
    } catch (e, stack) {
      imLogError('关闭出错', tag: 'ImModule', error: e, stackTrace: stack);
      _setState(ImModuleState.error);
    }
  }

  // =========================================================================
  // 健康检查
  // =========================================================================

  ImModuleHealth getHealth() {
    return ImModuleHealth(
      eventBusReady: _eventBus != null,
      databaseReady: _database != null,  // Phase R27: 检查数据库而非队列
      persistenceQueueReady: _persistenceQueue != null,
      receiversReady: _messageReceiver != null &&
          _presenceReceiver != null &&
          _iqReceiver != null,
      sendCoordinatorReady: _sendCoordinator != null,
      connectionReady: _xmppConnection?.isConnected ?? false,
      connectedJid: _connectedJid,
    );
  }

  /// 检查用户是否匹配
  bool isUserMatched(int userId, String userBareJid) {
    return _currentUserId == userId && _currentUserBareJid == userBareJid;
  }

  /// 检查是否可以安全使用
  bool isSafeToUse(int userId) {
    if (_state != ImModuleState.initialized &&
        _state != ImModuleState.connected &&
        _state != ImModuleState.disconnected) {
      return false;
    }
    return _currentUserId == userId;
  }

  // =========================================================================
  // 内部方法
  // =========================================================================

  void _setState(ImModuleState newState) {
    if (_state != newState) {
      imLog('状态: $_state → $newState', tag: 'ImModule');
      _state = newState;
      _stateController.add(newState);
    }
  }

  void _subscribeToConnectionState() {
    _connectionStateSubscription?.cancel();
    _connectionStateSubscription = _eventBus
        ?.on<ConnectionStateChanged>()
        .listen(_onConnectionStateChanged);
  }

  void _onConnectionStateChanged(ConnectionStateChanged event) {
    imLog('连接状态: ${event.state}', tag: 'ImModule');

    switch (event.state) {
      case ConnectionState.connected:
        _connectedJid = event.connectedJid;
        _setState(ImModuleState.connected);
        imLogSuccess('已连接: $_connectedJid', tag: 'ImModule');

        // 🔧 Phase R24: 连接成功后启动 Handler
        // 此时连接已建立，Handler 可以安全发送消息
        // 注：TokenRefreshHandler 已在初始化时启动（处理首次连接认证失败）
        _receiptHandler?.start();
        _subscriptionHandler?.start();
        _tokenRefreshHandler?.resetRetryCount(); // 连接成功，重置重试计数
        imLog('Handler 已启动', tag: 'ImModule');

        // 🔧 XEP-0357: 启动 XMPP 推送注册
        _startXmppPushHandler();

        // 🔧 Phase R24: 重连成功后重置数据库可用状态
        // 场景：重连竞态导致数据库不可用，重连成功后恢复持久化功能
        _persistenceQueue?.resetDatabaseAvailability();
        imLog('数据库可用状态已重置（重连后）', tag: 'ImModule');

        // 触发连接成功回调（启动数据同步等）
        _onConnectedCallback?.call();

      case ConnectionState.disconnected:
        if (_state != ImModuleState.shuttingDown &&
            _state != ImModuleState.disconnecting) {
          _connectedJid = null;
          _setState(ImModuleState.disconnected);
        }

      case ConnectionState.connecting:
      case ConnectionState.reconnecting:
        if (_state != ImModuleState.connecting) {
          _setState(ImModuleState.connecting);
        }

      case ConnectionState.error:
        _setState(ImModuleState.error);
    }
  }

  void _subscribeToXmppStreams() {
    if (_xmppConnection == null) return;

    imLog('订阅 XMPP 流', tag: 'ImModule');

    _messageSubscription = _xmppConnection!.onMessage.listen((message) {
      _messageReceiver?.handle(message);
    });

    _presenceSubscription = _xmppConnection!.onPresence.listen((presence) {
      _presenceReceiver?.handle(presence);
    });

    _iqSubscription = _xmppConnection!.onIQ.listen((iq) {
      _iqReceiver?.handle(iq);
    });
  }

  void _cancelXmppStreamSubscriptions() {
    _messageSubscription?.cancel();
    _messageSubscription = null;
    _presenceSubscription?.cancel();
    _presenceSubscription = null;
    _iqSubscription?.cancel();
    _iqSubscription = null;
  }

  /// 启动 XMPP 推送注册
  ///
  /// 在 XMPP 连接成功后调用，向 ejabberd 注册推送信息
  /// 使用 XEP-0357 协议
  ///
  /// 支持两种场景：
  /// - 首次连接：创建 Handler 并注册推送
  /// - 重连：复用 Handler，重新发送注册请求
  Future<void> _startXmppPushHandler() async {
    // 已有 Handler → 重连场景，需要重新注册
    if (_xmppPushHandler != null) {
      imLog('XmppPushHandler 已存在，执行重连后重新注册', tag: 'ImModule');
      await _xmppPushHandler!.reRegister();
      return;
    }

    // 检查回调和连接
    if (_injectedGetPushParamsCallback == null) {
      imLog('未配置推送参数回调，跳过 XMPP 推送注册', tag: 'ImModule');
      return;
    }

    if (_xmppConnection == null || !_xmppConnection!.isConnected) {
      imLogWarn('XMPP 未连接，无法启动推送注册', tag: 'ImModule');
      return;
    }

    if (_currentUserBareJid == null) {
      imLogWarn('用户 JID 为空，无法启动推送注册', tag: 'ImModule');
      return;
    }

    try {
      // 获取推送参数
      final pushParams = await _injectedGetPushParamsCallback();
      if (pushParams == null) {
        imLog('推送参数为空，跳过 XMPP 推送注册', tag: 'ImModule');
        return;
      }

      // 创建 Handler（传入连接状态检查回调，而非 XmppConnection 实例）
      _xmppPushHandler = XmppPushHandler(
        isConnected: () => _xmppConnection?.isConnected ?? false,
        userBareJid: _currentUserBareJid!,
        deviceId: pushParams.deviceId,
        platform: pushParams.platform,
        token: pushParams.token,
      );

      // 启动推送注册
      await _xmppPushHandler!.start();
      imLog('XmppPushHandler 已启动', tag: 'ImModule');
    } catch (e, stackTrace) {
      imLogError(
        '启动 XmppPushHandler 失败',
        tag: 'ImModule',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Token 刷新后的重连回调
  ///
  /// 由 ImTokenRefreshHandler 调用
  Future<bool> _handleTokenRefreshConnect({
    required String userBareJid,
    required String password,
  }) async {
    // 验证用户是否匹配
    if (_currentUserBareJid != userBareJid) {
      imLogWarn('Token 刷新用户不匹配: $_currentUserBareJid vs $userBareJid', tag: 'ImModule');
      return false;
    }

    // 使用上次的连接参数，只更新密码
    final lastParams = _lastConnectParams;
    if (lastParams == null) {
      imLogError('Token 刷新无法获取上次连接参数', tag: 'ImModule');
      return false;
    }

    // 重新连接（使用新密码，其他参数保持不变）
    return connect(ImConnectParams(
      fullJid: lastParams.fullJid,
      password: password,
      websocketUrl: lastParams.websocketUrl,
      timeout: lastParams.timeout,
    ));
  }

  Future<void> _cleanupComponents() async {
    imLog('清理组件', tag: 'ImModule');

    // 取消订阅
    _cancelXmppStreamSubscriptions();
    _connectionStateSubscription?.cancel();
    _connectionStateSubscription = null;

    // === 逆序销毁 ===

    // Layer 6: Sender 和 Handler
    _tokenRefreshHandler?.dispose();
    _tokenRefreshHandler = null;
    _subscriptionHandler?.dispose();
    _subscriptionHandler = null;
    _receiptHandler?.dispose();
    _receiptHandler = null;
    // 🔧 XEP-0357: 清理 XMPP 推送处理器（防御性清理）
    _xmppPushHandler?.dispose();
    _xmppPushHandler = null;
    _rosterSender = null;

    // Layer 5: 通信层
    _sendCoordinator = null;
    _messageSerializer = null;

    // 🔧 Phase R24: 显式断开 XmppConnection
    // 即使 shutdown() 已调用 disconnect()，这里仍需防御性清理
    // 场景：initialized 或 error 状态下直接 shutdown，不会走 disconnect 分支
    if (_xmppConnection != null) {
      try {
        await _xmppConnection!.disconnect();
      } catch (e) {
        imLogWarn('断开 XmppConnection 时出错: $e', tag: 'ImModule');
      }
    }
    _xmppConnection = null;

    // Layer 4: 接收层
    _messageReceiver?.dispose();
    _messageReceiver = null;
    _presenceReceiver?.dispose();
    _presenceReceiver = null;
    _iqReceiver?.dispose();
    _iqReceiver = null;

    // Layer 3: 解析处理层
    _messageParser = null;
    _presenceParser = null;
    _iqParser = null;
    _messageProcessor = null;
    _presenceProcessor = null;
    _iqProcessor = null;

    // Layer 2: 状态管理
    _eventDispatcher = null;
    _transientStateManager?.dispose();
    _transientStateManager = null;

    // Layer 1: 数据层
    try {
      await _persistenceQueue?.flush();
    } catch (e) {
      imLogWarn('flush 出错: $e', tag: 'ImModule');
    }
    _persistenceQueue = null;

    try {
      await _closeDatabase?.call();
    } catch (e) {
      imLogWarn('关闭数据库出错: $e', tag: 'ImModule');
    }
    _closeDatabase = null;
    _database = null;  // Phase R27: 清理数据库引用

    // Phase R27.1: 通知数据库状态变化
    _databaseController.add(null);
    imLog('Layer 1: 数据库关闭状态已发送到 databaseStream', tag: 'ImModule');

    // Layer 0: 基础设施
    _lifecycleSubscription?.cancel();
    _lifecycleSubscription = null;
    // 只有在我们拥有所有权时才销毁（自己创建的需要自己销毁）
    if (_ownsLifecycleService) {
      _lifecycleService?.dispose();
    }
    _lifecycleService = null;
    _ownsLifecycleService = false;
    _config = null;
    _eventBus?.dispose();
    _eventBus = null;

    // 清理回调和连接参数
    _onConnectedCallback = null;
    _onDisconnectedCallback = null;
    _getImTokenCallback = null;
    _isActiveConversation = null;
    _lastConnectParams = null;

    imLogSuccess('组件清理完成', tag: 'ImModule');
  }

  // =========================================================================
  // 手动重试
  // =========================================================================

  /// 手动重试连接
  ///
  /// 用于从 error 状态恢复，由 UI 层的"点击重试"按钮触发。
  ///
  /// 处理场景：
  /// - 首次连接超时/失败后的手动重试
  /// - 网络恢复后的手动重试
  /// - 任何 error 状态下的手动重试
  ///
  /// 返回值：
  /// - true: 重试已触发（不代表连接成功）
  /// - false: 无法重试（状态不允许或组件未就绪）
  bool retryConnection() {
    imLog(
      '[手动重试] 当前状态=$_state, xmppConnected=${_xmppConnection?.isConnected}',
      tag: 'ImModule',
    );

    // 允许从 error/disconnected 状态重试
    if (_state != ImModuleState.error &&
        _state != ImModuleState.disconnected) {
      imLogWarn('[手动重试] 状态不允许重试: $_state', tag: 'ImModule');
      return false;
    }

    // 检查组件是否就绪
    if (_xmppConnection == null) {
      imLogWarn('[手动重试] XmppConnection 未初始化', tag: 'ImModule');
      return false;
    }

    // 从 error 状态转换为 connecting，允许重连
    if (_state == ImModuleState.error) {
      _setState(ImModuleState.disconnected);
      imLog('[手动重试] 状态已重置: error → disconnected', tag: 'ImModule');
    }

    // 触发重连
    imLog('[手动重试] 触发 XmppConnection 重连', tag: 'ImModule');
    _xmppConnection!.scheduleReconnect(reason: DisconnectReason.appResumed);
    return true;
  }

  // =========================================================================
  // 生命周期事件处理
  // =========================================================================

  /// 处理应用回前台事件
  ///
  /// 由 AppLifecycleService 在检测到 AppLifecycleState.resumed 时调用
  ///
  /// [backgroundDuration] 后台停留时间
  /// [backgroundThreshold] 超过此阈值才需要验证连接
  void onAppResumed({
    Duration? backgroundDuration,
    Duration backgroundThreshold = const Duration(seconds: 30),
  }) {
    if (_state != ImModuleState.connected &&
        _state != ImModuleState.disconnected) {
      return;
    }

    final isConnected = _xmppConnection?.isConnected ?? false;
    final elapsed = backgroundDuration ?? Duration.zero;

    imLog(
      '[L0:Lifecycle] 应用回前台: bgTime=${elapsed.inSeconds}s, '
      'connected=$isConnected, threshold=${backgroundThreshold.inSeconds}s',
      tag: 'ImModule',
    );

    if (!isConnected) {
      // 后台期间连接已断开，触发重连
      imLog('[L0:Lifecycle] 后台期间连接断开，触发重连', tag: 'ImModule');
      _xmppConnection?.scheduleReconnect(
        reason: DisconnectReason.appResumed,
      );
      return;
    }

    // 已连接状态，检查是否需要验证
    if (elapsed > backgroundThreshold) {
      // 超过阈值，发送事件验证连接
      imLog('[L0:Lifecycle] 后台超时，发送 AppResumedEvent 验证连接', tag: 'ImModule');
      _eventBus?.emit(AppResumedEvent());
    } else {
      imLog('[L0:Lifecycle] 后台时间短，无需验证', tag: 'ImModule');
    }
  }

  /// 处理网络恢复事件
  ///
  /// 由 AppLifecycleService 在检测到网络恢复时调用
  void onNetworkRestored() {
    if (_state != ImModuleState.connected &&
        _state != ImModuleState.disconnected) {
      return;
    }

    final isConnected = _xmppConnection?.isConnected ?? false;

    imLog(
      '[L0:Lifecycle] 网络恢复: connected=$isConnected',
      tag: 'ImModule',
    );

    if (!isConnected) {
      // 网络恢复但 IM 未连接，触发重连
      imLog('[L0:Lifecycle] 网络恢复但 IM 未连接，触发重连', tag: 'ImModule');
      _xmppConnection?.scheduleReconnect(
        reason: DisconnectReason.networkError, // 网络恢复后重连，使用 networkError 策略
      );
    } else {
      // 已连接状态，发送事件验证连接
      imLog('[L0:Lifecycle] 网络恢复，发送 NetworkRestoredEvent 验证连接', tag: 'ImModule');
      _eventBus?.emit(NetworkRestoredEvent());
    }
  }

  /// 释放资源
  void dispose() {
    _stateController.close();
    _databaseController.close();  // Phase R27.1: 关闭数据库状态流
  }
}
