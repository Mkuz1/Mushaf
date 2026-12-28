import Flutter
import UIKit
import WidgetKit

/// Hands the khatmah plan from the app (lib/core/khatmah_widget.dart) to its widget, through the storage they
/// share, and tells the app when the widget was tapped.
final class KhatmahBridge {
  static let shared = KhatmahBridge()
  private var channel: FlutterMethodChannel?
  /// The widget was tapped before the app was listening.
  private var waiting = false
  private var listening = false

  func start(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "mushaf/khatmah_widget", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "show":
        UserDefaults(suiteName: KhatmahPlan.group)?.set(call.arguments as? String, forKey: KhatmahPlan.key)
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      case "opened":
        result(self?.waiting ?? false)
        self?.waiting = false
        self?.listening = true
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
  }

  func opened(_ contexts: Set<UIOpenURLContext>) {
    guard contexts.contains(where: { $0.url == KhatmahPlan.url }) else { return }
    if listening { channel?.invokeMethod("open", arguments: nil) } else { waiting = true }
  }
}
