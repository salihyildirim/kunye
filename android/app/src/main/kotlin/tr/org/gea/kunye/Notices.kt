package tr.org.gea.kunye

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/// Künye'nin bildirimleri. Kilit ekranında görünürler: kişi adı ya da görev
/// bilgisi YAZILMAZ.
object Notices {
    private const val TAG = "KunyeNotices"
    private const val CH_KEEP = "kunye_keep"
    const val CH_ALARM = "kunye_alarm"
    private const val CH_WARN = "kunye_warn"
    const val KEEP_ID = 0x4B01
    private const val ALARM_ID = 0x4B02
    private const val CLOSED_ID = 0x4B03
    private const val RED = 0xFFC62828.toInt()

    private fun manager(ctx: Context): NotificationManager? =
        ctx.getSystemService(NotificationManager::class.java)

    /// Kanallar bir kez kurulur; tekrar çağrı bir şey değiştirmez.
    fun channels(ctx: Context) {
        val nm = manager(ctx) ?: return
        nm.createNotificationChannel(
            NotificationChannel(CH_KEEP, "Alarm dinleme", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Künye ekranda değilken tahliye alarmının dinlendiğini gösterir."
                setShowBadge(false)
            })
        nm.createNotificationChannel(
            NotificationChannel(CH_ALARM, "Tahliye alarmı", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Kilitli ekranda tahliye alarmı ekranını açar."
                setSound(null, null) // siren uygulamanın kendisinden, alarm ses kanalında
                enableVibration(false) // titreşim de INSARAG ritminde, uygulamadan
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            })
        nm.createNotificationChannel(
            NotificationChannel(CH_WARN, "Alarm uyarıları", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Telefon alarmı alınamaz hale gelince uyarır."
            })
    }

    /// Künye'yi öne getirir (zaten açıksa aynı ekran; ikinci kopya açılmaz).
    private fun openApp(ctx: Context): PendingIntent = PendingIntent.getActivity(
        ctx, 0,
        Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )

    /// Ön plan hizmetinin kalıcı bildirimi: alarm ağının durumu.
    fun keepAlive(ctx: Context, title: String, text: String): Notification {
        channels(ctx)
        val b = Notification.Builder(ctx, CH_KEEP)
            .setSmallIcon(R.drawable.ic_stat_kunye)
            .setContentTitle(title)
            .setContentText(text)
            .setOngoing(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .setContentIntent(openApp(ctx))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        return b.build()
    }

    /// Çalan alarm: ekran kapalı/kilitliyse alarm ekranını tam ekran açar,
    /// telefon kullanılıyorsa üstte belirir. "ALDIM" ya da uzaktan susunca kalkar.
    fun alarm(ctx: Context, title: String, text: String) {
        channels(ctx)
        val open = openApp(ctx)
        val n = Notification.Builder(ctx, CH_ALARM)
            .setSmallIcon(R.drawable.ic_stat_kunye)
            .setContentTitle(title)
            .setContentText(text)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setColor(RED)
            .setContentIntent(open)
            .setFullScreenIntent(open, true)
            .build()
        notify(ctx, ALARM_ID, n)
    }

    fun cancelAlarm(ctx: Context) = cancel(ctx, ALARM_ID)

    /// Alarm açıkken Künye kapandı (son uygulamalardan kaydırıldı, süreç
    /// öldürüldü, telefon yeniden başladı, uygulama güncellendi): alarm ağı
    /// (Flutter motoru) da gitti. [mode]: "listening" | "sending".
    fun closed(ctx: Context, mode: String) {
        channels(ctx)
        val listening = mode == "listening"
        val n = Notification.Builder(ctx, CH_WARN)
            .setSmallIcon(R.drawable.ic_stat_kunye)
            .setContentTitle(
                if (listening) "Künye kapalı: tahliye alarmı ALINAMAZ"
                else "Künye kapalı: telefon alarmı GÖNDERİLEMEZ"
            )
            .setContentText(
                if (listening) "Yeniden dinlemek için dokunup açın." else "Yeniden açmak için dokunun."
            )
            .setAutoCancel(true)
            .setColor(RED)
            .setContentIntent(openApp(ctx))
            .build()
        notify(ctx, CLOSED_ID, n)
    }

    fun cancelClosed(ctx: Context) = cancel(ctx, CLOSED_ID)

    /// Kalıcı bildirimin metnini değiştirir (ön plan hizmeti yeniden başlatılmaz).
    fun update(ctx: Context, id: Int, n: Notification) = notify(ctx, id, n)

    /// Bildirim izni yoksa sistem bildirimi sessizce düşürür; hata fırlatmaz.
    private fun notify(ctx: Context, id: Int, n: Notification) {
        try {
            manager(ctx)?.notify(id, n)
        } catch (e: Exception) {
            Log.e(TAG, "Bildirim gösterilemedi", e)
        }
    }

    private fun cancel(ctx: Context, id: Int) {
        try {
            manager(ctx)?.cancel(id)
        } catch (_: Exception) {
        }
    }
}
