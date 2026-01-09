# Spec: multi-device-awareness

## Overview

多设备感知功能，让用户知道自己的账号在哪些设备上登录，并支持多设备消息同步。

## ADDED Requirements

### Requirement: 查询在线设备列表

系统 MUST 能够查询当前账号的所有在线设备。

#### Scenario: 获取在线设备列表

```gherkin
Given 用户已登录
When 系统查询在线设备
Then 返回所有在线设备的资源列表
And 每个设备包含资源名、设备类型、最后活跃时间
```

#### Scenario: 设备类型识别

```gherkin
Given 设备资源名为 "iphone_abc123"
When 解析设备类型
Then 识别为 "iPhone"

Given 设备资源名为 "web_xyz789"
When 解析设备类型
Then 识别为 "Web 浏览器"

Given 设备资源名为 "android_def456"
When 解析设备类型
Then 识别为 "Android"
```

### Requirement: 新设备登录提醒

当同一账号在其他设备登录时，系统 MUST 通知当前设备。

#### Scenario: 检测到新设备登录

```gherkin
Given 用户在 iPhone 上已登录
When 同一账号在 Mac 上登录
And iPhone 收到来自 Mac 的 Presence
Then iPhone 显示通知 "您的账号已在 Mac 上登录"
```

#### Scenario: 检测到设备离线

```gherkin
Given 用户在 iPhone 和 Mac 上都已登录
When Mac 退出登录
And iPhone 收到 unavailable Presence
Then iPhone 更新在线设备列表
And 可选显示 "Mac 已离线"
```

### Requirement: Carbons 多设备消息同步

系统 MUST 启用 Message Carbons (XEP-0280) 确保多设备消息同步。

#### Scenario: 发送消息同步到其他设备

```gherkin
Given 用户在 iPhone 和 Mac 上都已登录
And Carbons 已启用
When 用户在 iPhone 上发送消息给 Bob
Then Mac 收到该消息的 Carbon Copy (sent)
And Mac 显示该消息在会话中
```

#### Scenario: 接收消息同步到其他设备

```gherkin
Given 用户在 iPhone 和 Mac 上都已登录
And Carbons 已启用
When Bob 发送消息（消息发给了 iPhone）
Then Mac 收到该消息的 Carbon Copy (received)
And Mac 显示该消息在会话中
```

#### Scenario: Carbons 启用失败降级

```gherkin
Given 用户登录成功
When Carbons 启用失败
Then 记录警告日志
And 继续正常运行（单设备模式）
And 可选：显示提示 "多设备同步不可用"
```

## Technical Notes

### 查询在线资源

```dart
/// 使用 Disco Items 查询自己的在线资源
Future<List<DeviceInfo>> getMyOnlineDevices() async {
  final myBareJid = currentUser.bareJid;

  final iq = IQ(generateID: true)
    ..type = 'get'
    ..to = myBareJid
    ..payload = DiscoItems();

  final result = await iq.send();
  final items = DiscoItems.fromXML(result.payload);

  return items.items
      .map((item) => DeviceInfo.fromJid(item.jid))
      .where((d) => d.resource != myResource)  // 排除自己
      .toList();
}
```

### 设备类型解析

```dart
class DeviceInfo {
  final String resource;
  final String fullJid;
  final DeviceType type;
  final String displayName;

  factory DeviceInfo.fromJid(String fullJid) {
    final jid = JID.parse(fullJid);
    final resource = jid.resource ?? '';

    return DeviceInfo(
      resource: resource,
      fullJid: fullJid,
      type: _parseType(resource),
      displayName: _parseDisplayName(resource),
    );
  }

  static DeviceType _parseType(String resource) {
    final lower = resource.toLowerCase();
    if (lower.startsWith('iphone') || lower.startsWith('ios')) {
      return DeviceType.iPhone;
    }
    if (lower.startsWith('android')) return DeviceType.android;
    if (lower.startsWith('web')) return DeviceType.web;
    if (lower.startsWith('mac') || lower.startsWith('macos')) {
      return DeviceType.mac;
    }
    if (lower.startsWith('windows') || lower.startsWith('win')) {
      return DeviceType.windows;
    }
    return DeviceType.unknown;
  }

  static String _parseDisplayName(String resource) {
    final type = _parseType(resource);
    switch (type) {
      case DeviceType.iPhone: return 'iPhone';
      case DeviceType.android: return 'Android';
      case DeviceType.web: return 'Web 浏览器';
      case DeviceType.mac: return 'Mac';
      case DeviceType.windows: return 'Windows';
      case DeviceType.unknown: return '其他设备';
    }
  }
}
```

### Presence 监听

```dart
class MultiDeviceManager {
  final Set<String> _onlineDevices = {};
  final _devicesController = StreamController<List<DeviceInfo>>.broadcast();

  Stream<List<DeviceInfo>> get devicesStream => _devicesController.stream;

  void onPresenceReceived(Presence presence) {
    final fromJid = JID.parse(presence.from);

    // 只关心自己账号的其他设备
    if (!JidHelper.equalsBareJid(fromJid.bare, myBareJid)) return;
    if (fromJid.resource == myResource) return;

    final device = DeviceInfo.fromJid(presence.from);

    if (presence.type == 'unavailable') {
      final removed = _onlineDevices.remove(device.resource);
      if (removed) {
        _notifyChange();
        // 可选：_showDeviceOfflineNotification(device);
      }
    } else if (!_onlineDevices.contains(device.resource)) {
      _onlineDevices.add(device.resource);
      _notifyChange();
      _showNewDeviceNotification(device);
    }
  }

  void _showNewDeviceNotification(DeviceInfo device) {
    // 显示系统通知或 Toast
    NotificationService.show(
      title: '新设备登录',
      body: '您的账号已在 ${device.displayName} 上登录',
    );
  }
}
```

### Carbons 安全启用

```dart
Future<void> _enableCarbonsSafe() async {
  final result = await Carbons.enableSafe();

  if (result.success) {
    imLog('Carbons 启用成功', tag: 'MultiDevice');
    _carbonsEnabled = true;
  } else {
    imLogWarn('Carbons 启用失败: ${result.error}', tag: 'MultiDevice');
    _carbonsEnabled = false;
    // 可选：通知用户多设备同步不可用
  }
}
```
