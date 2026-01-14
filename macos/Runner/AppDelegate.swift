import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate {

    /// APNs MethodChannel 名称（与 iOS 保持一致）
    private let apnsChannelName = "com.light.app/apns"

    /// APNs MethodChannel
    private var apnsChannel: FlutterMethodChannel?

    /// 当前 APNs Token
    private var currentToken: String?

    override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return true
    }

    override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        return true
    }

    /// 设置 APNs MethodChannel（从 MainFlutterWindow 调用）
    func setupAPNsChannel(binaryMessenger: FlutterBinaryMessenger) {
        // 设置 UNUserNotificationCenter 代理
        UNUserNotificationCenter.current().delegate = self

        // 创建 MethodChannel
        apnsChannel = FlutterMethodChannel(
            name: apnsChannelName,
            binaryMessenger: binaryMessenger
        )

        apnsChannel?.setMethodCallHandler { [weak self] call, result in
            self?.handleMethodCall(call, result: result)
        }

        print("macOS APNs MethodChannel 已设置")
    }

    // MARK: - MethodChannel 处理

    private func handleMethodCall(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        switch call.method {
        case "initialize":
            initializeAPNs(result: result)
        case "getToken":
            result(currentToken)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    /// 初始化 APNs
    private func initializeAPNs(result: @escaping FlutterResult) {
        // 先检查当前权限状态
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            print("macOS 通知权限状态: \(settings.authorizationStatus.rawValue)")
            print("  - notDetermined: 0, denied: 1, authorized: 2, provisional: 3")

            if settings.authorizationStatus == .authorized {
                // 已授权，直接注册
                DispatchQueue.main.async {
                    NSApplication.shared.registerForRemoteNotifications()
                    result([
                        "permissionGranted": true,
                        "token": self?.currentToken as Any
                    ])
                }
            } else if settings.authorizationStatus == .notDetermined {
                // 未决定，请求权限
                self?.requestNotificationPermission(result: result)
            } else {
                // 已拒绝
                print("macOS 通知权限已被拒绝，请在系统偏好设置中开启")
                DispatchQueue.main.async {
                    result([
                        "permissionGranted": false,
                        "token": self?.currentToken as Any
                    ])
                }
            }
        }
    }

    /// 请求通知权限
    private func requestNotificationPermission(result: @escaping FlutterResult) {
        print("macOS 请求通知权限...")
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .badge, .sound]
        ) { [weak self] granted, error in
            if let error = error {
                print("macOS 通知权限请求错误: \(error.localizedDescription)")
            }
            print("macOS 通知权限请求结果: \(granted)")

            DispatchQueue.main.async {
                if granted {
                    // 注册远程通知
                    NSApplication.shared.registerForRemoteNotifications()
                }

                // 返回初始化结果
                result([
                    "permissionGranted": granted,
                    "token": self?.currentToken as Any
                ])
            }
        }
    }

    // MARK: - 远程通知注册回调

    override func application(
        _ application: NSApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        // 将 Data 转换为十六进制字符串
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        currentToken = token

        print("macOS APNs Token: \(token)")

        // 通知 Flutter 端 Token 刷新
        apnsChannel?.invokeMethod("onTokenRefresh", arguments: token)
    }

    override func application(
        _ application: NSApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("macOS APNs 注册失败: \(error.localizedDescription)")
    }

    // MARK: - 远程通知处理

    override func application(
        _ application: NSApplication,
        didReceiveRemoteNotification userInfo: [String: Any]
    ) {
        // 通知 Flutter 端收到消息
        apnsChannel?.invokeMethod("onMessage", arguments: userInfo)
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {

    /// 前台收到通知
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo

        // 通知 Flutter 端（前台消息）
        apnsChannel?.invokeMethod("onMessage", arguments: userInfo)

        // 前台显示通知
        completionHandler([.banner, .badge, .sound])
    }

    /// 用户点击通知
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo

        // 通知 Flutter 端（用户点击通知）
        apnsChannel?.invokeMethod("onMessageOpenedApp", arguments: userInfo)

        completionHandler()
    }
}
