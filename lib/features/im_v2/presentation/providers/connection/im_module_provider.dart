/// IM 模块 Provider
///
/// 提供 ImModuleManager 的 Riverpod Provider 集成
///
/// 架构说明：
/// - ImModuleManager 统一管理所有 IM 核心组件
/// - 工厂在此注入，ImModuleManager 内部自包含
/// - 逐步替代分散的组件 Provider
///
/// 使用方式：
/// ```dart
/// // 获取 ImModuleManager
/// final manager = ref.watch(imModuleManagerProvider);
///
/// // 初始化（只需业务参数）
/// await manager.initialize(ImModuleInitParams(
///   userId: 123,
///   userBareJid: 'user@domain',
/// ));
///
/// // 连接
/// await manager.connect(ImConnectParams(
///   fullJid: 'user@domain/mobile',
///   password: 'token',
///   websocketUrl: 'wss://...',
/// ));
/// ```
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/core/services/app_lifecycle_service.dart';
import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/state/transient_state_manager.dart';
import 'package:arise_edx/features/im_v2/core/events/event_dispatcher.dart';

import 'package:arise_edx/features/im_v2/data/module/im_module_manager.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/database/app_database.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/xmpp/xmpp_connection.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/message_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/presence_receiver.dart';
import 'package:arise_edx/features/im_v2/data/protocol/receivers/iq_receiver.dart';
import 'package:arise_edx/features/im_v2/data/module/send_coordinator.dart';
import 'package:arise_edx/features/im_v2/data/module/handlers/receipt_handler.dart';
import 'package:arise_edx/features/im_v2/data/module/handlers/xmpp_push_handler.dart';
import 'package:arise_edx/features/im_v2/data/features/contacts/handlers/subscription_handler.dart';
import 'package:arise_edx/features/im_v2/data/features/messaging/senders/roster_sender.dart';
import 'package:arise_edx/features/im_v2/data/protocol/serializers/message_serializer.dart';
import 'package:arise_edx/features/im_v2/data/models/notification_device_model.dart';

import 'package:arise_edx/features/auth/di/auth_dependency_injection.dart'
    show authRemoteDatasourceProvider;
import 'package:arise_edx/features/auth/presentation/providers/auth_provider.dart'
    show authProvider, AuthState, AuthStatus;
import 'package:arise_edx/features/auth/data/repositories/auth_repository_impl.dart'
    show AuthRepositoryImpl;
import 'package:arise_edx/core/storage/secure_storage_service.dart'
    show secureStorageServiceProvider;
import 'package:arise_edx/core/config/app_settings.dart'
    show AppSettings, ImAuthMethod;

import '../user/im_session_provider.dart' show imSessionProvider;
import '../push/push_providers.dart' show pushNotificationServiceProvider;
import '../message/messages_provider.dart' show currentConversationProvider;

// ===========================================================================
// ImModuleManager Provider
// ===========================================================================

