package com.garabu.app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.util.Base64
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import com.google.android.gms.tasks.Tasks
import com.google.firebase.FirebaseApp
import com.google.firebase.auth.FirebaseAuth
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.Query
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.TimeUnit
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Worker nativo de Android (WorkManager) que mantiene vivo el Home Widget y las
 * notificaciones de pareja/vitales en segundo plano cada 15 min, incluso con la app cerrada.
 */
class GarabuBackgroundSyncWorker(
    appContext: Context,
    workerParams: WorkerParameters
) : Worker(appContext, workerParams) {

    override fun doWork(): Result {
        val ctx = applicationContext
        val prefs = ctx.getSharedPreferences(GarabuHomeWidgetProvider.PREFS_NAME, Context.MODE_PRIVATE)
        if (prefs.getBoolean("is_unlinked", false)) {
            return Result.success()
        }

        val petId = prefs.getString("pet_id", "") ?: ""
        val coupleId = prefs.getString("couple_id", "") ?: ""
        val userId = prefs.getString("user_id", "") ?: ""
        if (petId.isBlank() || coupleId.isBlank() || userId.isBlank()) {
            // Al menos refrescar decaimiento local del widget
            GarabuHomeWidgetProvider.updateAllWidgets(ctx)
            return Result.success()
        }

        try {
            if (FirebaseApp.getApps(ctx).isEmpty()) {
                FirebaseApp.initializeApp(ctx)
            }
            val authUser = FirebaseAuth.getInstance().currentUser
            if (authUser == null) {
                GarabuHomeWidgetProvider.updateAllWidgets(ctx)
                return Result.success()
            }

            val db = FirebaseFirestore.getInstance()
            val coupleSnap = Tasks.await(db.collection("couples").document(coupleId).get(), 12, TimeUnit.SECONDS)
            val petSnap = Tasks.await(db.collection("pets").document(petId).get(), 12, TimeUnit.SECONDS)

            if (!coupleSnap.exists() || !petSnap.exists()) {
                return Result.success()
            }

            val cData = coupleSnap.data ?: return Result.success()
            val pData = petSnap.data ?: return Result.success()

            val user1Id = cData["user1Id"] as? String ?: ""
            val user2Id = cData["user2Id"] as? String ?: ""
            val guestId = cData["guestVisitUserId"] as? String ?: ""
            val guestExpStr = cData["guestVisitExpiresAt"] as? String
            val guestExpired = guestExpStr != null && parseIsoMillis(guestExpStr) in 1..System.currentTimeMillis()
            val stillMember = userId == user1Id || userId == user2Id || (userId == guestId && !guestExpired)

            if (!stillMember) {
                // Fue desvinculado, perdió custodia o venció su visita 24h -> limpiar widget
                prefs.edit().clear().putBoolean("is_unlinked", true).apply()
                File(ctx.filesDir, "garabu_widget_pet.png").delete()
                File(ctx.filesDir, "garabu_widget_note.png").delete()
                GarabuHomeWidgetProvider.updateAllWidgets(ctx)
                cancel(ctx)
                return Result.success()
            }

            val settings = loadNotificationSettings(ctx)
            val nowMs = System.currentTimeMillis()

            // 1. Vitales actualizados desde Firestore
            val petName = (pData["name"] as? String)?.ifBlank { "Garabu" } ?: "Garabu"
            val isSleeping = pData["isSleeping"] as? Boolean ?: false
            val hungerBase = (pData["hungerValue"] as? Number)?.toDouble() ?: 1.0
            val thirstBase = (pData["thirstValue"] as? Number)?.toDouble() ?: 1.0
            val energyBase = (pData["energyValue"] as? Number)?.toDouble() ?: 1.0
            val happyBase = (pData["happinessValue"] as? Number)?.toDouble() ?: 1.0

            val lastFedMs = parseIsoMillis(pData["lastFedAt"] as? String) ?: nowMs
            val lastWateredMs = parseIsoMillis(pData["lastWateredAt"] as? String) ?: nowMs
            val lastPettedMs = parseIsoMillis(pData["lastPettedAt"] as? String) ?: nowMs
            val sleepStartedMs = parseIsoMillis(pData["sleepStartedAt"] as? String) ?: nowMs
            val lastSleptMs = parseIsoMillis(pData["lastSleptAt"] as? String) ?: nowMs

            val hungerPct = computeVitalPercent(hungerBase, lastFedMs, nowMs, 8.0, false)
            val thirstPct = computeVitalPercent(thirstBase, lastWateredMs, nowMs, 6.0, false)
            val happyPct = computeVitalPercent(happyBase, lastPettedMs, nowMs, 10.0, false)
            val energyPct = if (isSleeping) {
                computeVitalPercent(energyBase, sleepStartedMs, nowMs, 7.5, true)
            } else {
                computeVitalPercent(energyBase, lastSleptMs, nowMs, 12.0, false)
            }

            // 2. Racha diaria
            val streak = (cData["streak"] as? Number)?.toInt() ?: 1
            val isStreakFrozen = cData["isStreakFrozen"] as? Boolean ?: false
            val todayIso = todayIsoLocal()
            val u1Date = cData["user1LastInteractionDate"] as? String ?: ""
            val u2Date = cData["user2LastInteractionDate"] as? String ?: ""
            val isSolo = user2Id.isBlank()
            val litToday = !isStreakFrozen && (if (isSolo) u1Date == todayIso else (u1Date == todayIso && u2Date == todayIso))

            val editor = prefs.edit()
            editor.putBoolean("is_unlinked", false)
            editor.putString("pet_name", petName)
            editor.putInt("streak", streak)
            editor.putString("streak_lit_date", if (litToday) todayIso else "")
            editor.putBoolean("is_streak_frozen", isStreakFrozen)
            editor.putBoolean("is_sleeping", isSleeping)
            editor.putFloat("hunger_base", hungerBase.toFloat())
            editor.putFloat("thirst_base", thirstBase.toFloat())
            editor.putFloat("energy_base", energyBase.toFloat())
            editor.putFloat("happiness_base", happyBase.toFloat())
            editor.putLong("last_fed_ms", lastFedMs)
            editor.putLong("last_watered_ms", lastWateredMs)
            editor.putLong("last_petted_ms", lastPettedMs)
            editor.putLong("sleep_started_ms", sleepStartedMs)
            editor.putLong("last_slept_ms", lastSleptMs)
            editor.putInt("hunger", hungerPct)
            editor.putInt("thirst", thirstPct)
            editor.putInt("energy", energyPct)
            editor.putInt("happiness", happyPct)

            // 3. Notita recibida para el Widget (solo las enviadas por tu pareja, vigentes <24h)
            val partnerName = if (userId == user1Id) {
                (cData["user2Name"] as? String)?.ifBlank { "Tu pareja" } ?: "Tu pareja"
            } else {
                (cData["user1Name"] as? String)?.ifBlank { "Tu pareja" } ?: "Tu pareja"
            }

            @Suppress("UNCHECKED_CAST")
            val widgetNoteRoot = cData["widgetNote"] as? Map<String, Any?>
            var newestNote: Map<String, Any?>? = null
            var newestNoteUpdatedAt = ""
            if (widgetNoteRoot != null) {
                @Suppress("UNCHECKED_CAST")
                val targeted = widgetNoteRoot["for_$userId"] as? Map<String, Any?>
                val candidate = targeted ?: if (widgetNoteRoot["imageDataUrl"] is String) widgetNoteRoot else null
                if (candidate != null) {
                    val senderId = candidate["senderId"] as? String ?: ""
                    val expMs = parseIsoMillis(candidate["expiresAt"] as? String) ?: 0L
                    val isExpired = expMs > 0L && nowMs >= expMs
                    val isForMe = targeted != null || senderId != userId
                    if (!isExpired && isForMe) {
                        newestNote = candidate
                        newestNoteUpdatedAt = candidate["updatedAt"] as? String ?: ""
                    }
                }
            }

            if (newestNote != null) {
                val prevSeenNote = prefs.getString("last_seen_note_at", "") ?: ""
                val dataUrl = newestNote["imageDataUrl"] as? String ?: ""
                val author = newestNote["senderName"] as? String ?: partnerName
                val caption = newestNote["caption"] as? String ?: ""
                val expMs = parseIsoMillis(newestNote["expiresAt"] as? String) ?: 0L
                val bytes = decodeDataUriBytes(dataUrl)
                if (bytes != null && bytes.isNotEmpty()) {
                    File(ctx.filesDir, "garabu_widget_note.png").writeBytes(bytes)
                    editor.putBoolean("has_note", true)
                    editor.putString("note_author", author)
                    editor.putString("note_caption", caption)
                    editor.putLong("note_expires_at_ms", expMs)
                    if (newestNoteUpdatedAt.isNotBlank() && newestNoteUpdatedAt != prevSeenNote) {
                        editor.putString("last_seen_note_at", newestNoteUpdatedAt)
                        if (settings.optBoolean("partnerActivityEnabled", true)) {
                            sendNotification(
                                ctx,
                                301,
                                "$author te dejó una notita",
                                if (caption.isNotBlank()) caption else "Toca el widget o abre Garabu para verla.",
                                "view_note"
                            )
                        }
                    }
                }
            } else {
                File(ctx.filesDir, "garabu_widget_note.png").delete()
                editor.putBoolean("has_note", false)
                editor.putLong("note_expires_at_ms", 0L)
            }

            // 4. Notificaciones de eventos de pareja en segundo plano
            // 4a. Solicitud de custodia
            @Suppress("UNCHECKED_CAST")
            val custody = cData["activeCustodyRequest"] as? Map<String, Any?>
            if (custody != null) {
                val reqBy = custody["requesterId"] as? String ?: ""
                val reqAt = custody["requestedAt"] as? String ?: ""
                val prevCustody = prefs.getString("last_seen_custody_at", "") ?: ""
                if (reqBy.isNotBlank() && reqBy != userId && reqAt.isNotBlank() && reqAt != prevCustody) {
                    editor.putString("last_seen_custody_at", reqAt)
                    sendNotification(
                        ctx,
                        302,
                        "Solicitud de custodia de $petName",
                        "$partnerName envió una solicitud de custodia. Entra a Ajustes para responder.",
                        null
                    )
                }
            }

            // 4b. Nueva carta de pareja (subcolección couples/{coupleId}/letters)
            try {
                val letterQuery = Tasks.await(
                    db.collection("couples")
                        .document(coupleId)
                        .collection("letters")
                        .orderBy("createdAt", Query.Direction.DESCENDING)
                        .limit(1)
                        .get(),
                    8,
                    TimeUnit.SECONDS
                )
                val latestDoc = letterQuery.documents.firstOrNull()
                if (latestDoc != null) {
                    val lData = latestDoc.data ?: emptyMap()
                    val sender = lData["senderId"] as? String ?: ""
                    val isRead = lData["isRead"] as? Boolean ?: false
                    val letterId = latestDoc.id
                    val prevLetter = prefs.getString("last_seen_letter_id", "") ?: ""
                    if (!isRead && sender.isNotBlank() && sender != userId && letterId != prevLetter) {
                        editor.putString("last_seen_letter_id", letterId)
                        if (settings.optBoolean("lettersEnabled", true)) {
                            sendNotification(
                                ctx,
                                303,
                                "Nueva carta de $partnerName",
                                "Te escribió una cartita en el buzón de $petName.",
                                null
                            )
                        }
                    }
                }
            } catch (_: Exception) {}

            // 4c. Pregunta diaria respondida por tu pareja
            @Suppress("UNCHECKED_CAST")
            val dq = cData["dailyQuestion"] as? Map<String, Any?>
            if (dq != null) {
                val dqDate = dq["date"] as? String ?: ""
                @Suppress("UNCHECKED_CAST")
                val answers = dq["answers"] as? Map<String, Any?>
                val partnerAnswered = answers?.keys?.any { it != userId } == true
                val iAnswered = answers?.containsKey(userId) == true
                val prevDq = prefs.getString("last_seen_dq_date", "") ?: ""
                if (dqDate.isNotBlank() && partnerAnswered && dqDate != prevDq) {
                    editor.putString("last_seen_dq_date", dqDate)
                    if (settings.optBoolean("partnerActivityEnabled", true)) {
                        sendNotification(
                            ctx,
                            304,
                            "Pregunta del día",
                            if (iAnswered) "¡$partnerName también respondió! Toca para revelar respuestas."
                            else "$partnerName ya respondió la pregunta de hoy. ¡Responde para verla!",
                            null
                        )
                    }
                }
            }

            // 4d. Reto P2P en espera de tu pareja (reciente < 3 min)
            @Suppress("UNCHECKED_CAST")
            val activeP2P = cData["activeP2PGame"] as? Map<String, Any?>
            if (activeP2P != null) {
                val status = activeP2P["status"] as? String ?: ""
                val hostId = activeP2P["hostId"] as? String ?: ""
                val updStr = activeP2P["updatedAt"] as? String ?: ""
                val updMs = parseIsoMillis(updStr) ?: 0L
                val prevP2P = prefs.getString("last_seen_p2p_at", "") ?: ""
                if (status == "waiting_peer" &&
                    hostId.isNotBlank() &&
                    hostId != userId &&
                    updMs > 0L &&
                    (nowMs - updMs) < 3 * 60 * 1000L &&
                    updStr != prevP2P
                ) {
                    editor.putString("last_seen_p2p_at", updStr)
                    if (settings.optBoolean("coupleGamesEnabled", true)) {
                        sendNotification(
                            ctx,
                            305,
                            "$partnerName te espera para jugar",
                            "Entra a Garabu para unirte a la partida en vivo.",
                            null
                        )
                    }
                }
            }

            // 5. Respaldo de alertas de vitales críticos (cooldown 4 horas por vital)
            val cooldownMs = 4 * 60 * 60 * 1000L
            fun maybeNotifyVital(key: String, notifId: Int, enabled: Boolean, condition: Boolean, body: String) {
                if (!enabled || !condition) return
                val lastSent = prefs.getLong("bg_vital_notif_$key", 0L)
                if (nowMs - lastSent >= cooldownMs) {
                    editor.putLong("bg_vital_notif_$key", nowMs)
                    sendNotification(ctx, notifId, petName, body, null)
                }
            }

            maybeNotifyVital(
                "hunger", 311, settings.optBoolean("hungerEnabled", true),
                hungerPct <= 22, "Tiene hambre ($hungerPct%), dale una fruta"
            )
            maybeNotifyVital(
                "thirst", 312, settings.optBoolean("thirstEnabled", true),
                thirstPct <= 22, "Tiene sed ($thirstPct%), necesita agua fresca"
            )
            maybeNotifyVital(
                "sleep", 313, settings.optBoolean("sleepEnabled", true) && !isSleeping,
                energyPct <= 18, "Se está cayendo de sueño, apágale la luz"
            )
            maybeNotifyVital(
                "wakeup", 314, settings.optBoolean("sleepEnabled", true) && isSleeping,
                energyPct >= 99, "¡Ya durmió suficiente! Enciéndele la luz para empezar el día"
            )
            maybeNotifyVital(
                "boredom", 315, settings.optBoolean("boredomEnabled", true),
                happyPct <= 22, "Está aburrido y busca un poco de cariño"
            )

            editor.apply()
            GarabuHomeWidgetProvider.updateAllWidgets(ctx)
            return Result.success()
        } catch (_: Exception) {
            // Al menos refrescar decaimiento local del widget si falló la red
            GarabuHomeWidgetProvider.updateAllWidgets(ctx)
            return Result.success()
        }
    }

    private fun loadNotificationSettings(ctx: Context): JSONObject {
        return try {
            val flutterPrefs = ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val raw = flutterPrefs.getString("flutter.garabu_notification_settings_v1", null)
            if (!raw.isNullOrBlank()) JSONObject(raw) else JSONObject()
        } catch (_: Exception) {
            JSONObject()
        }
    }

    private fun decodeDataUriBytes(dataUrl: String): ByteArray? {
        if (!dataUrl.contains("base64,")) return null
        return try {
            val b64 = dataUrl.substringAfter("base64,").replace("\\s".toRegex(), "")
            Base64.decode(b64, Base64.DEFAULT)
        } catch (_: Exception) {
            null
        }
    }

    private fun sendNotification(
        ctx: Context,
        id: Int,
        title: String,
        body: String,
        widgetAction: String?
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        val channelId = "garabu_care_chime_v1"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (nm.getNotificationChannel(channelId) == null) {
                val soundUri = Uri.parse("android.resource://${ctx.packageName}/raw/garabu_chime")
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                val ch = NotificationChannel(
                    channelId,
                    "Cuidado y Pareja de Garabu",
                    NotificationManager.IMPORTANCE_DEFAULT
                ).apply {
                    description = "Avisos suaves de las necesidades de tu mascota y actividad de tu pareja."
                    setSound(soundUri, attrs)
                }
                nm.createNotificationChannel(ch)
            }
        }

        val intent = Intent(ctx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            if (widgetAction != null) {
                putExtra("garabu_widget_action", widgetAction)
                action = "com.garabu.app.WIDGET_ACTION_$widgetAction"
            }
        }
        val pi = PendingIntent.getActivity(
            ctx,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(ctx, channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .setContentIntent(pi)

        try {
            val avatarFile = File(ctx.filesDir, "garabu_widget_pet.png")
            if (avatarFile.exists()) {
                val bmp = BitmapFactory.decodeFile(avatarFile.absolutePath)
                if (bmp != null) builder.setLargeIcon(bmp)
            }
        } catch (_: Exception) {}

        try {
            NotificationManagerCompat.from(ctx).notify(id, builder.build())
        } catch (_: Exception) {}
    }

    companion object {
        private const val PERIODIC_WORK_NAME = "garabu_bg_sync_periodic"
        private const val ONESHOT_WORK_NAME = "garabu_bg_sync_now"

        fun schedulePeriodic(context: Context) {
            try {
                val constraints = Constraints.Builder()
                    .setRequiredNetworkType(NetworkType.CONNECTED)
                    .build()
                val req = PeriodicWorkRequestBuilder<GarabuBackgroundSyncWorker>(15, TimeUnit.MINUTES)
                    .setConstraints(constraints)
                    .build()
                WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                    PERIODIC_WORK_NAME,
                    ExistingPeriodicWorkPolicy.KEEP,
                    req
                )
            } catch (_: Exception) {}
        }

        fun triggerImmediate(context: Context) {
            try {
                val constraints = Constraints.Builder()
                    .setRequiredNetworkType(NetworkType.CONNECTED)
                    .build()
                val req = OneTimeWorkRequestBuilder<GarabuBackgroundSyncWorker>()
                    .setConstraints(constraints)
                    .build()
                WorkManager.getInstance(context).enqueueUniqueWork(
                    ONESHOT_WORK_NAME,
                    ExistingWorkPolicy.REPLACE,
                    req
                )
            } catch (_: Exception) {}
        }

        fun cancel(context: Context) {
            try {
                WorkManager.getInstance(context).cancelUniqueWork(PERIODIC_WORK_NAME)
                WorkManager.getInstance(context).cancelUniqueWork(ONESHOT_WORK_NAME)
            } catch (_: Exception) {}
        }

        fun computeVitalPercent(
            base: Double,
            anchorMs: Long,
            nowMs: Long,
            fullHours: Double,
            charging: Boolean
        ): Int {
            val elapsedHours = max(0.0, (nowMs - anchorMs) / 3600000.0)
            val v = if (charging) {
                min(1.0, max(0.05, base + elapsedHours / fullHours))
            } else {
                min(1.0, max(0.05, base - elapsedHours / fullHours))
            }
            return (v * 100.0).roundToInt().coerceIn(0, 100)
        }

        fun parseIsoMillis(iso: String?): Long? {
            if (iso.isNullOrBlank()) return null
            val trimmed = iso.trim()
            val formats = listOf(
                "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'",
                "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
                "yyyy-MM-dd'T'HH:mm:ss'Z'",
                "yyyy-MM-dd'T'HH:mm:ss.SSSSSS",
                "yyyy-MM-dd'T'HH:mm:ss.SSS",
                "yyyy-MM-dd'T'HH:mm:ss"
            )
            for (pattern in formats) {
                try {
                    val sdf = SimpleDateFormat(pattern, Locale.US)
                    if (pattern.endsWith("'Z'")) {
                        sdf.timeZone = TimeZone.getTimeZone("UTC")
                    }
                    val date = sdf.parse(trimmed)
                    if (date != null) return date.time
                } catch (_: Exception) {}
            }
            return null
        }

        private fun todayIsoLocal(): String {
            return SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        }
    }
}
