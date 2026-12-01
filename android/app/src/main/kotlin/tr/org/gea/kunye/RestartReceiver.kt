package tr.org.gea.kunye

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// Telefon yeniden başladı ya da Künye güncellendi: alarm ağı Künye açılana
/// dek çalışmaz (Flutter motoru kendiliğinden kalkmaz). Alarm açıktıysa kişi
/// bilmeli: "Künye kapalı: tahliye alarmı ALINAMAZ", dokununca açılır.
class RestartReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                KeepAliveService.armed(ctx)?.let { Notices.closed(ctx, it) }
        }
    }
}