/// ImModuleManager 单例 Provider
///
/// 全局唯一的 IM 模块管理器，工厂在此注入
///
/// 设计原则：
/// - 工厂在构造时注入（一次性）
/// - initialize/connect 只需要业务参数
/// - ImModuleManager 内部自包含，知道如何创建组件
///
/// 注意：
/// - 这是单例，不会因用户切换而重建
/// - 用户切换通过调用 manager.shutdown() + manager.initialize() 处理
final imModuleManagerProvider = Provider<ImModuleManager>((ref) {
  final config = ImConfig.forCurrentEnvironment();

  // 获取全局生命周期服务
  final lifecycleService = ref.watch(appLifecycleServiceProvider);

  final manager = ImModuleManager(
    config: config,
    // 注入全局生命周期服务（共享，不需要自己创建和销毁）
    lifecycleService: lifecycleService,
    // 🔧 Phase R27: 数据库工厂 - ImModuleManager 创建并拥有数据库（完全自包含）
    // 架构改进：
    // 1. ImModuleManager 拥有数据库的完整生命周期（创建→使用→关闭）
    // 2. UI 层通过 ImModuleManager.database getter 访问（而非独立创建）
    // 3. 符合"高内聚、低耦合"原则
    databaseFactory: (int userId) async {
      imLog('ImModuleManager: 创建数据库 userId=$userId', tag: 'ImModule');

      // ✅ ImModuleManager 创建数据库（拥有所有权）
      final db = AppDatabase(userId: userId);
      imLog('ImModuleManager: 创建数据库实例 hashCode=${db.hashCode}', tag: 'ImModule');

      // 创建 PersistenceQueue（使用 ImModuleManager 的数据库）
      final persistenceQueue = PersistenceQueue.forImModule(db: db);

      return DatabaseDependencies(
        persistenceQueue: persistenceQueue,
        database: db,  // ✅ 返回数据库实例，供 UI 层使用
        // ✅ ImModuleManager 负责关闭数据库
        closeDatabase: () async {
          imLog(
            'ImModuleManager: 关闭数据库 userId=$userId (hashCode=${db.hashCode})',
            tag: 'ImModule',
          );
          await db.close();
        },
      );
    },
    // XmppConnection 工厂
    connectionFactory: ({
      required EventBus eventBus,
      required ImConfig config,
    }) {
      imLog('ImModuleManager: 创建 XmppConnection', tag: 'ImModule');
      return XmppConnection(eventBus: eventBus, config: config);
    },
    // Token 刷新回调（可选）
    getImTokenCallback: () async {
      final authDatasource = ref.read(authRemoteDatasourceProvider);
      final tokenResult = await authDatasource.getImToken();
      return tokenResult.token;
    },
    // 🔧 XEP-0357: 推送参数回调（用于 XMPP 推送注册）
    getPushParamsCallback: () async {
      try {
        // 获取设备信息
        final deviceInfo = await DeviceInfoHelper.getDeviceInfo();

        // 获取推送 Token
        final pushService = await ref.read(pushNotificationServiceProvider.future);
        final token = await pushService.getToken();

        if (token == null || token.isEmpty) {
          imLogWarn('推送 Token 为空，跳过 XMPP 推送注册', tag: 'ImModule');
          return null;
        }

        return XmppPushParams(
          deviceId: deviceInfo.deviceId,
          platform: deviceInfo.platform,
          token: token,
        );
      } catch (e, stack) {
        imLogError(
          '获取推送参数失败',
          tag: 'ImModule',
          error: e,
          stackTrace: stack,
        );
        return null;
      }
    },
  );

  // =========================================================================
  // Phase R27: 响应式架构 - ImModuleManager 监听 Auth 状态自主初始化
  // =========================================================================
  //
  // 架构改进：
  // 1. Auth 层只负责认证，不命令 IM
  // 2. ImModuleManager 监听 Auth 状态，自主决定何时初始化/连接/断开
  // 3. UI 层监听 IM 状态，被动响应
  //
  // 依赖方向（正确）：
  //   UI 层 → 监听 → IM 状态
  //   IM 层 → 监听 → Auth 状态
  //   Auth 层 → 独立 → 只负责认证
  // =========================================================================

  ref.listen<AuthState>(authProvider, (previous, next) async {
    // === Auth 登录成功 → 自动初始化 IM ===
    if (next.status == AuthStatus.authenticated &&
        previous?.status != AuthStatus.authenticated) {
      final user = next.user;
      if (user == null || user.bareJid == null || user.bareJid!.isEmpty) {
        imLogWarn(
          'ImModuleManager: Auth 登录成功但用户信息不完整，跳过 IM 初始化',
          tag: 'ImModule',
        );
        return;
      }

      imLog(
        'ImModuleManager: Auth 登录成功，自动初始化 IM (userId=${user.id})',
        tag: 'ImModule',
      );

      try {
        // 1. 设置 ImSession（供 DAO 等使用）
        ref.read(imSessionProvider.notifier).initialize(
          userId: user.id,
          userBareJid: user.bareJid!,
          nickname: user.nickname,
        );

        // 2. 初始化 ImModuleManager
        final initSuccess = await manager.initialize(ImModuleInitParams(
          userId: user.id,
          userBareJid: user.bareJid!,
          // 检查是否是当前活跃会话（用于判断新消息是否增加未读数）
          isActiveConversation: (conversationBareJid) {
            final currentConversation = ref.read(currentConversationProvider);
            return currentConversation != null &&
                currentConversation.toLowerCase() == conversationBareJid.toLowerCase();
          },
        ));

        if (!initSuccess) {
          imLogError('ImModuleManager: 初始化失败', tag: 'ImModule');
          return;
        }

        imLog('ImModuleManager: 初始化成功', tag: 'ImModule');

        // 3. 根据认证方式获取凭证
        final String? credential;
        final authMethod = AppSettings.currentImAuthMethod;

        if (authMethod == ImAuthMethod.token) {
          // Token 模式：调用 API 获取 IM Token
          imLog('ImModuleManager: 使用 Token 认证模式', tag: 'ImModule');
          try {
            final authDatasource = ref.read(authRemoteDatasourceProvider);
            final result = await authDatasource.getImToken();
            credential = result.token;
            imLog('ImModuleManager: 获取 IM Token 成功', tag: 'ImModule');
          } catch (e) {
            imLogError('ImModuleManager: 获取 IM Token 失败: $e', tag: 'ImModule');
            return;
          }
        } else {
          // Password 模式：从 secure storage 读取密码
          imLog('ImModuleManager: 使用密码认证模式', tag: 'ImModule');
          final secureStorage = ref.read(secureStorageServiceProvider);
          credential = await secureStorage.read(
            AuthRepositoryImpl.imAuthPasswordKey,
          );
        }

        if (credential == null || credential.isEmpty) {
          imLogWarn(
            'ImModuleManager: 无有效凭证，无法连接 IM',
            tag: 'ImModule',
          );
          return;
        }

        // 4. 连接 IM
        final connectSuccess = await manager.connect(ImConnectParams(
          fullJid: '${user.bareJid}/mobile',
          password: credential,
          websocketUrl: _buildWebsocketUrl(user.bareJid!, useTLS: true),
        ));

        if (connectSuccess) {
          imLogSuccess('ImModuleManager: 连接成功', tag: 'ImModule');
        } else {
          imLogWarn('ImModuleManager: 连接失败', tag: 'ImModule');
        }
      } catch (e, stack) {
        imLogError(
          'ImModuleManager: 初始化或连接失败',
          tag: 'ImModule',
          error: e,
          stackTrace: stack,
        );
      }
    }

    // === Auth 登出 → 自动清理 IM ===
    else if (next.status == AuthStatus.unauthenticated &&
        previous?.status == AuthStatus.authenticated) {
      imLog('ImModuleManager: Auth 登出，自动清理 IM', tag: 'ImModule');

      try {
        await manager.shutdown();
        ref.read(imSessionProvider.notifier).cleanup();
        imLogSuccess('ImModuleManager: 清理完成', tag: 'ImModule');
      } catch (e, stack) {
        imLogError(
          'ImModuleManager: 清理失败',
          tag: 'ImModule',
          error: e,
          stackTrace: stack,
        );
      }
    }
  });

  // Phase R27.1.1: Hot reload 修复 - 检查当前 Auth 状态
  // ref.listen 只监听状态变化，hot reload 时状态没变化不会触发
  // 所以需要检查当前状态，如果已登录则立即初始化
  final currentAuthState = ref.read(authProvider);
  if (currentAuthState.status == AuthStatus.authenticated) {
    final user = currentAuthState.user;
    if (user != null && user.bareJid != null && user.bareJid!.isNotEmpty) {
      // 延迟执行，避免在 Provider 创建过程中执行异步操作
      Future.microtask(() async {
        imLog(
          'ImModuleManager: Hot reload 检测到已登录，自动初始化 IM (userId=${user.id})',
          tag: 'ImModule',
        );

        try {
          // 1. 设置 ImSession
          ref.read(imSessionProvider.notifier).initialize(
            userId: user.id,
            userBareJid: user.bareJid!,
            nickname: user.nickname,
          );

          // 2. 初始化 ImModuleManager
          final initSuccess = await manager.initialize(ImModuleInitParams(
            userId: user.id,
            userBareJid: user.bareJid!,
            // 检查是否是当前活跃会话（用于判断新消息是否增加未读数）
            isActiveConversation: (conversationBareJid) {
              final currentConversation = ref.read(currentConversationProvider);
              return currentConversation != null &&
                  currentConversation.toLowerCase() == conversationBareJid.toLowerCase();
            },
          ));

          if (!initSuccess) {
            imLogWarn('ImModuleManager: Hot reload 初始化失败', tag: 'ImModule');
            return;
          }

          // 3. 根据认证方式获取凭证
          final String? credential;
          final authMethod = AppSettings.currentImAuthMethod;

          if (authMethod == ImAuthMethod.token) {
            // Token 模式：调用 API 获取 IM Token
            imLog('ImModuleManager: Hot reload 使用 Token 认证模式', tag: 'ImModule');
            try {
              final authDatasource = ref.read(authRemoteDatasourceProvider);
              final result = await authDatasource.getImToken();
              credential = result.token;
              imLog('ImModuleManager: Hot reload 获取 IM Token 成功', tag: 'ImModule');
            } catch (e) {
              imLogError('ImModuleManager: Hot reload 获取 IM Token 失败: $e', tag: 'ImModule');
              return;
            }
          } else {
            // Password 模式：从 secure storage 读取密码
            imLog('ImModuleManager: Hot reload 使用密码认证模式', tag: 'ImModule');
            final secureStorage = ref.read(secureStorageServiceProvider);
            credential = await secureStorage.read(
              AuthRepositoryImpl.imAuthPasswordKey,
            );
          }

          if (credential == null || credential.isEmpty) {
            imLogWarn(
              'ImModuleManager: Hot reload 无有效凭证，无法连接 IM',
              tag: 'ImModule',
            );
            return;
          }

          // 4. 连接 IM
          final connectSuccess = await manager.connect(ImConnectParams(
            fullJid: '${user.bareJid}/mobile',
            password: credential,
            websocketUrl: _buildWebsocketUrl(user.bareJid!, useTLS: true),
          ));

          if (connectSuccess) {
            imLogSuccess('ImModuleManager: Hot reload 连接成功', tag: 'ImModule');
          } else {
            imLogWarn('ImModuleManager: Hot reload 连接失败', tag: 'ImModule');
          }
        } catch (e, stack) {
          imLogError(
            'ImModuleManager: Hot reload 初始化或连接失败',
            tag: 'ImModule',
            error: e,
            stackTrace: stack,
          );
        }
      });
    }
  }

  ref.onDispose(() {
    manager.dispose();
  });

  return manager;
});

