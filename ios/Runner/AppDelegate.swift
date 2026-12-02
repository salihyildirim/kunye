import AVFoundation
import AudioToolbox
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let siren = Siren()
  private let watch = Watch()
  private var holdTask: UIBackgroundTaskIdentifier = .invalid

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeDataFromBackup()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "KunyeAlarm") else {
      return
    }
    FlutterMethodChannel(name: "kunye/alarm", binaryMessenger: registrar.messenger())
      .setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(false)
          return
        }
        let args = call.arguments as? [String: Any]
        switch call.method {
        case "on":
          let wav = (args?["wav"] as? FlutterStandardTypedData)?.data
          let pattern = args?["pattern"] as? [Int]
          // Künye önde değilse (arka planda, kilitli) alarm ekranı görünmez:
          // kilit ekranına bildirim düşer, dokununca alarm ekranı açılır.
          if UIApplication.shared.applicationState != .active {
            Notices.alarm(
              title: args?["title"] as? String ?? "TAHLİYE ALARMI",
              text: args?["text"] as? String ?? "")
            Notices.clearClosed()  // "alarm gelmeyebilir" uyarısı alarmın yanında kalmasın
          }
          result(self.siren.start(wav: wav, pattern: pattern))
        case "off":
          self.siren.stop()
          Notices.clearAlarm()
          self.watch.rearm()  // "on" bekçiyi kaldırmıştı: Künye arka planda kalırsa yine uyarsın
          result(true)
        case "settings":
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
          result(true)
        case "keepAlive":
          // Dinlerken yakınlık sensörü cepte ekranı karartır (Dart ekranın
          // kendiliğinden kilitlenmesini kapatır): uygulama önde kalır.
          // Künye öne dönmezse 2 dk sonra "arka planda" uyarısı çıkar.
          let mode = args?["mode"] as? String
          UIDevice.current.isProximityMonitoringEnabled = mode == "listening"
          self.watch.set(listening: mode == "listening")
          if mode == "listening" { Notices.ask() }
          result(true)
        case "hold":
          // Cepte deneme: Künye bu arada arka plana geçse de zamanlayıcı
          // işlesin (iOS arka plan görevine ~30 sn verir; siren başlayınca ses
          // arka plan kipi uygulamayı ayakta tutar).
          self.hold(seconds: Double(args?["ms"] as? Int ?? 0) / 1000)
          result(nil)
        case "readiness":
          Notices.allowed { ok in
            result([
              "notifications": ok,
              // iOS uygulamaya sesi açtırmaz: düşükse önceden söylenir.
              "volume": AVAudioSession.sharedInstance().outputVolume >= 0.5,
            ])
          }
        case "fix":
          if (args?["what"] as? String) == "notifications" {
            Notices.ask(openSettingsIfDenied: true)
          }
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
  }

  private func hold(seconds: Double) {
    let app = UIApplication.shared
    if holdTask != .invalid { app.endBackgroundTask(holdTask) }
    var task: UIBackgroundTaskIdentifier = .invalid
    task = app.beginBackgroundTask(withName: "kunye.hold") { [weak self] in
      app.endBackgroundTask(task)  // süre doldu: iOS uygulamayı askıya alır
      if self?.holdTask == task { self?.holdTask = .invalid }
    }
    holdTask = task
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
      guard let self = self, self.holdTask == task else { return }
      app.endBackgroundTask(task)
      self.holdTask = .invalid
    }
  }

  /// KVKK: görev kayıtları (kişisel veri) iCloud yedeğine, yani yurt dışına
  /// gitmesin. Dart tarafı veriyi Application Support/kunye altında tutar
  /// (path_provider getApplicationSupportDirectory).
  private func excludeDataFromBackup() {
    guard
      var dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        .first?.appendingPathComponent("kunye", isDirectory: true)
    else { return }
    do {
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try dir.setResourceValues(values)
    } catch {
      NSLog("Kunye: yedek disi birakma basarisiz: \(error)")
    }
  }
}

