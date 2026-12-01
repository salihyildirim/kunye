package tr.org.gea.kunye

import android.Manifest
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log

/// Künye ekranda değilken (kilitli ekran, cep, başka uygulama) alarm ağı
/// çalışsın: ön plan hizmeti, Android'in uygulamayı dondurmasını ve
/// kapatmasını önler. Bluetooth işi Flutter motorunda (flutter_mesh_network)
/// yürür; bu hizmet yalnızca süreci ayakta tutar ve durumu bildirimde söyler.
///
/// Motor hizmetten önce ölürse (süreç öldürüldü, telefon yeniden başladı,
/// Künye güncellendi) bildirim "dinleniyor" diye kalmaz: kişiye "Künye
/// kapandı: alarm ALINAMAZ" denir. Bunun için alarmın açık olduğu ("kurulu")
/// diskte tutulur; Dart alarmı kapatınca silinir.
class KeepAliveService : Service() {
    companion object {
        private const val TAG = "KunyeKeepAlive"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_TEXT = "text"
        private const val PREFS = "kunye_keepalive"
        private const val MODE = "mode"

        /// Uygulama öndeyken çağrılır (Android 12+ arka plandan ön plan hizmeti
        /// başlatmaz). startForegroundService değil startService: başlatma
        /// reddedilirse uygulama çökmez, false döner ve öne gelince yeniden denenir.
        /// [mode]: "listening" | "sending".
        fun start(ctx: Context, mode: String, title: String, text: String): Boolean {
            prefs(ctx).edit().putString(MODE, mode).apply()
            if (!mayRun(ctx)) return false
            return try {
                ctx.startService(
                    Intent(ctx, KeepAliveService::class.java)
                        .putExtra(EXTRA_TITLE, title)
                        .putExtra(EXTRA_TEXT, text)
                )
                true
            } catch (e: Exception) {
                Log.w(TAG, "Başlatılamadı: $e")
                false
            }
        }

        /// Alarm kapatıldı (Dart): hizmet durur, kapanış uyarısı da gerekmez.
        fun disarm(ctx: Context) {
            prefs(ctx).edit().remove(MODE).apply()
            stop(ctx)
        }

        /// true: çalışan bir hizmet durduruldu.
        fun stop(ctx: Context): Boolean = try {
            ctx.stopService(Intent(ctx, KeepAliveService::class.java))
        } catch (_: Exception) {
            false
        }

        /// Alarm açıkken kapanıp kapanmadığı: "listening" | "sending" | null.
        fun armed(ctx: Context): String? = prefs(ctx).getString(MODE, null)

        private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

        /// Android 14+: "bağlı cihaz" türü hizmet bir Bluetooth izni ister;
        /// izinsiz başlatma SecurityException verir.
        private fun mayRun(ctx: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE) return true
            return listOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE
            ).any { ctx.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }
        }
    }

    /// Ön plana bir kez alınır; sonraki durum değişikliklerinde (Bluetooth
    /// kapandı/açıldı) yalnızca bildirim güncellenir: Android 12+ arka plandaki
    /// uygulamanın startForeground'u yeniden çağırmasını reddedebilir.
    private var foreground = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            // Süreç öldürüldü, sistem hizmeti yeniden kaldırdı: Flutter motoru
            // (alarm ağı) yok. "Dinleniyor" yalanı yerine kişiye söylenir.
            armed(this)?.let { Notices.closed(this, it) }
            stopSelf()
            return START_NOT_STICKY
        }
        val n = Notices.keepAlive(
            this,
            intent.getStringExtra(EXTRA_TITLE) ?: "Telefon alarmı açık",
            intent.getStringExtra(EXTRA_TEXT) ?: ""
        )
        if (foreground) {
            Notices.update(this, Notices.KEEP_ID, n)
            return START_STICKY
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(Notices.KEEP_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
            } else {
                startForeground(Notices.KEEP_ID, n)
            }
            foreground = true
            Notices.cancelClosed(this)
        } catch (e: Exception) {
            Log.e(TAG, "Ön plan hizmeti başlatılamadı", e)
            stopSelf()
            return START_NOT_STICKY
        }
        // Süreç ölürse sistem hizmeti yeniden kaldırır: yukarıdaki uyarı için.
        return START_STICKY
    }

    /// Künye son uygulamalardan kaydırıldı: Flutter motoru (Bluetooth ağı) da
    /// gitti. Kişi bilmeli: alarm artık gelmez.
    override fun onTaskRemoved(rootIntent: Intent?) {
        armed(this)?.let { Notices.closed(this, it) }
        stopSelf()
    }
}
