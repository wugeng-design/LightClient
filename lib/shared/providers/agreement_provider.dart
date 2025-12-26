import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/app_config_storage.dart';

/// 协议同意状态 Provider
///
/// 用于在应用启动时检查用户是否已同意协议
final agreementAcceptedProvider = FutureProvider<bool>((ref) async {
  return await AppConfigStorage.getAgreementAccepted();
});

/// 刷新协议状态
///
/// 当用户同意协议后调用此函数刷新状态
void refreshAgreementStatus(WidgetRef ref) {
  ref.invalidate(agreementAcceptedProvider);
}
