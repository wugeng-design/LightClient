/// Connect UseCase
///
/// XMPP 连接业务逻辑
///
/// 职责：
/// - 建立 XMPP 连接
/// - 连接成功后启用 Carbons（多设备同步）
/// - 连接失败时提供友好错误信息
///
/// 架构位置（Phase R7 更新）：
/// ```
/// UI → ConnectUseCase → ConnectionRepository → XmppConnection
///                              ↓
///                     ConnectionRepositoryImpl
/// ```
///
/// 注意：UseCase 只依赖 Domain 层接口（ConnectionRepository）
import 'package:arise_edx/features/im_v2/domain/repositories/connection_repository.dart';

/// 连接请求
class ConnectRequest {
  final String bareJid;
  final String password;
  final String resource;

  /// 是否使用 TLS（仅 Web 端有效）
  final bool useTLS;

  const ConnectRequest({
    required this.bareJid,
    required this.password,
    this.resource = 'mobile',
    this.useTLS = true,
  });
}

/// 连接结果
class ConnectResult {
  final bool success;
  final String? errorMessage;

  const ConnectResult({
    required this.success,
    this.errorMessage,
  });

  factory ConnectResult.success() {
    return const ConnectResult(success: true);
  }

  factory ConnectResult.failure(String error) {
    return ConnectResult(success: false, errorMessage: error);
  }
}

/// Connect UseCase
///
/// Phase R7: 使用 ConnectionRepository 管理连接
class ConnectUseCase {
  final ConnectionRepository _connectionRepository;

  ConnectUseCase({
    required ConnectionRepository connectionRepository,
  }) : _connectionRepository = connectionRepository;

  /// 执行连接
  ///
  /// Phase R7 更新流程：
  /// 1. 验证参数
  /// 2. 构建 ConnectionCredentials
  /// 3. 调用 ConnectionRepository.connect()
  /// 4. 处理连接异常
  Future<ConnectResult> execute(ConnectRequest request) async {
    // 1. 验证参数
    if (request.bareJid.isEmpty) {
      return ConnectResult.failure('JID 不能为空');
    }

    if (request.password.isEmpty) {
      return ConnectResult.failure('密码不能为空');
    }

    if (!request.bareJid.contains('@')) {
      return ConnectResult.failure('JID 格式错误，应为 user@domain');
    }

    try {
      // 2. 构建连接凭证
      final credentials = ConnectionCredentials(
        bareJid: request.bareJid,
        password: request.password,
        resource: request.resource,
        useTLS: request.useTLS,
      );

      // 3. 通过 ConnectionRepository 连接
      await _connectionRepository.connect(credentials);

      return ConnectResult.success();
    } catch (e) {
      // 4. 处理异常，提供友好错误信息
      String errorMessage;

      if (e.toString().contains('auth')) {
        errorMessage = '用户名或密码错误';
      } else if (e.toString().contains('timeout')) {
        errorMessage = '连接超时，请检查网络';
      } else if (e.toString().contains('host')) {
        errorMessage = '无法连接到服务器';
      } else {
        errorMessage = '连接失败: ${e.toString()}';
      }

      return ConnectResult.failure(errorMessage);
    }
  }
}
