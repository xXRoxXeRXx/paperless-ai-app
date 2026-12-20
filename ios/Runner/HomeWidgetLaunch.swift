import Flutter
import UIKit
import WidgetKit

/// The `paperless_ai/home_widget` channel: writes the Widget's content to
/// the App Group for the QuickActionsWidget extension and hands Dart the
/// link of each Widget button tapped. Paired with `DeviceHomeWidget` in
/// lib/core/home_widget/home_widget.dart.
///
/// A button opens the app with a link of its own scheme (not the single
/// sign-on one, ADR 0006). Any app or website can open such a link, so it
/// is only passed on: Dart reads it strictly and only opens a screen. The
/// link is held until Dart asks for it, so the button that started the app
/// is not lost.
final class HomeWidgetLaunch: NSObject, FlutterSceneLifeCycleDelegate {
  static let shared = HomeWidgetLaunch()

  /// The scheme of the Widget's links, as `homeWidgetScheme` in Dart.
  static let scheme = "io.github.xxroxxerxx.paperlessai.widget"

  /// Shared with the extension (and the Share Extension).
  static let appGroup = "group.io.github.xxroxxerxx.paperlessAi"

  /// Where the extension reads the content (QuickActionsWidget.swift).
  static let contentKey = "homeWidget.content"

  private var channel: FlutterMethodChannel?
  private var pending: String?

  /// True once Dart took the held link: later links go to it at once.
  private var listening = false

  func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "paperless_ai/home_widget", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return }
      switch call.method {
      case "setContent":
        guard let json = call.arguments as? String else {
          result(FlutterError(code: "INVALID_ARGS", message: "Missing content", details: nil))
          return
        }
        UserDefaults(suiteName: Self.appGroup)?.set(json, forKey: Self.contentKey)
        WidgetCenter.shared.reloadAllTimelines()
        result(nil)
      case "takeLaunch":
        self.listening = true
        result(self.pending)
        self.pending = nil
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.channel = channel
    registrar.addSceneDelegate(self)
  }

  /// Keeps [url] when it is a Widget link; false for any other link, which
  /// is left to the plugins (such as the Share Extension's).
  private func take(_ url: URL) -> Bool {
    guard url.scheme?.lowercased() == Self.scheme else { return false }
    let link = url.absoluteString
    if listening, let channel {
      channel.invokeMethod("launch", arguments: link)
    } else {
      pending = link
    }
    return true
  }

  // Cold start: the link comes with the scene's connection options.
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions?
  ) -> Bool {
    var handled = false
    for context in connectionOptions?.urlContexts ?? [] where take(context.url) {
      handled = true
    }
    return handled
  }

  // Warm start.
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    var handled = false
    for context in URLContexts where take(context.url) {
      handled = true
    }
    return handled
  }
}
