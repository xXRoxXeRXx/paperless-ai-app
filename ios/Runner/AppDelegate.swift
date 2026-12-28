import AVFoundation
import Flutter
import UIKit
import UserNotifications
import VisionKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets flutter_local_notifications hand tapped Reminders to Dart and
    // show them while the app is open.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    // Before the plugins: a plugin that claims every link the app starts
    // with would otherwise keep the Widget's from it.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HomeWidget") {
      HomeWidgetLaunch.shared.register(with: registrar)
    }
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BackupExclusion") {
      registerBackupChannel(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FileLocations") {
      FileLocations.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "CameraPermission") {
      registerCameraChannel(messenger: registrar.messenger())
    }
  }

  /// Lets Dart keep a directory (the chat history) out of iCloud and
  /// iTunes backups. Paired with `excludeDirectoryFromBackup` in
  /// lib/core/chat_history/chat_history_store.dart.
  private func registerBackupChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "paperless_ai/backup", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup", let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      var url = URL(fileURLWithPath: path, isDirectory: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      do {
        try url.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(code: "exclude_failed", message: error.localizedDescription, details: nil))
      }
    }
  }

  /// Lets Dart read and request the camera permission and open the app's
  /// settings, so it can explain the permission before the system asks.
  /// Paired with `DeviceCameraPermission` in
  /// lib/core/scan/camera_permission.dart. `scannerAvailable` says whether
  /// the VisionKit document camera can run at all (paired with
  /// `DeviceDocumentScanner` in lib/core/scan/document_scanner.dart):
  /// presenting it where it cannot, such as on a simulator or a device
  /// without a camera, ends the app.
  private func registerCameraChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "paperless_ai/camera", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "status":
        result(Self.cameraStatus())
      case "request":
        if AVCaptureDevice.authorizationStatus(for: .video) != .notDetermined {
          result(Self.cameraStatus())
          return
        }
        AVCaptureDevice.requestAccess(for: .video) { _ in
          DispatchQueue.main.async { result(Self.cameraStatus()) }
        }
      case "scannerAvailable":
        result(
          VNDocumentCameraViewController.isSupported
            && AVCaptureDevice.default(for: .video) != nil)
      case "openSettings":
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func cameraStatus() -> String {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: return "granted"
    case .notDetermined: return "notAsked"
    default: return "denied"
    }
  }
}