/// Yerel bildirimler: alarm (Künye öndeyken gerekmez, alarm ekranı açıktır) ve
/// "Künye arka planda" uyarısı. Kişi adı yazılmaz: kilit ekranında görünür.
enum Notices {
  static let alarmId = "kunye.alarm"
  static let closedId = "kunye.closed"

  static func ask(openSettingsIfDenied: Bool = false) {
    let center = UNUserNotificationCenter.current()
    center.getNotificationSettings { settings in
      if settings.authorizationStatus == .notDetermined {
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
      } else if settings.authorizationStatus == .denied && openSettingsIfDenied {
        DispatchQueue.main.async {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
        }
      }
    }
  }

  /// Bildirim izni verilmiş mi (sonuç ana iş parçacığında).
  static func allowed(_ done: @escaping (Bool) -> Void) {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let ok: Bool
      switch settings.authorizationStatus {
      case .authorized, .provisional, .ephemeral: ok = true
      default: ok = false
      }
      DispatchQueue.main.async { done(ok) }
    }
  }

  static func alarm(title: String, text: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = text
    content.sound = .default
    if #available(iOS 15.0, *) {
      // "Zamana duyarlı": Odak/Rahatsız Etmeyin'i aşar (yetkisi varsa).
      content.interruptionLevel = .timeSensitive
    }
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(identifier: alarmId, content: content, trigger: nil))
  }

  static func clearAlarm() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [alarmId])
    center.removeDeliveredNotifications(withIdentifiers: [alarmId])
  }

  /// [after] saniye sonra "Künye arka planda" (aynı kimlikle yeniden kurmak
  /// öncekinin yerini alır).
  static func closed(after: TimeInterval) {
    let content = UNMutableNotificationContent()
    content.title = "Künye ekranda değil: alarm GELMEYEBİLİR"
    content.body = "Künye kapatıldıysa alarm hiç gelmez. Açmak için dokunun ve Künye'yi açık bırakın."
    content.sound = .default
    UNUserNotificationCenter.current().add(
      UNNotificationRequest(
        identifier: closedId, content: content,
        trigger: UNTimeIntervalNotificationTrigger(timeInterval: after, repeats: false)))
  }

  static func clearClosed() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [closedId])
    center.removeDeliveredNotifications(withIdentifiers: [closedId])
  }
}

/// Dinlerken "ölü adam" uyarısı: Künye öndeyken dakikada bir, 2 dk sonrası
/// için "arka planda" bildirimi yeniden kurulur. Künye arka plana geçer,
/// kapatılır, telefon yeniden başlar ya da iOS uygulamayı sonlandırırsa
/// bekleyen bildirim en geç 2 dk içinde düşer (bildirim uygulamadan bağımsızdır).
final class Watch: NSObject {
  private var timer: Timer?
  private var listening = false

  override init() {
    super.init()
    NotificationCenter.default.addObserver(
      self, selector: #selector(foreground),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  func set(listening on: Bool) {
    listening = on
    timer?.invalidate()
    timer = nil
    guard on else {
      Notices.clearClosed()
      return
    }
    arm()
    timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
      self?.arm()
    }
  }

  /// Alarm bitti (yerelde ya da uzaktan susturuldu): "ekranda değil" uyarısı
  /// yeniden kurulur. Künye öndeyse dakikalık yenileme onu zaten erteler.
  func rearm() {
    guard listening else { return }
    Notices.closed(after: 120)
  }

  private func arm() {
    guard listening, UIApplication.shared.applicationState == .active else { return }
    Notices.closed(after: 120)
  }

  @objc private func foreground() {
    guard listening else { return }
    Notices.clearClosed()  // önde: düşmüş uyarı da kalksın
    arm()
  }
}

