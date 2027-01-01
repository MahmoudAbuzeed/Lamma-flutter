import Flutter
import UIKit
import UniformTypeIdentifiers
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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LammaWhatsAppStickers") {
      WhatsAppStickersChannel.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LammaNearby") {
      NearbyRadio.register(with: registrar)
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

/// Hands the sticker pack to WhatsApp and opens the Files picker for more stickers: the iPhone
/// side of `whatsapp_stickers.dart`. WhatsApp takes the pack as JSON on the pasteboard
/// (github.com/WhatsApp/stickers), and never says whether the player kept it.
///
/// `state()` → `{installed}`; `add({folder})` → `opened` or `failed`; `pick({sound})` → files.
final class WhatsAppStickersChannel: NSObject, UIDocumentPickerDelegate {
  private static let whatsApp = URL(string: "whatsapp://stickerPack")!
  private static let maxFiles = 30
  private static let maxBytes = 1_000_000
  private var picking: FlutterResult?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "app.lamma/whatsapp_stickers", binaryMessenger: registrar.messenger())
    let stickers = WhatsAppStickersChannel()
    channel.setMethodCallHandler { call, result in
      let args = call.arguments as? [String: Any]
      switch call.method {
      case "state":
        result(["installed": UIApplication.shared.canOpenURL(whatsApp)])
      case "add":
        stickers.add(folder: args?["folder"] as? String ?? "", result: result)
      case "pick":
        stickers.pick(sound: args?["sound"] as? Bool ?? false, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func add(folder: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let data = Self.packData(folder: URL(fileURLWithPath: folder))
      DispatchQueue.main.async {
        guard let data = data, UIApplication.shared.canOpenURL(Self.whatsApp) else {
          result("failed")
          return
        }
        UIPasteboard.general.setItems(
          [["net.whatsapp.third-party.sticker-pack": data]],
          options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: 60)])
        UIApplication.shared.open(Self.whatsApp) { opened in result(opened ? "opened" : "failed") }
      }
    }
  }

  /// `pack.json` with every file it names put inside it, in the keys WhatsApp reads.
  private static func packData(folder: URL) -> Data? {
    func file(_ name: Any?) -> Data? {
      guard let name = name as? String else { return nil }
      return try? Data(contentsOf: folder.appendingPathComponent(name))
    }
    guard let json = file("pack.json"),
      let pack = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any],
      let id = pack["id"] as? String, let name = pack["name"] as? String,
      let publisher = pack["publisher"] as? String, let tray = file(pack["tray"]),
      let stickers = pack["stickers"] as? [[String: Any]]
    else { return nil }
    var out: [[String: Any]] = []
    for sticker in stickers {
      guard let image = file(sticker["image"]) else { return nil }
      var entry: [String: Any] = [
        "image_data": image.base64EncodedString(),
        "emojis": sticker["emojis"] as? [String] ?? [],
      ]
      if let label = sticker["label"] as? String, !label.isEmpty {
        entry["accessibility_text"] = label
      }
      if let sound = file(sticker["sound"]) { entry["sound_data"] = sound.base64EncodedString() }
      out.append(entry)
    }
    return try? JSONSerialization.data(withJSONObject: [
      "identifier": id,
      "name": name,
      "publisher": publisher,
      "tray_image": tray.base64EncodedString(),
      "animated_sticker_pack": true,
      "stickers": out,
    ])
  }

  private func pick(sound: Bool, result: @escaping FlutterResult) {
    guard picking == nil, let top = Self.topController() else {
      result(FlutterError(code: "busy", message: nil, details: nil))
      return
    }
    let types: [UTType] =
      sound
      ? [.mpeg4Audio, .audio] + ["opus", "ogg"].compactMap { UTType(filenameExtension: $0) }
      : [.webP]
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
    picker.allowsMultipleSelection = !sound
    picker.delegate = self
    picking = result
    top.present(picker, animated: true)
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]
  ) {
    let result = picking
    picking = nil
    DispatchQueue.global(qos: .userInitiated).async {
      // A file too big for any sticker comes back cut short, and Dart's check refuses it.
      let files = urls.prefix(Self.maxFiles).compactMap { url -> FlutterStandardTypedData? in
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return FlutterStandardTypedData(bytes: Data(data.prefix(Self.maxBytes)))
      }
      DispatchQueue.main.async { result?(Array(files)) }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    picking?([FlutterStandardTypedData]())
    picking = nil
  }

  private static func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    var top = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }?.rootViewController
    while let next = top?.presentedViewController { top = next }
    return top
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
