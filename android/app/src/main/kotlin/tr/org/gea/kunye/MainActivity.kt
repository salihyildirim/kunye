package tr.org.gea.kunye

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// Telefon alarmı: INSARAG tahliye ritminde (1'er sn 3 kısa) ses — alarm
/// kanalında, en yüksek seviyede —, aynı ritimde titreşim ve fener. Telefon
/// kilitliyse ekranı açar ve alarm ekranını kilidin üstünde gösterir (tam
/// ekran bildirim). Künye ekranda değilken alarm ağını KeepAliveService
/// ayakta tutar. GEA Mesh konum bulucu sireninden türetildi.
class MainActivity : FlutterActivity() {
    private companion object {
        const val TAG = "KunyeAlarm"
        const val REQ_NOTIFY = 0x4B4E
    }

    private var player: MediaPlayer? = null
    private var pattern = longArrayOf(1000, 600, 1000, 600, 1000, 2000)
    private var flashing = false
    private var wakeLock: PowerManager.WakeLock? = null
    private var holdLock: PowerManager.WakeLock? = null
    private var prevVolume: Int? = null
    private val handler = Handler(Looper.getMainLooper())

    /// Ekranda mı (izin penceresi yalnızca öndeyken açılır).
    private var visible = false

    /// Bildirim izni bu açılışta soruldu mu (her öne gelişte yeniden sorulmaz).
    private var askedNotifications = false

    /// Kurulum sırası: Bluetooth izni (paket) → bildirim → pil → tam ekran.
    /// Her biri açılış başına bir kez, pencereler üst üste binmeden sorulur.
    private var askedBattery = false
    private var askedFullScreen = false
    private var setupNext = false

    override fun onResume() {
        super.onResume()
        visible = true
        if (setupNext) {
            setupNext = false
            askSetup()
        }
    }