/// Telefon alarmı: INSARAG tahliye ritminde (1'er sn 3 kısa) ses; aynı ritimde
/// fener ve titreşim. `.playback` oturumu sessiz mod anahtarını aşar; ama iOS
/// uygulamaya ses seviyesini değiştirtmez. Sonuç yalnızca ses gerçekten
/// hoparlörden duyulabilecekse true: seviye çok düşükse, ses kulaklığa/araca
/// gidiyorsa ya da başlatılamadıysa false döner ve ekibe "ses çıkmadı" bildirilir.
/// Titreşim ve fener sesten bağımsız çalışır (arama sırasında da).
final class Siren: NSObject {
  private var player: AVAudioPlayer?
  private var timer: Timer?
  private var running = false
  private var step = 0
  private var pattern: [Int] = [1000, 600, 1000, 600, 1000, 2000]

  override init() {
    super.init()
    let nc = NotificationCenter.default
    nc.addObserver(
      self, selector: #selector(interrupted(_:)),
      name: AVAudioSession.interruptionNotification, object: nil)
    nc.addObserver(
      self, selector: #selector(resume),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  func start(wav: Data?, pattern: [Int]?) -> Bool {
    if let p = pattern, !p.isEmpty { self.pattern = p }
    if !running {
      running = true
      step = 0
      tick()
    }
    if player == nil, let wav = wav {
      do {
        let p = try AVAudioPlayer(data: wav)
        p.numberOfLoops = -1
        p.volume = 1.0
        player = p
      } catch {
        NSLog("Kunye siren: \(error)")
      }
    }
    return play()
  }

  func stop() {
    running = false
    timer?.invalidate()
    timer = nil
    player?.stop()
    player = nil
    setTorch(false)
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  /// Oturumu açıp çalar; duyulabilir mi döner.
  @discardableResult
  private func play() -> Bool {
    guard let player = player else { return false }
    let session = AVAudioSession.sharedInstance()
    // Arka planda (kilitli ekranda) karışmayan oturum açılamaz
    // (cannotInterruptOthers): o zaman öteki sesleri kısarak çalınır.
    let background = UIApplication.shared.applicationState != .active
    let tries: [AVAudioSession.CategoryOptions] = background ? [[.duckOthers]] : [[], [.duckOthers]]
    var active = false
    for options in tries {
      do {
        try session.setCategory(.playback, mode: .default, options: options)
        try session.setActive(true)
        active = true
        break
      } catch {
        NSLog("Kunye siren oturumu: \(error)")
      }
    }
    guard active, player.isPlaying || player.play() else { return false }
    let speaker = session.currentRoute.outputs.contains { $0.portType == .builtInSpeaker }
    return speaker && session.outputVolume > 0.15
  }

  /// Arama ya da başka bir ses sireni kestiyse, kesinti bitince sürer.
  @objc private func interrupted(_ note: Notification) {
    guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
      AVAudioSession.InterruptionType(rawValue: raw) == .ended
    else { return }
    // Bildirim her iş parçacığından gelebilir; oturum ve uygulama durumu ana iş parçacığında.
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.running else { return }
      self.play()
    }
  }

  /// Uygulama öne gelince: arka planda başlatılamamış ya da kesilmiş siren çalsın.
  @objc private func resume() {
    guard running, player?.isPlaying != true else { return }
    play()
  }

  private func tick() {
    guard running else { return }
    let on = step % 2 == 0
    setTorch(on)
    if on { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    let ms = pattern[step % pattern.count]
    step += 1
    timer = Timer.scheduledTimer(withTimeInterval: Double(ms) / 1000.0, repeats: false) {
      [weak self] _ in
      self?.tick()
    }
  }

  private func setTorch(_ on: Bool) {
    guard let device = AVCaptureDevice.default(for: .video), device.hasTorch,
      device.isTorchAvailable
    else { return }
    do {
      try device.lockForConfiguration()
      device.torchMode = on ? .on : .off
      device.unlockForConfiguration()
    } catch {
      NSLog("Kunye fener: \(error)")
    }
  }
}
