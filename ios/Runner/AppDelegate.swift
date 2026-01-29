import Flutter
import UIKit
import QuickLook

@main
@objc class AppDelegate: FlutterAppDelegate {

    /// APNs MethodChannel 名称
    private let apnsChannelName = "com.light.app/apns"

    /// 文件预览 MethodChannel 名称
    private let filePreviewChannelName = "com.light.app/file_preview"

    /// APNs MethodChannel
    private var apnsChannel: FlutterMethodChannel?

    /// 文件预览 MethodChannel
    private var filePreviewChannel: FlutterMethodChannel?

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

        // 设置 MethodChannels
        if let controller = window?.rootViewController as? FlutterViewController {
            // 设置 FlutterView 背景色，避免长时间后台恢复时显示灰屏
            controller.view.backgroundColor = .white

            // APNs MethodChannel
            apnsChannel = FlutterMethodChannel(
                name: apnsChannelName,
                binaryMessenger: controller.binaryMessenger
            )

            apnsChannel?.setMethodCallHandler { [weak self] call, result in
                self?.handleAPNsMethodCall(call, result: result, application: application)
            }

            // 文件预览 MethodChannel
            filePreviewChannel = FlutterMethodChannel(
                name: filePreviewChannelName,
                binaryMessenger: controller.binaryMessenger
            )

            filePreviewChannel?.setMethodCallHandler { [weak self] call, result in
                self?.handleFilePreviewMethodCall(call, result: result)
            }
        }

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    // MARK: - 文件预览 MethodChannel 处理