    @Deprecated("FlutterActivity hâlâ bu yolu kullanıyor")
    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, perms, results)
        // Pencere kapanınca etkinlik öne gelir; sıradaki ayar orada sorulur.
        if (code == REQ_NOTIFY) setupNext = true
    }

    override fun onPause() {
        visible = false
        super.onPause()
    }

    /// Ana ekranda geri tuşu Künye'yi kapatmaz, arka plana alır (Android 12+
    /// sistem davranışı). Kapansaydı Flutter motoru, yani alarm ağı da kapanırdı.
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Yeni geri hareketi yolunda (Android 16+'da zorunlu) da aynısı: ana
        // ekranda Flutter yakalamaz, sistem ise bildirimden açılmış görevi
        // BİTİRİR (yalnızca simgeyle açılanı arka plana alır). İç sayfalarda
        // Flutter'ın yakalayıcısı bundan sonra kaydolur ve önce o çalışır.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT,
                OnBackInvokedCallback { moveTaskToBack(true) })
        }
    }

    /// Alarm çalarken geri hareketi yutulur: "ALDIM · SUSTUR" tek çıkış.
    /// Android 16+ (hedef SDK 36) geri hareketini yalnızca bu yoldan verir ve
    /// Dart'taki didPopRoute'a uğramadan uygulamayı arka plana alırdı; eski
    /// yolda geri tuşunu Dart yutar.
    private var backBlock: OnBackInvokedCallback? = null

    private fun blockBack(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || on == (backBlock != null)) return
        if (on) {
            backBlock = OnBackInvokedCallback {}.also {
                onBackInvokedDispatcher.registerOnBackInvokedCallback(
                    OnBackInvokedDispatcher.PRIORITY_OVERLAY, it)
            }
        } else {
            backBlock?.let { onBackInvokedDispatcher.unregisterOnBackInvokedCallback(it) }
            backBlock = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kunye/alarm")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Döner: ses GERÇEKTEN duyulur durumda mı. false ekibe "ses
                    // çıkmadı" diye gider; titreşim ve fener yine de çalışır.
                    "on" -> {
                        call.argument<List<Int>>("pattern")
                            ?.takeIf { it.isNotEmpty() }
                            ?.let { p -> pattern = LongArray(p.size) { p[it].toLong() } }
                        // Önce bildirim: ekran kapalı/kilitliyken alarm ekranını
                        // tam ekran açar (Künye arka planda ya da başka uygulama öndeyken de).
                        Notices.alarm(
                            this,
                            call.argument<String>("title") ?: "TAHLİYE ALARMI",
                            call.argument<String>("text") ?: ""
                        )
                        val audible = startSound(call.argument<ByteArray>("wav"))
                        startVibration()
                        startStrobe()
                        wake(true)
                        blockBack(true)
                        Log.i(TAG, "on -> audible=$audible")
                        result.success(audible)
                    }
                    "off" -> {
                        stopAll()
                        result.success(true)
                    }
                    // Künye ekranda değilken alarm ağı çalışsın (ön plan hizmeti).
                    "keepAlive" -> result.success(
                        keepAlive(
                            call.argument<String>("mode") ?: "off",
                            call.argument<String>("title") ?: "",
                            call.argument<String>("text") ?: ""
                        )
                    )
                    // Kilitli ekranda deneme: zamanlayıcı işlemci uyurken durmasın.
                    "hold" -> {
                        hold(call.argument<Number>("ms")?.toLong() ?: 0L)
                        result.success(null)
                    }
                    "readiness" -> result.success(readiness())
                    "fix" -> {
                        fix(call.argument<String>("what"))
                        result.success(null)
                    }
                    // İzin reddedildiyse: uygulamanın kendi ayar sayfası.
                    "settings" -> {
                        try {
                            startActivity(
                                android.content.Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                    .setData(android.net.Uri.fromParts("package", packageName, null))
                            )
                            result.success(true)
                        } catch (e: Exception) {
                            Log.w(TAG, "settings: $e")
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// [mode]: "off" | "sending" | "listening". Başlatılamazsa (uygulama arka
    /// plandayken Android 12+ izin vermez) false: Dart öne gelince yeniden dener.
    private fun keepAlive(mode: String, title: String, text: String): Boolean {
        if (mode == "off") {
            KeepAliveService.disarm(this)
            return true
        }
        askSetup()
        return KeepAliveService.start(this, mode, title, text)
    }

    /// Alarmın kilitli ekranda çalması için gereken ayarları kullanıcı aramasın:
    /// eksik olanın penceresi kendiliğinden açılır, kullanıcı yalnız "İzin ver"
    /// der. Öndeyken ve Bluetooth izni penceresinden SONRA (keepAlive) çağrılır.
    /// Reddedilen ayar bu açılışta yeniden sorulmaz; kartta uyarısı kalır.
    private fun askSetup() {
        if (!visible) return
        // 1) Android 13+: bildirim izni yoksa kilitli ekranda alarm ekranı açılamaz.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !askedNotifications &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            askedNotifications = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
            return
        }
        // 2) Pil kısıtlaması: Samsung/Xiaomi uzun beklemede Künye'yi kapatabilir.
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (!askedBattery && !pm.isIgnoringBatteryOptimizations(packageName)) {
            askedBattery = true
            if (askBattery()) {
                setupNext = true
                return
            }
        }
        // 3) Android 14+: tam ekran izni (elle kurulan APK'da çoğunlukla zaten açık).
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE && !askedFullScreen &&
            !nm.canUseFullScreenIntent()
        ) {
            askedFullScreen = true
            fix("fullScreen")
        }
    }

    /// Sistemin "pil kısıtlaması kaldırılsın mı" penceresi (tek dokunuş).
    private fun askBattery(): Boolean = try {
        startActivity(
            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                .setData(Uri.parse("package:$packageName"))
        )
        true
    } catch (e: Exception) {
        Log.w(TAG, "battery: $e")
        false
    }

    private fun hold(ms: Long) {
        try {
            val lock = holdLock ?: (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "kunye:deneme")
                .apply { setReferenceCounted(false) }
                .also { holdLock = it }
            lock.acquire(ms.coerceIn(1_000L, 120_000L))
        } catch (e: Exception) {
            Log.w(TAG, "hold: $e")
        }
    }

    /// Alarmın kilitli ekranda çalabilmesi için gereken ayarlar (false = eksik).
    private fun readiness(): Map<String, Boolean> {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        Notices.channels(this)
        val permitted = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val channel = nm.getNotificationChannel(Notices.CH_ALARM)?.importance ?: 0
        return mapOf(
            "notifications" to (permitted && nm.areNotificationsEnabled() &&
                channel >= NotificationManager.IMPORTANCE_HIGH),
            "fullScreen" to (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
                nm.canUseFullScreenIntent()),
            "battery" to pm.isIgnoringBatteryOptimizations(packageName)
        )
    }

    /// Eksik ayarı düzeltecek yeri açar: önce izin penceresi, olmazsa ayar sayfası.
    private fun fix(what: String?) {
        val app = Uri.fromParts("package", packageName, null)
        try {
            when (what) {
                "notifications" -> {
                    val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                        PackageManager.PERMISSION_GRANTED
                    if (!granted && !askedNotifications) {
                        askedNotifications = true
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIFY)
                    } else {
                        startActivity(
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        )
                    }
                }
                "fullScreen" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    startActivity(
                        Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                            .setData(Uri.parse("package:$packageName"))
                    )
                }
                "battery" -> if (!askBattery()) {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(app))
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "fix $what: $e")
            try {
                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(app))
            } catch (_: Exception) {
            }
        }
    }

    private fun startSound(wav: ByteArray?): Boolean {
        if (player != null) return audible()
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        try {
            // Cebe konmuş, sessize alınmış telefon da duyulmalı; alarm bitince
            // kullanıcının kendi alarm sesi seviyesi geri gelir.
            prevVolume = audio.getStreamVolume(AudioManager.STREAM_ALARM)
            audio.setStreamVolume(
                AudioManager.STREAM_ALARM,
                audio.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0)
        } catch (e: Exception) {
            Log.e(TAG, "Alarm sesi yükseltilemedi", e)
        }
        // Önce uygulamanın tahliye sesi; olmazsa sistemin alarm/zil/bildirim tonları.
        val sources = mutableListOf<(MediaPlayer) -> Unit>()
        if (wav != null) {
            sources.add { p ->
                val f = File(cacheDir, "kunye_tahliye.wav")
                f.writeBytes(wav)
                p.setDataSource(f.path)
            }
        }
        for (type in intArrayOf(
            RingtoneManager.TYPE_ALARM, RingtoneManager.TYPE_RINGTONE, RingtoneManager.TYPE_NOTIFICATION)) {
            val uri = RingtoneManager.getDefaultUri(type) ?: continue
            sources.add { p -> p.setDataSource(this, uri) }
        }
        for (source in sources) {
            try {
                player = MediaPlayer().apply {
                    // Öznitelikler kaynaktan önce: bazı cihazlar kanalı orada bağlar.
                    setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                            .build())
                    source(this)
                    isLooping = true
                    setVolume(1f, 1f)
                    prepare()
                    start()
                }
                return audible()
            } catch (e: Exception) {
                Log.e(TAG, "Ses kaynağı başarısız", e)
                try { player?.release() } catch (_: Exception) {}
                player = null
            }
        }
        Log.e(TAG, "Hiçbir ses kaynağı çalışmadı")
        return false
    }

    /// "Tam sessizlik" rahatsız etme modu ya da sıfır alarm sesi: çalıyor ama duyulmaz.
    private fun audible(): Boolean {
        return try {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            // Rahatsız Etmeyin: tam sessizlik alarmı susturur; öncelik kipinde de
            // kullanıcı "Alarmlar" istisnasını kapattıysa (Android 9+) sistem susturur.
            val muted = when (nm.currentInterruptionFilter) {
                NotificationManager.INTERRUPTION_FILTER_NONE -> true
                NotificationManager.INTERRUPTION_FILTER_PRIORITY ->
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
                        (nm.notificationPolicy.priorityCategories and
                            NotificationManager.Policy.PRIORITY_CATEGORY_ALARMS) == 0
                else -> false
            }
            !muted && audio.getStreamVolume(AudioManager.STREAM_ALARM) > 0
        } catch (_: Exception) {
            false
        }
    }

    private fun startVibration() {
        try {
            @Suppress("DEPRECATION")
            val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            // Kapalı/açık sırası: 0 bekle, sonra desen; baştan tekrar.
            val timings = longArrayOf(0) + pattern
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                vibrator.vibrate(
                    VibrationEffect.createWaveform(timings, 0),
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
            } else {
                @Suppress("DEPRECATION")
                vibrator.vibrate(timings, 0)
            }
        } catch (e: Exception) {
            Log.e(TAG, "Titreşim başarısız", e)
        }
    }

    private fun torchId(camera: CameraManager): String? = try {
        camera.cameraIdList.firstOrNull {
            camera.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }
    } catch (_: Exception) {
        null
    }

    /// Fener sesle aynı ritimde yanıp söner (kamera kullanımdaysa sessizce vazgeçer).
    private fun startStrobe() {
        if (flashing) return
        val camera = getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val id = torchId(camera) ?: return
        flashing = true
        fun step(i: Int) {
            if (!flashing) return
            try {
                camera.setTorchMode(id, i % 2 == 0)
            } catch (_: Exception) {
                flashing = false
                return
            }
            handler.postDelayed({ step((i + 1) % pattern.size) }, pattern[i])
        }
        step(0)
    }

    /// Kilitli telefonda ekranı aç, alarm ekranını kilidin üstünde göster.
    private fun wake(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
        // Çalarken ekran kapanmasın; her alarmda kilit yeniden alınır (60 sn'lik
        // ilk kilit ikinci alarmda dolmuş olabilir).
        if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (on) {
            try { wakeLock?.takeIf { it.isHeld }?.release() } catch (_: Exception) {}
            wakeLock = null
            try {
                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                @Suppress("DEPRECATION")
                wakeLock = pm.newWakeLock(
                    PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                    "kunye:alarm").apply { acquire(60_000) }
            } catch (e: Exception) {
                Log.e(TAG, "Ekran uyandırılamadı", e)
            }
        } else if (!on) {
            try { wakeLock?.takeIf { it.isHeld }?.release() } catch (_: Exception) {}
            wakeLock = null
        }
    }

    private fun stopAll() {
        Notices.cancelAlarm(this)
        try { player?.stop() } catch (_: Exception) {}
        try { player?.release() } catch (_: Exception) {}
        player = null
        prevVolume?.let { v ->
            try {
                (getSystemService(Context.AUDIO_SERVICE) as AudioManager)
                    .setStreamVolume(AudioManager.STREAM_ALARM, v, 0)
            } catch (_: Exception) {}
        }
        prevVolume = null
        flashing = false
        handler.removeCallbacksAndMessages(null)
        try {
            val camera = getSystemService(Context.CAMERA_SERVICE) as CameraManager
            torchId(camera)?.let { camera.setTorchMode(it, false) }
        } catch (_: Exception) {}
        try {
            @Suppress("DEPRECATION")
            (getSystemService(Context.VIBRATOR_SERVICE) as Vibrator).cancel()
        } catch (_: Exception) {}
        wake(false)
        blockBack(false)
    }

    override fun onDestroy() {
        stopAll()
        try { holdLock?.takeIf { it.isHeld }?.release() } catch (_: Exception) {}
        // Flutter motoru (alarm ağı) bu ekranla birlikte kapanır: hizmet
        // "dinleniyor" diye kalmasın, kişi alarmın artık gelmediğini bilsin.
        // (Yapılandırma değişiminde ekran hemen yeniden açılır, hizmeti de kurar.)
        if (KeepAliveService.stop(this) && !isChangingConfigurations) {
            KeepAliveService.armed(this)?.let { Notices.closed(this, it) }
        }
        super.onDestroy()
    }
}
