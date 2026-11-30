import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LammaHandwriting") {
      HandwritingChannel.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LammaSystemSettings") {
      SystemSettingsChannel.register(with: registrar)
    }
  }
}

/// Opens this app's page in the Settings app, at its Notifications screen where iOS has
/// one (16+). A plain `app-settings:` link from Dart can land on the Settings root.
///
/// `openNotificationSettings()` → true when Settings opened.
final class SystemSettingsChannel {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "app.lamma/system_settings", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "openNotificationSettings" else {
        result(FlutterMethodNotImplemented)
        return
      }
      var link = UIApplication.openSettingsURLString
      if #available(iOS 16.0, *) {
        link = UIApplication.openNotificationSettingsURLString
      }
      guard let url = URL(string: link) else {
        result(false)
        return
      }
      UIApplication.shared.open(url) { opened in result(opened) }
    }
  }
}

/// On-device handwriting recognition with Apple's Vision text recognizer, for the
/// handwriting answer input. Arabic needs iOS 17; the Dart side falls back to
/// `POST /recognition/handwriting` when a language is unsupported.
///
/// `recognize({png, languages})` → `[{text, confidence}]`, best first.
final class HandwritingChannel {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "app.lamma/handwriting", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let args = call.arguments as? [String: Any],
        let data = (args["png"] as? FlutterStandardTypedData)?.data,
        let image = UIImage(data: data)?.cgImage
      else {
        result(FlutterError(code: "bad_args", message: "png missing", details: nil))
        return
      }
      let languages = args["languages"] as? [String] ?? []
      recognize(image: image, languages: languages, rtl: languages.first?.hasPrefix("ar") ?? false) {
        reply in DispatchQueue.main.async { result(reply) }
      }
    }
  }

  private static func recognize(
    image: CGImage, languages: [String], rtl: Bool, done: @escaping (Any) -> Void
  ) {
    let request = VNRecognizeTextRequest { request, error in
      if let error = error {
        done(FlutterError(code: "vision", message: error.localizedDescription, details: nil))
        return
      }
      let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
      done(candidates(from: observations, rtl: rtl))
    }
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    if #available(iOS 16.0, *) {
      request.automaticallyDetectsLanguage = false
    }
    let supported = (try? request.supportedRecognitionLanguages()) ?? []
    let wanted = languages.filter { supported.contains($0) }
    if wanted.isEmpty {
      done(FlutterError(code: "unsupported", message: "language not supported", details: nil))
      return
    }
    request.recognitionLanguages = wanted
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
      } catch {
        done(FlutterError(code: "vision", message: error.localizedDescription, details: nil))
      }
    }
  }

  /// One answer can be read as several boxes: join them in reading order for the
  /// best guess, then add each box's alternatives when there is a single box.
  private static func candidates(from observations: [VNRecognizedTextObservation], rtl: Bool)
    -> [[String: Any]]
  {
    if observations.isEmpty { return [] }
    let ordered = observations.sorted {
      rtl ? $0.boundingBox.minX > $1.boundingBox.minX : $0.boundingBox.minX < $1.boundingBox.minX
    }
    if ordered.count == 1, let only = ordered.first {
      return only.topCandidates(3).map { ["text": $0.string, "confidence": Double($0.confidence)] }
    }
    let tops = ordered.compactMap { $0.topCandidates(1).first }
    let joined = tops.map { $0.string }.joined(separator: " ")
    let confidence = tops.map { Double($0.confidence) }.min() ?? 0
    return [["text": joined, "confidence": confidence]]
  }
}
