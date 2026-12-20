import CoreMotion
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var steps: StepBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ bridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: bridge.pluginRegistry)
    if let registrar = bridge.pluginRegistry.registrar(forPlugin: "NudgrSteps") {
      steps = StepBridge(messenger: registrar.messenger())
    }
  }
}

private final class StepBridge {
  private let channel: FlutterMethodChannel
  private let pedometer = CMPedometer()
  private let history = CMPedometer()
  private var generation = 0
  private var rollover: Timer?
  private let formatter: DateFormatter = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy-MM-dd"
    return format
  }()

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "com.nudgr.nudgr/step_counter", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(false); return }
      self.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let status = CMPedometer.authorizationStatus()
    switch call.method {
    case "isSensorAvailable": result(CMPedometer.isStepCountingAvailable())
    case "isActivityPermissionGranted": result(status == .authorized)
    case "activityPermissionBlocked": result(status == .denied || status == .restricted)
    case "requestActivityPermission":
      history.queryPedometerData(from: Date().addingTimeInterval(-60), to: Date()) { _, _ in
        DispatchQueue.main.async { result(CMPedometer.authorizationStatus() == .authorized) }
      }
    case "startForegroundTracking":
      start(previousDay: (call.arguments as? [String: Any])?["lastTrackedDay"] as? String)
      result(nil)
    case "stopForegroundTracking":
      stop()
      result(nil)
    case "sendNotification":
      let args = call.arguments as? [String: Any]
      let content = UNMutableNotificationContent()
      content.title = args?["title"] as? String ?? "Nudgr"
      content.body = args?["body"] as? String ?? ""
      content.sound = .default
      let request = UNNotificationRequest(identifier: "nudgr.stepGoal", content: content, trigger: nil)
      UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func send(_ data: CMPedometerData, day: String) {
    var reading: [Any] = [data.numberOfSteps, data.numberOfSteps, day]
    if let pace = data.averageActivePace?.doubleValue, let distance = data.distance?.doubleValue {
      let minutes = pace * distance / 60
      if minutes.isFinite && (0...1500).contains(minutes) { reading.append(Int(minutes.rounded())) }
    }
    self.channel.invokeMethod("onDailySteps", arguments: reading)
  }

  private func stop() {
    generation += 1
    rollover?.invalidate()
    rollover = nil
    pedometer.stopUpdates()
  }

  private func start(previousDay: String? = nil) {
    stop()
    guard CMPedometer.isStepCountingAvailable(), CMPedometer.authorizationStatus() == .authorized else {
      channel.invokeMethod("trackingUnavailable", arguments: nil)
      return
    }
    let token = generation
    let now = Date()
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    formatter.timeZone = calendar.timeZone
    let midnight = calendar.startOfDay(for: now)
    let day = formatter.string(from: midnight)
    if let previousDay = previousDay, let last = formatter.date(from: previousDay) {
      for offset in 1...6 {
        guard let from = calendar.date(byAdding: .day, value: -offset, to: midnight),
              from >= last, let to = calendar.date(byAdding: .day, value: 1, to: from) else { break }
        let key = formatter.string(from: from)
        history.queryPedometerData(from: from, to: to) { [weak self] data, _ in
          DispatchQueue.main.async {
            guard let self = self, self.generation == token, let data = data else { return }
            self.send(data, day: key)
          }
        }
      }
    }
    if let next = calendar.date(byAdding: .day, value: 1, to: midnight) {
      rollover = Timer.scheduledTimer(withTimeInterval: max(1, next.timeIntervalSinceNow), repeats: false) { [weak self] _ in
        self?.start(previousDay: day)
      }
    }
    let receive: CMPedometerHandler = { [weak self] data, error in
      DispatchQueue.main.async {
        guard let self = self, token == self.generation else { return }
        guard self.formatter.string(from: Date()) == day else { self.start(); return }
        if let data = data {
          self.send(data, day: day)
        } else if error != nil && CMPedometer.authorizationStatus() != .authorized {
          self.channel.invokeMethod("trackingUnavailable", arguments: nil)
        }
      }
    }
    history.queryPedometerData(from: midnight, to: now, withHandler: receive)
    pedometer.startUpdates(from: midnight, withHandler: receive)
  }
}
