import Cocoa
import FlutterMacOS
import UserNotifications

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // 设置 APNs MethodChannel
    setupAPNsChannel(controller: flutterViewController)

    super.awakeFromNib()
  }

  /// 设置 APNs MethodChannel
  private func setupAPNsChannel(controller: FlutterViewController) {
    guard let appDelegate = NSApplication.shared.delegate as? AppDelegate else {
      print("警告: 无法获取 AppDelegate")
      return
    }

    appDelegate.setupAPNsChannel(binaryMessenger: controller.engine.binaryMessenger)
  }
}
