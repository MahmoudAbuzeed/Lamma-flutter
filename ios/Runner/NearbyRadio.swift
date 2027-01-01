import CoreBluetooth
import Flutter
import UIKit

/// The iPhone side of `nearby_radio.dart`: broadcasts one Bluetooth service UUID and listens for
/// others like it. What a UUID means is Dart's business; nothing here reads a room's code.
///
/// A service UUID is the one thing both an iPhone and an Android phone can put in a broadcast and
/// read back: an iPhone may send a name and service UUIDs, and nothing else. It is also only on the
/// air while Lamma is on screen. In the background iOS hides it from Android phones, and would need
/// a background mode the app does not ask for.
///
/// Making either manager is what asks the player for Bluetooth, so neither is made before `request`
/// or before they have said yes.
final class NearbyRadio: NSObject {
  private let found = EventStream()
  private let changes = EventStream()

  private var peripheral: CBPeripheralManager?
  private var central: CBCentralManager?
  /// Scan results come here: in a busy place there are many, and none of them is for the UI.
  private let scanQueue = DispatchQueue(label: "app.lamma.nearby.scan")

  /// Calls waiting for the player's answer or for Bluetooth to say how it is.
  private var waiting: [() -> Bool] = []

  private var shareResult: FlutterResult?

  // Only touched on `scanQueue`.
  private var prefix = ""
  private var told: [String: Date] = [:]

  /// The prefix to listen for while Dart is listening; nil when it is not.
  private var wanted: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let radio = NearbyRadio()
    FlutterMethodChannel(name: "app.lamma/nearby", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in radio.handle(call, result) }
    FlutterEventChannel(name: "app.lamma/nearby/found", binaryMessenger: messenger)
      .setStreamHandler(radio.found)
    FlutterEventChannel(name: "app.lamma/nearby/changes", binaryMessenger: messenger)
      .setStreamHandler(radio.changes)
    radio.found.started = { [weak radio] arguments in radio?.scan(arguments as? String ?? "") }
    radio.found.stopped = { [weak radio] in radio?.stopScan() }
    NotificationCenter.default.addObserver(
      radio, selector: #selector(NearbyRadio.settle), name: UIApplication.didBecomeActiveNotification,
      object: nil)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let argument = call.arguments as? String ?? ""
    switch call.method {
    case "access": access(argument, result)
    case "request": request(argument, result)
    case "share": share(argument, result)
    case "stopSharing":
      stopSharing()
      result(nil)
    case "openSettings": openSettings(result)
    default: result(FlutterMethodNotImplemented)
    }
  }

  // MARK: Permission and state

  /// Answers from what iOS already knows, without asking the player anything.
  private func access(_ use: String, _ result: @escaping FlutterResult) {
    switch CBManager.authorization {
    case .notDetermined: result("ask")
    case .denied, .restricted: result("blocked")
    case .allowedAlways: answerWhenKnown(use, result)
    @unknown default: result("unsupported")
    }
  }

  private func request(_ use: String, _ result: @escaping FlutterResult) {
    guard CBManager.authorization == .notDetermined else { return access(use, result) }
    wait { [weak self] in
      guard let self = self, CBManager.authorization != .notDetermined else { return false }
      self.access(use, result)
      return true
    }
    _ = manager(use)
  }

  /// A manager just made does not know yet whether Bluetooth is on.
  private func answerWhenKnown(_ use: String, _ result: @escaping FlutterResult) {
    let radio = manager(use)
    var answered = false
    func answer(_ value: String) {
      if answered { return }
      answered = true
      result(value)
    }
    if let value = Self.word(radio.state) { return answer(value) }
    wait {
      if answered { return true }
      guard let value = Self.word(radio.state) else { return false }
      answer(value)
      return true
    }
    // Were iOS never to say, the switch still has something to show; a later word is a change.
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { answer("off") }
  }

  private static func word(_ state: CBManagerState) -> String? {
    switch state {
    case .poweredOn: return "ready"
    case .poweredOff: return "off"
    case .unsupported: return "unsupported"
    case .unauthorized: return "blocked"
    case .unknown, .resetting: return nil
    @unknown default: return nil
    }
  }

  private func manager(_ use: String) -> CBManager {
    if use == "find" {
      if let central = central { return central }
      let made = CBCentralManager(
        delegate: self, queue: scanQueue,
        options: [CBCentralManagerOptionShowPowerAlertKey: false])
      central = made
      return made
    }
    if let peripheral = peripheral { return peripheral }
    let made = CBPeripheralManager(
      delegate: self, queue: nil,
      options: [CBPeripheralManagerOptionShowPowerAlertKey: false])
    peripheral = made
    return made
  }

  /// Keeps [check] until it says it is done.
  private func wait(_ check: @escaping () -> Bool) { waiting.append(check) }

  @objc private func settle() {
    let checks = waiting
    waiting = []
    // A check can add another while it runs.
    let left = checks.filter { !$0() }
    waiting += left
  }

  private func stateChanged() {
    settle()
    changes.send(nil)
  }

  private func openSettings(_ result: @escaping FlutterResult) {
    guard let url = URL(string: UIApplication.openSettingsURLString) else { return result(false) }
    UIApplication.shared.open(url) { opened in result(opened) }
  }

  // MARK: Broadcasting

  private func share(_ uuid: String, _ result: @escaping FlutterResult) {
    guard CBManager.authorization == .allowedAlways,
      let peripheral = manager("share") as? CBPeripheralManager, peripheral.state == .poweredOn,
      let service = UUID(uuidString: uuid)
    else { return result(false) }
    shareResult?(false)
    shareResult = result
    peripheral.stopAdvertising()
    peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [CBUUID(nsuuid: service)]])
  }

  private func stopSharing() {
    shareResult?(false)
    shareResult = nil
    if peripheral?.state == .poweredOn { peripheral?.stopAdvertising() }
  }

  // MARK: Listening

  private func scan(_ prefix: String) {
    wanted = prefix.uppercased()
    guard CBManager.authorization == .allowedAlways else { return }
    _ = manager("find")
    startScan()
  }

  /// Also called when Bluetooth comes on while Dart is listening.
  private func startScan() {
    guard let wanted = wanted, let central = central, central.state == .poweredOn else { return }
    scanQueue.async { [weak self] in
      self?.prefix = wanted
      self?.told = [:]
      // No filter: iOS matches whole UUIDs only, and the code inside is what is not known yet.
      // Repeats are wanted, since they say the room is still here.
      central.scanForPeripherals(
        withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }
  }

  private func stopScan() {
    wanted = nil
    guard let central = central, central.state == .poweredOn else { return }
    scanQueue.async { central.stopScan() }
  }
}

