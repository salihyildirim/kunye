import AVFoundation
import AudioToolbox
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let siren = Siren()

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
        switch call.method {
        case "on":
          let args = call.arguments as? [String: Any]
          let wav = (args?["wav"] as? FlutterStandardTypedData)?.data
          let pattern = args?["pattern"] as? [Int]
          result(self.siren.start(wav: wav, pattern: pattern))
        case "off":
          self.siren.stop()
          result(true)
        case "settings":
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
          result(true)
        case "keepAlive":
          // Kilitli iPhone Bluetooth'ta Android telefonlara görünmez (Apple
          // arka plan kuralı). Dinlerken ekran kendiliğinden kilitlenmez (Dart:
          // wakelock); yakınlık sensörü cepte ekranı karartır, uygulama önde kalır.
          let mode = (call.arguments as? [String: Any])?["mode"] as? String
          UIDevice.current.isProximityMonitoringEnabled = mode == "listening"
          result(true)
        case "hold":
          result(nil) // iOS'ta karşılığı yok: deneme uygulama öndeyken çalışır
        case "readiness":
          result([String: Bool]()) // Android'e özgü ayarlar
        case "fix":
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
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

/// Telefon alarmı: INSARAG tahliye ritminde (1'er sn 3 kısa) ses; aynı ritimde
/// fener ve titreşim. `.playback` oturumu sessiz mod anahtarını aşar; ama iOS
/// uygulamaya ses seviyesini değiştirtmez: seviye çok düşükse false döner ve
/// ekibe "ses çıkmadı" bildirilir.
final class Siren {
  private var player: AVAudioPlayer?
  private var timer: Timer?
  private var step = 0
  private var pattern: [Int] = [1000, 600, 1000, 600, 1000, 2000]

  func start(wav: Data?, pattern: [Int]?) -> Bool {
    if let p = pattern, !p.isEmpty { self.pattern = p }
    let session = AVAudioSession.sharedInstance()
    if player == nil {
      guard let wav = wav else { return false }
      do {
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
        let p = try AVAudioPlayer(data: wav)
        p.numberOfLoops = -1
        p.volume = 1.0
        guard p.play() else { return false }
        player = p
      } catch {
        NSLog("Kunye siren: \(error)")
        return false
      }
      step = 0
      tick()
    }
    return session.outputVolume > 0.15
  }

  func stop() {
    timer?.invalidate()
    timer = nil
    player?.stop()
    player = nil
    setTorch(false)
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func tick() {
    let on = step % 2 == 0
    setTorch(on)
    if on { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate) }
    let ms = pattern[step % pattern.count]
    step += 1
    timer = Timer.scheduledTimer(withTimeInterval: Double(ms) / 1000.0, repeats: false) {
      [weak self] _ in
      guard let self = self, self.player != nil else { return }
      self.tick()
    }
  }

  private func setTorch(_ on: Bool) {
    guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
    do {
      try device.lockForConfiguration()
      device.torchMode = on ? .on : .off
      device.unlockForConfiguration()
    } catch {
      NSLog("Kunye fener: \(error)")
    }
  }
}
