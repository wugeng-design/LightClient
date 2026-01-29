import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {

    /// APNs MethodChannel 名称
    private let apnsChannelName = "com.light.app/apns"

    /// APNs MethodChannel
    private var apnsChannel: FlutterMethodChannel?

    /// 当前 APNs Token
    private var currentToken: String?

    /// 白色遮罩视图（用于后台恢复时避免显示灰色渲染表面）
    private var splashView: UIView?

    /// 进入后台的时间
    private var backgroundTime: Date?

    /// 后台时间阈值（秒），超过此时间恢复时显示遮罩
    private let backgroundThreshold: TimeInterval = 30

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // 设置 UNUserNotificationCenter 代理
        UNUserNotificationCenter.current().delegate = self

        // 注册 Flutter 插件
        GeneratedPluginRegistrant.register(with: self)

        // 设置 APNs MethodChannel
        if let controller = window?.rootViewController as? FlutterViewController {
            // 设置 FlutterView 背景色，避免长时间后台恢复时显示灰屏
            controller.view.backgroundColor = .white

            apnsChannel = FlutterMethodChannel(
                name: apnsChannelName,
                binaryMessenger: controller.binaryMessenger
            )

            apnsChannel?.setMethodCallHandler { [weak self] call, result in
                self?.handleMethodCall(call, result: result, application: application)
            }
        }

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    // MARK: - MethodChannel 处理

    private func handleMethodCall(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult,
        application: UIApplication
    ) {
        switch call.method {
        case "initialize":
            initializeAPNs(application: application, result: result)
        case "registerForRemoteNotifications":
            registerForRemoteNotifications(application: application, result: result)
        case "checkPermissionStatus":
            checkPermissionStatus(result: result)
        case "getToken":
            result(currentToken)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    /// 检查通知权限状态
    ///
    /// 返回值:
    /// - "granted": 已授权
    /// - "denied": 已拒绝（首次拒绝）
    /// - "notDetermined": 未确定（从未请求过）
    private func checkPermissionStatus(result: @escaping FlutterResult) {
        print("🔔 [iOS原生] checkPermissionStatus 被调用")
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                print("🔔 [iOS原生] authorizationStatus: \(settings.authorizationStatus.rawValue)")
                let status: String
                switch settings.authorizationStatus {
                case .authorized, .provisional, .ephemeral:
                    status = "granted"
                case .denied:
                    status = "denied"
                case .notDetermined:
                    status = "notDetermined"
                @unknown default:
                    status = "denied"
                }
                print("🔔 [iOS原生] 返回状态: \(status)")
                result(status)
            }
        }
    }

    /// 注册远程通知
    ///
    /// 在 Flutter 层权限请求成功后调用，触发 APNs 注册
    private func registerForRemoteNotifications(
        application: UIApplication,
        result: @escaping FlutterResult
    ) {
        application.registerForRemoteNotifications()
        result(true)
    }

    /// 初始化 APNs
    ///
    /// 注意：只检查权限状态，不请求权限
    /// 权限请求统一由 Flutter 层 permission_handler 处理，避免重复弹窗
    private func initializeAPNs(
        application: UIApplication,
        result: @escaping FlutterResult
    ) {
        // 只检查当前权限状态，不请求权限
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                let granted = settings.authorizationStatus == .authorized ||
                              settings.authorizationStatus == .provisional

                if granted {
                    // 已授权，注册远程通知
                    application.registerForRemoteNotifications()
                }

                // 返回初始化结果
                result([
                    "permissionGranted": granted,
                    "token": self?.currentToken as Any
                ])
            }
        }
    }

    // MARK: - 应用生命周期（后台恢复灰屏修复）

    override func applicationDidEnterBackground(_ application: UIApplication) {
        super.applicationDidEnterBackground(application)
        // 记录进入后台的时间
        backgroundTime = Date()
    }

    override func applicationWillEnterForeground(_ application: UIApplication) {
        super.applicationWillEnterForeground(application)

        // 检查后台时间是否超过阈值
        guard let bgTime = backgroundTime else { return }
        let elapsed = Date().timeIntervalSince(bgTime)

        // 只有后台时间超过阈值才显示遮罩
        guard elapsed > backgroundThreshold else { return }

        // 添加白色遮罩，遮住可能的灰色渲染表面
        showSplashView()

        // 延迟移除遮罩（给 Flutter Engine 足够时间恢复渲染）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.hideSplashView()
        }
    }

    /// 显示白色遮罩
    private func showSplashView() {
        guard splashView == nil, let window = window else { return }

        let splash = UIView(frame: window.bounds)
        splash.backgroundColor = .white
        splash.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(splash)
        splashView = splash
    }

    /// 隐藏白色遮罩（带淡出动画）
    private func hideSplashView() {
        guard let splash = splashView else { return }

        UIView.animate(withDuration: 0.2, animations: {
            splash.alpha = 0
        }) { _ in
            splash.removeFromSuperview()
            self.splashView = nil
        }
    }

    // MARK: - 远程通知注册回调

    override func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        // 将 Data 转换为十六进制字符串
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        currentToken = token

        print("APNs Token: \(token)")

        // 通知 Flutter 端 Token 刷新
        apnsChannel?.invokeMethod("onTokenRefresh", arguments: token)

        super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
    }

    override func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("APNs 注册失败: \(error.localizedDescription)")
    }

    // MARK: - 静默推送处理

    override func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        // 检查是否有有效的推送数据
        guard !userInfo.isEmpty else {
            completionHandler(.noData)
            return
        }

        // 检查是否有 aps 字段（标准 APNs 负载）
        let hasAps = userInfo["aps"] != nil

        // 检查是否有自定义数据字段
        let hasCustomData = userInfo.keys.contains { key in
            guard let keyString = key as? String else { return false }
            return keyString != "aps"
        }

        // 如果既没有 aps 也没有自定义数据，返回 noData
        guard hasAps || hasCustomData else {
            completionHandler(.noData)
            return
        }

        // 通知 Flutter 端收到消息
        apnsChannel?.invokeMethod("onMessage", arguments: userInfo)

        // 根据实际数据情况返回结果
        // 只有确实有新数据时才返回 .newData
        completionHandler(.newData)
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate {

    /// 前台收到通知
    override func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let userInfo = notification.request.content.userInfo

        // 通知 Flutter 端（前台消息）
        apnsChannel?.invokeMethod("onMessage", arguments: userInfo)

        // 前台显示通知
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .badge, .sound])
        } else {
            completionHandler([.alert, .badge, .sound])
        }
    }

    /// 用户点击通知
    override func userNotificationCenter(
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