extension NearbyRadio: CBPeripheralManagerDelegate {
  func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) { stateChanged() }

  func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
    shareResult?(error == nil)
    shareResult = nil
  }
}

extension NearbyRadio: CBCentralManagerDelegate {
  func centralManagerDidUpdateState(_ central: CBCentralManager) {
    DispatchQueue.main.async { [weak self] in
      self?.startScan()
      self?.stateChanged()
    }
  }

  func centralManager(
    _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
    advertisementData: [String: Any], rssi RSSI: NSNumber
  ) {
    let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
    let now = Date()
    for service in services {
      let uuid = service.uuidString.uppercased()
      guard !prefix.isEmpty, uuid.hasPrefix(prefix) else { continue }
      if let last = told[uuid], now.timeIntervalSince(last) < 2 { continue }
      if told.count >= 64 { told = [:] }
      told[uuid] = now
      DispatchQueue.main.async { [weak self] in self?.found.send(uuid) }
    }
  }
}

/// One event channel's sink, with what to do as Dart starts and stops listening.
private final class EventStream: NSObject, FlutterStreamHandler {
  var started: ((Any?) -> Void)?
  var stopped: (() -> Void)?
  private var sink: FlutterEventSink?

  func send(_ event: Any?) { sink?(event) }

  func onListen(withArguments arguments: Any?, eventSink: @escaping FlutterEventSink)
    -> FlutterError?
  {
    sink = eventSink
    started?(arguments)
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    stopped?()
    return nil
  }
}
