package com.korofin.korofin_mobile

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.View
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Puente entre el listener nativo ([NequiListenerService]) y Dart.
 *
 * Flujo cuando llega un pago de Nequi:
 *  1. Se guarda en [pending] (memoria del proceso; Dart lo recoge con `takePending`).
 *  2. Si Dart esta escuchando, se le avisa con `pendingAvailable`.
 *  3. Si la app NO esta en primer plano: se publica una notificacion de alta prioridad con
 *     fullScreenIntent (respaldo) y, si el usuario concedio "Mostrar sobre otras apps", se abre
 *     la app directamente para mostrar el formulario.
 */
object NequiBridge {
    const val CHANNEL = "korofin/nequi"
    private const val ALERT_CHANNEL_ID = "nequi_capture_alert"
    private const val ALERT_NOTIFICATION_ID = 4101
    private const val MAX_PENDING = 20
    private const val MAX_SEEN = 50

    // Mismas palabras clave que `NequiNotificationParser` (Dart). Es solo un prefiltro para no
    // abrir la app por promociones de Nequi; el parser de Dart sigue siendo quien decide.
    private val PAYMENT_HINT = Regex(
        "pagaste|enviaste|transferiste|compraste|te envi[oó]|te enviaron|env[ií]o exitoso|" +
            "pago exitoso|recibiste|te lleg[oó]",
        RegexOption.IGNORE_CASE,
    )

    private val handler = Handler(Looper.getMainLooper())
    private val pending = ArrayList<Map<String, Any?>>()
    private val seen = LinkedHashSet<String>()

    @Volatile
    private var channel: MethodChannel? = null

    @Volatile
    private var dartReady = false

    /** `true` mientras MainActivity esta visible (resumed). */
    @Volatile
    var activityResumed = false

    fun attach(messenger: BinaryMessenger, context: Context) {
        val appContext = context.applicationContext
        val methodChannel = MethodChannel(messenger, CHANNEL)
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "setDartReady" -> {
                    dartReady = call.arguments as? Boolean ?: false
                    if (dartReady) rebindListenerIfNeeded(appContext)
                    result.success(null)
                }
                "takePending" -> result.success(takePending(appContext))
                "activeNotifications" -> result.success(NequiListenerService.activeNequi())
                "isOverlayGranted" -> result.success(Settings.canDrawOverlays(appContext))
                "openOverlaySettings" -> {
                    startSettings(
                        appContext,
                        Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:${appContext.packageName}"),
                        ),
                    )
                    result.success(true)
                }
                "isBatteryOptimizationIgnored" -> {
                    val pm = appContext.getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(appContext.packageName))
                }
                "openBatterySettings" -> {
                    startSettings(appContext, Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    result.success(true)
                }
                "isListenerEnabled" ->
                    result.success(
                        NotificationManagerCompat.getEnabledListenerPackages(appContext)
                            .contains(appContext.packageName),
                    )
                else -> result.notImplemented()
            }
        }
        channel = methodChannel
    }

    fun detach() {
        dartReady = false
        channel?.setMethodCallHandler(null)
        channel = null
    }

    private fun startSettings(context: Context, intent: Intent) {
        context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /** Si el permiso esta concedido pero el servicio no esta conectado, pide re-enlazarlo. */
    private fun rebindListenerIfNeeded(context: Context) {
        val enabled = NotificationManagerCompat.getEnabledListenerPackages(context)
            .contains(context.packageName)
        if (enabled && NequiListenerService.instance == null) {
            try {
                android.service.notification.NotificationListenerService.requestRebind(
                    android.content.ComponentName(context, NequiListenerService::class.java),
                )
            } catch (_: Exception) {
            }
        }
    }

    fun onNotification(context: Context, data: Map<String, Any?>) {
        val text = "${data["title"] ?: ""} ${data["content"] ?: ""}"
        if (!PAYMENT_HINT.containsMatchIn(text)) return

        // El sistema repite onNotificationPosted cuando la app de origen actualiza la misma
        // notificacion; no hay que reabrir la app por eso.
        val key = "${data["id"]}|${data["title"]}|${data["content"]}"
        synchronized(pending) {
            if (!seen.add(key)) return
            if (seen.size > MAX_SEEN) seen.remove(seen.first())
            pending.add(data)
            while (pending.size > MAX_PENDING) pending.removeAt(0)
        }

        handler.post {
            if (dartReady) channel?.invokeMethod("pendingAvailable", null)
            if (!activityResumed) surface(context, text)
        }
    }

    private fun takePending(context: Context): List<Map<String, Any?>> {
        // Dart ya lo tiene: el aviso de respaldo deja de tener sentido.
        NotificationManagerCompat.from(context).cancel(ALERT_NOTIFICATION_ID)
        synchronized(pending) {
            val copy = ArrayList(pending)
            pending.clear()
            return copy
        }
    }

    private fun openAppIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java).addFlags(
            Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT,
        )

    /** App en segundo plano o cerrada: respaldo (notificacion) + apertura directa si se puede. */
    private fun surface(context: Context, text: String) {
        postAlertNotification(context, text)
        if (Settings.canDrawOverlays(context)) launchApp(context)
    }

    /**
     * Android 10+ bloquea abrir actividades desde segundo plano, salvo que la app tenga
     * SYSTEM_ALERT_WINDOW concedido. Desde Android 15 ademas se exige que la app tenga una
     * ventana de superposicion VISIBLE en ese momento; por eso se agrega una vista de 1x1 px
     * transparente durante el arranque. Si el sistema igual lo bloquea, no lanza excepcion: el
     * usuario sigue teniendo la notificacion de respaldo.
     */
    private fun launchApp(context: Context) {
        val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val anchor = View(context)
        var attached = false
        try {
            val params = WindowManager.LayoutParams(
                1, 1,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE,
                PixelFormat.TRANSLUCENT,
            )
            windowManager.addView(anchor, params)
            attached = true
        } catch (_: Exception) {
        }
        try {
            context.startActivity(openAppIntent(context))
        } catch (_: Exception) {
        }
        if (attached) {
            handler.postDelayed({
                try {
                    windowManager.removeView(anchor)
                } catch (_: Exception) {
                }
            }, 2000)
        }
    }

    private fun postAlertNotification(context: Context, text: String) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    ALERT_CHANNEL_ID,
                    "Captura de pagos (Nequi)",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "Avisa cuando se detecta un pago de Nequi para agregarlo a KoroFin."
                },
            )
        }
        val openIntent = PendingIntent.getActivity(
            context,
            0,
            openAppIntent(context),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification = NotificationCompat.Builder(context, ALERT_CHANNEL_ID)
            .setSmallIcon(context.applicationInfo.icon)
            .setContentTitle("KoroFin: ¿agregar este movimiento?")
            .setContentText(text.trim())
            .setStyle(NotificationCompat.BigTextStyle().bigText(text.trim()))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_EVENT)
            .setAutoCancel(true)
            .setContentIntent(openIntent)
            .addAction(0, "Agregar", openIntent)
            .setFullScreenIntent(openIntent, true)
            .build()
        try {
            NotificationManagerCompat.from(context).notify(ALERT_NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Sin permiso POST_NOTIFICATIONS (Android 13+): no hay respaldo posible.
        }
    }
}