// =========================================================================
// 工具函数
// =========================================================================

/// 构建 WebSocket URL
///
/// 与 ConnectionRepositoryImpl 逻辑一致
String _buildWebsocketUrl(String userBareJid, {required bool useTLS}) {
  final domain = userBareJid.split('@').last;
  final protocol = useTLS ? 'wss' : 'ws';
  return '$protocol://$domain:5443/ws';
}

/// ImModuleManager 状态流 Provider
///
/// 监听模块状态变化
final imModuleStateProvider = StreamProvider<ImModuleState>((ref) {
  final manager = ref.watch(imModuleManagerProvider);
  return manager.stateStream;
});

/// ImModuleManager 健康状态 Provider
///
/// 获取当前健康状态（同步）
final imModuleHealthProvider = Provider<ImModuleHealth>((ref) {
  // 监听状态变化以触发重建
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.getHealth();
});

// ===========================================================================
// Provider 工厂函数
// ===========================================================================

/// 创建组件访问 Provider（统一模式）
///
/// Phase R27.1: 统一管理组件访问，确保状态同步
///
/// 用法：
/// ```dart
/// final imEventBusProvider = _createComponentProvider<EventBus>(
///   (manager) => manager.eventBus,
/// );
/// ```
///
/// 特点：
/// - 自动监听 imModuleStateProvider，确保组件变化时重新计算
/// - 统一模式，减少代码重复
/// - 类型安全（泛型）
Provider<T?> _createComponentProvider<T>(
  T? Function(ImModuleManager) getter,
) {
  return Provider<T?>((ref) {
    // 监听状态变化，确保组件变化时重新计算（如 initialize/shutdown）
    ref.watch(imModuleStateProvider);
    final manager = ref.watch(imModuleManagerProvider);
    return getter(manager);
  });
}

