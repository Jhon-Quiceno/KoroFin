package com.korofin.korofin_mobile

import android.app.Notification
import android.content.ComponentName
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

/**
 * Listener propio de notificaciones. A diferencia del plugin que se usaba antes, vive en el
 * proceso de la app y NO depende de que haya un motor de Flutter: Android lo vincula aunque la
 * app este cerrada, y desde aca se puede abrir la app o avisar al usuario (ver [NequiBridge]).
 */
class NequiListenerService : NotificationListenerService() {

    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        instance = null
        // El sistema puede desvincular el listener (optimizacion de bateria, actualizacion de
        // la app). Pedir el re-enlace evita quedarse sordo hasta que el usuario abra la app.
        try {
            requestRebind(ComponentName(this, NequiListenerService::class.java))
        } catch (_: Exception) {
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (!isNequi(sbn.packageName)) return
        // El resumen de un grupo no trae el texto del pago; el hijo llega por separado.
        if (sbn.notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        NequiBridge.onNotification(applicationContext, toMap(sbn))
    }

    companion object {
        @Volatile
        var instance: NequiListenerService? = null

        fun isNequi(packageName: String?): Boolean =
            packageName?.lowercase()?.contains("nequi") == true

        /** Notificaciones de Nequi que siguen en la bandeja (llegaron con la app cerrada). */
        fun activeNequi(): List<Map<String, Any?>> {
            val service = instance ?: return emptyList()
            return try {
                service.activeNotifications
                    ?.filter { isNequi(it.packageName) }
                    ?.filter { it.notification.flags and Notification.FLAG_GROUP_SUMMARY == 0 }
                    ?.map { toMap(it) }
                    ?: emptyList()
            } catch (_: SecurityException) {
                emptyList()
            }
        }

        /**
         * Texto completo de la notificacion: el cuerpo expandido (BigText) suele traer mas que el
         * texto corto, y las notificaciones agrupadas/inbox traen varias lineas.
         */
        fun toMap(sbn: StatusBarNotification): Map<String, Any?> {
            val extras = sbn.notification.extras
            val title = (extras.getCharSequence(Notification.EXTRA_TITLE_BIG)
                ?: extras.getCharSequence(Notification.EXTRA_TITLE))?.toString()
            val big = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
            val lines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
                ?.joinToString("\n") { it.toString() }
            val content = listOfNotNull(big ?: text, lines)
                .filter { it.isNotBlank() }
                .distinct()
                .joinToString("\n")
            return mapOf(
                "id" to sbn.id,
                "packageName" to sbn.packageName,
                "title" to title,
                "content" to content,
                "postTime" to sbn.postTime,
            )
        }
    }
}