    private func handleFilePreviewMethodCall(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        switch call.method {
        case "openFile":
            guard let args = call.arguments as? [String: Any],
                  let filePath = args["filePath"] as? String else {
                result(FlutterError(code: "INVALID_ARGS", message: "Missing filePath", details: nil))
                return
            }
            openFilePreview(filePath: filePath, result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func openFilePreview(filePath: String, result: @escaping FlutterResult) {
        let fileURL = URL(fileURLWithPath: filePath)

        print("📁 [FilePreview] 尝试打开文件: \(filePath)")

        // 检查文件是否存在
        guard FileManager.default.fileExists(atPath: filePath) else {
            print("📁 [FilePreview] 文件不存在: \(filePath)")
            result(FlutterError(code: "FILE_NOT_FOUND", message: "File not found: \(filePath)", details: nil))
            return
        }

        // 检查文件是否可读
        guard FileManager.default.isReadableFile(atPath: filePath) else {
            print("📁 [FilePreview] 文件不可读: \(filePath)")
            result(FlutterError(code: "FILE_NOT_READABLE", message: "File not readable: \(filePath)", details: nil))
            return
        }

        // 获取文件大小
        if let attrs = try? FileManager.default.attributesOfItem(atPath: filePath),
           let size = attrs[.size] as? Int64 {
            print("📁 [FilePreview] 文件大小: \(size) bytes")
        }

        print("📁 [FilePreview] 文件URL: \(fileURL.absoluteString)")

        // 在主线程中呈现预览控制器
        DispatchQueue.main.async { [weak self] in
            guard let rootViewController = self?.window?.rootViewController else {
                print("📁 [FilePreview] 找不到 rootViewController")
                result(FlutterError(code: "NO_VIEW_CONTROLLER", message: "Cannot find root view controller", details: nil))
                return
            }

            // 找到最顶层的视图控制器
            var topController = rootViewController
            while let presented = topController.presentedViewController {
                topController = presented
            }

            // 创建自定义预览控制器（使用 WKWebView）
            let previewController = WebViewFilePreviewController(fileURL: fileURL)
            previewController.modalPresentationStyle = .fullScreen

            print("📁 [FilePreview] 正在呈现 WebView 预览控制器...")

            topController.present(previewController, animated: true) {
                print("📁 [FilePreview] WebView 预览控制器已呈现")
                result(true)
            }
        }
    }

    // MARK: - APNs MethodChannel 处理

    private func handleAPNsMethodCall(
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
    /// 无论权限状态如何，都注册 APNs 获取 Token
    /// 注：registerForRemoteNotifications 不需要通知权限即可获取 Token
    /// Token 可用于静默推送，权限只影响是否显示通知给用户
    private func initializeAPNs(
        application: UIApplication,
        result: @escaping FlutterResult
    ) {
        // 无论权限状态如何，都注册 APNs 获取 Token
        application.registerForRemoteNotifications()

        // 检查权限状态（仅用于返回给 Flutter 层）
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                let granted = settings.authorizationStatus == .authorized ||
                              settings.authorizationStatus == .provisional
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

// MARK: - 自定义文件预览控制器（使用 WKWebView）

import WebKit

/// 自定义文件预览控制器 - 使用 WKWebView 加载本地文件，完全自定义 UI
class WebViewFilePreviewController: UIViewController {

    /// 文件 URL
    private let fileURL: URL

    /// 文件名
    private let fileName: String

    /// WebView
    private var webView: WKWebView!

    /// 加载指示器
    private var loadingIndicator: UIActivityIndicatorView!

    init(fileURL: URL) {
        self.fileURL = fileURL
        self.fileName = fileURL.lastPathComponent
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        setupUI()
        loadFile()
    }

    private func setupUI() {
        let statusBarHeight = view.window?.windowScene?.statusBarManager?.statusBarFrame.height ?? 59
        let navBarHeight: CGFloat = 56
        let headerHeight = statusBarHeight + navBarHeight

        // 创建顶部导航栏
        let headerView = UIView()
        headerView.backgroundColor = .white
        headerView.frame = CGRect(x: 0, y: 0, width: view.bounds.width, height: headerHeight)
        headerView.autoresizingMask = [.flexibleWidth]

        // 文件名标签
        let titleLabel = UILabel()
        titleLabel.text = fileName
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = .black
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.frame = CGRect(x: 16, y: statusBarHeight + 16, width: view.bounds.width - 70, height: 24)
        titleLabel.autoresizingMask = [.flexibleWidth]
        headerView.addSubview(titleLabel)

        // 关闭按钮
        let closeButton = UIButton(type: .system)
        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = .darkGray
        closeButton.backgroundColor = UIColor.systemGray5
        closeButton.layer.cornerRadius = 15
        closeButton.addTarget(self, action: #selector(closePreview), for: .touchUpInside)
        closeButton.frame = CGRect(x: view.bounds.width - 46, y: statusBarHeight + 13, width: 30, height: 30)
        closeButton.autoresizingMask = [.flexibleLeftMargin]
        headerView.addSubview(closeButton)

        // 底部分隔线
        let separator = UIView()
        separator.backgroundColor = .systemGray4
        separator.frame = CGRect(x: 0, y: headerHeight - 0.5, width: view.bounds.width, height: 0.5)
        separator.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
        headerView.addSubview(separator)

        view.addSubview(headerView)

        // 创建 WebView
        let config = WKWebViewConfiguration()
        config.preferences.javaScriptEnabled = true

        webView = WKWebView(frame: CGRect(
            x: 0,
            y: headerHeight,
            width: view.bounds.width,
            height: view.bounds.height - headerHeight
        ), configuration: config)
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        webView.backgroundColor = .white
        webView.scrollView.backgroundColor = .white
        view.addSubview(webView)

        // 加载指示器
        loadingIndicator = UIActivityIndicatorView(style: .large)
        loadingIndicator.center = CGPoint(x: view.bounds.width / 2, y: (view.bounds.height + headerHeight) / 2)
        loadingIndicator.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin, .flexibleTopMargin, .flexibleBottomMargin]
        loadingIndicator.hidesWhenStopped = true
        view.addSubview(loadingIndicator)

        // 确保 header 在最上层
        view.bringSubviewToFront(headerView)
    }

    private func loadFile() {
        loadingIndicator.startAnimating()

        let fileExtension = fileURL.pathExtension.lowercased()

        // 文本文件特殊处理，指定 UTF-8 编码
        let textExtensions = ["txt", "text", "md", "markdown", "json", "xml", "html", "htm", "css", "js", "ts", "swift", "dart", "py", "java", "c", "cpp", "h", "m", "mm", "log", "csv"]

        if textExtensions.contains(fileExtension) {
            // 读取文本文件并用 UTF-8 编码显示
            loadTextFile()
        } else {
            // 其他文件直接加载
            webView.loadFileURL(fileURL, allowingReadAccessTo: fileURL.deletingLastPathComponent())
        }

        // 延迟隐藏加载指示器
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.loadingIndicator.stopAnimating()
        }
    }

    /// 加载文本文件（处理编码）
    private func loadTextFile() {
        do {
            // 尝试用 UTF-8 读取
            var content = try? String(contentsOf: fileURL, encoding: .utf8)

            // 如果 UTF-8 失败，尝试其他编码
            if content == nil {
                content = try? String(contentsOf: fileURL, encoding: .utf16)
            }
            if content == nil {
                content = try? String(contentsOf: fileURL, encoding: .ascii)
            }
            if content == nil {
                // GBK 编码（中文 Windows）
                let cfEncoding = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
                content = try? String(contentsOf: fileURL, encoding: String.Encoding(rawValue: cfEncoding))
            }

            guard let textContent = content else {
                showError("无法读取文件内容")
                return
            }

            // 转义 HTML 特殊字符
            let escapedContent = textContent
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
                .replacingOccurrences(of: "\n", with: "<br>")
                .replacingOccurrences(of: " ", with: "&nbsp;")

            // 创建 HTML 包装
            let html = """
            <!DOCTYPE html>
            <html>
            <head>
                <meta charset="UTF-8">
                <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=3.0">
                <style>
                    body {
                        font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
                        font-size: 14px;
                        line-height: 1.6;
                        padding: 16px;
                        margin: 0;
                        color: #333;
                        word-wrap: break-word;
                        white-space: pre-wrap;
                    }
                </style>
            </head>
            <body>\(escapedContent)</body>
            </html>
            """

            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    /// 显示错误信息
    private func showError(_ message: String) {
        let html = """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <style>
                body {
                    display: flex;
                    justify-content: center;
                    align-items: center;
                    height: 100vh;
                    margin: 0;
                    font-family: -apple-system, sans-serif;
                    color: #999;
                }
            </style>
        </head>
        <body>\(message)</body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: nil)
    }

    @objc private func closePreview() {
        dismiss(animated: true)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        let statusBarHeight = view.window?.windowScene?.statusBarManager?.statusBarFrame.height ?? 59
        let navBarHeight: CGFloat = 56
        let headerHeight = statusBarHeight + navBarHeight

        // 更新 WebView frame
        webView.frame = CGRect(
            x: 0,
            y: headerHeight,
            width: view.bounds.width,
            height: view.bounds.height - headerHeight
        )
    }
}