// ===========================================================================
// 组件访问 Provider（从 ImModuleManager 获取）
// ===========================================================================
// Phase R27.1: 使用工厂函数统一创建，自动监听状态变化
// ===========================================================================

/// EventBus Provider（从 ImModuleManager 获取）
///
/// 注意：如果 ImModuleManager 未初始化，返回 null
/// 使用 imEventBusRequiredProvider 获取非空版本
final imEventBusProvider = _createComponentProvider<EventBus>(
  (manager) => manager.eventBus,
);

/// EventBus Required Provider
///
/// 抛出异常如果未初始化
final imEventBusRequiredProvider = Provider<EventBus>((ref) {
  final eventBus = ref.watch(imEventBusProvider);
  if (eventBus == null) {
    throw StateError('ImModuleManager 未初始化，EventBus 不可用');
  }
  return eventBus;
});

/// XmppConnection Provider（从 ImModuleManager 获取）
final imXmppConnectionProvider = _createComponentProvider<XmppConnection>(
  (manager) => manager.xmppConnection,
);

/// XmppConnection Required Provider
final imXmppConnectionRequiredProvider = Provider<XmppConnection>((ref) {
  final connection = ref.watch(imXmppConnectionProvider);
  if (connection == null) {
    throw StateError('ImModuleManager 未初始化，XmppConnection 不可用');
  }
  return connection;
});

/// PersistenceQueue Provider（从 ImModuleManager 获取）
final imPersistenceQueueProvider = _createComponentProvider<PersistenceQueue>(
  (manager) => manager.persistenceQueue,
);

/// PersistenceQueue Required Provider
final imPersistenceQueueRequiredProvider = Provider<PersistenceQueue>((ref) {
  final queue = ref.watch(imPersistenceQueueProvider);
  if (queue == null) {
    throw StateError('ImModuleManager 未初始化，PersistenceQueue 不可用');
  }
  return queue;
});

/// TransientStateManager Provider（从 ImModuleManager 获取）
final imTransientStateManagerProvider = _createComponentProvider<TransientStateManager>(
  (manager) => manager.transientStateManager,
);

/// EventDispatcher Provider（从 ImModuleManager 获取）
final imEventDispatcherProvider = _createComponentProvider<EventDispatcher>(
  (manager) => manager.eventDispatcher,
);

/// MessageReceiver Provider（从 ImModuleManager 获取）
final imMessageReceiverProvider = _createComponentProvider<MessageReceiver>(
  (manager) => manager.messageReceiver,
);

/// PresenceReceiver Provider（从 ImModuleManager 获取）
final imPresenceReceiverProvider = _createComponentProvider<PresenceReceiver>(
  (manager) => manager.presenceReceiver,
);

/// IQReceiver Provider（从 ImModuleManager 获取）
final imIQReceiverProvider = _createComponentProvider<IQReceiver>(
  (manager) => manager.iqReceiver,
);

// ===========================================================================
// 连接状态 Provider
// ===========================================================================

/// 已连接的 JID Provider
///
/// 返回当前已连接的 bare JID，未连接返回 null
final imConnectedJidProvider = Provider<String?>((ref) {
  // 监听状态变化
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.connectedJid;
});

/// 是否已连接 Provider
final isImConnectedProvider = Provider<bool>((ref) {
  // 监听状态变化
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.state == ImModuleState.connected;
});

/// 是否已初始化 Provider
final isImInitializedProvider = Provider<bool>((ref) {
  // 监听状态变化
  ref.watch(imModuleStateProvider);
  final manager = ref.watch(imModuleManagerProvider);
  return manager.state == ImModuleState.initialized ||
      manager.state == ImModuleState.connected ||
      manager.state == ImModuleState.disconnected ||
      manager.state == ImModuleState.connecting;
});

// ===========================================================================
// 发送层 Provider
// ===========================================================================

/// SendCoordinator Provider（从 ImModuleManager 获取）
final imSendCoordinatorProvider = _createComponentProvider<SendCoordinator>(
  (manager) => manager.sendCoordinator,
);

/// SendCoordinator Required Provider
final imSendCoordinatorRequiredProvider = Provider<SendCoordinator>((ref) {
  final coordinator = ref.watch(imSendCoordinatorProvider);
  if (coordinator == null) {
    throw StateError('ImModuleManager 未初始化，SendCoordinator 不可用');
  }
  return coordinator;
});

/// MessageSerializer Provider（从 ImModuleManager 获取）
final imMessageSerializerProvider = _createComponentProvider<MessageSerializer>(
  (manager) => manager.messageSerializer,
);

// ===========================================================================
// Sender 和 Handler Provider
// ===========================================================================

/// RosterSender Provider（从 ImModuleManager 获取）
final imRosterSenderProvider = _createComponentProvider<RosterSender>(
  (manager) => manager.rosterSender,
);

/// RosterSender Required Provider
final imRosterSenderRequiredProvider = Provider<RosterSender>((ref) {
  final sender = ref.watch(imRosterSenderProvider);
  if (sender == null) {
    throw StateError('ImModuleManager 未初始化，RosterSender 不可用');
  }
  return sender;
});

/// ReceiptHandler Provider（从 ImModuleManager 获取）
final imReceiptHandlerProvider = _createComponentProvider<ReceiptHandler>(
  (manager) => manager.receiptHandler,
);

/// SubscriptionHandler Provider（从 ImModuleManager 获取）
final imSubscriptionHandlerProvider = _createComponentProvider<SubscriptionHandler>(
  (manager) => manager.subscriptionHandler,
);

/// 待处理订阅请求数量 Provider
///
/// 用于 UI 显示待处理的订阅请求数量
final imPendingSubscriptionCountProvider = Provider<int>((ref) {
  final handler = ref.watch(imSubscriptionHandlerProvider);
  return handler?.pendingCount ?? 0;
});
