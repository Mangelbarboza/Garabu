package com.garabu.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class GarabuHomeWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, appWidgetId)
        }
        GarabuBackgroundSyncWorker.schedulePeriodic(context)
        GarabuBackgroundSyncWorker.triggerImmediate(context)
    }

    companion object {
        const val PREFS_NAME = "garabu_home_widget_prefs"

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, GarabuHomeWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            for (id in ids) {
                updateSingleWidget(context, manager, id)
            }
        }

        private fun todayIsoDate(): String {
            return SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        }

        private fun updateSingleWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val isUnlinked = prefs.getBoolean("is_unlinked", false)
            val streak = prefs.getInt("streak", 1)
            val streakLitDate = prefs.getString("streak_lit_date", "") ?: ""
            val isStreakFrozen = prefs.getBoolean("is_streak_frozen", false)
            val isSleeping = prefs.getBoolean("is_sleeping", false)
            val nowMs = System.currentTimeMillis()
            val lastFedMs = prefs.getLong("last_fed_ms", 0L)
            val lastWateredMs = prefs.getLong("last_watered_ms", 0L)
            val lastPettedMs = prefs.getLong("last_petted_ms", 0L)
            val sleepStartedMs = prefs.getLong("sleep_started_ms", 0L)
            val lastSleptMs = prefs.getLong("last_slept_ms", 0L)

            val hunger = if (lastFedMs > 0L) {
                GarabuBackgroundSyncWorker.computeVitalPercent(
                    prefs.getFloat("hunger_base", 1f).toDouble(),
                    lastFedMs,
                    nowMs,
                    8.0,
                    false
                )
            } else {
                prefs.getInt("hunger", 100).coerceIn(0, 100)
            }
            val thirst = if (lastWateredMs > 0L) {
                GarabuBackgroundSyncWorker.computeVitalPercent(
                    prefs.getFloat("thirst_base", 1f).toDouble(),
                    lastWateredMs,
                    nowMs,
                    6.0,
                    false
                )
            } else {
                prefs.getInt("thirst", 100).coerceIn(0, 100)
            }
            val happiness = if (lastPettedMs > 0L) {
                GarabuBackgroundSyncWorker.computeVitalPercent(
                    prefs.getFloat("happiness_base", 1f).toDouble(),
                    lastPettedMs,
                    nowMs,
                    10.0,
                    false
                )
            } else {
                prefs.getInt("happiness", 100).coerceIn(0, 100)
            }
            val energy = if (isSleeping && sleepStartedMs > 0L) {
                GarabuBackgroundSyncWorker.computeVitalPercent(
                    prefs.getFloat("energy_base", 1f).toDouble(),
                    sleepStartedMs,
                    nowMs,
                    7.5,
                    true
                )
            } else if (!isSleeping && lastSleptMs > 0L) {
                GarabuBackgroundSyncWorker.computeVitalPercent(
                    prefs.getFloat("energy_base", 1f).toDouble(),
                    lastSleptMs,
                    nowMs,
                    12.0,
                    false
                )
            } else {
                prefs.getInt("energy", 100).coerceIn(0, 100)
            }
            val noteAuthor = prefs.getString("note_author", "") ?: ""
            val noteCaption = prefs.getString("note_caption", "") ?: ""
            val noteExpiresAtMs = prefs.getLong("note_expires_at_ms", 0L)
            val isNoteExpired = noteExpiresAtMs > 0L && System.currentTimeMillis() >= noteExpiresAtMs
            val hasNote = prefs.getBoolean("has_note", false) && !isNoteExpired

            if (isNoteExpired && prefs.getBoolean("has_note", false)) {
                try {
                    File(context.filesDir, "garabu_widget_note.png").delete()
                    prefs.edit().putBoolean("has_note", false).apply()
                } catch (_: Exception) {}
            }

            val isLitToday = !isStreakFrozen && streakLitDate == todayIsoDate()

            val views = RemoteViews(context.packageName, R.layout.garabu_home_widget)

            fun makeActionIntent(action: String?, reqCode: Int): PendingIntent {
                val intent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    if (action != null) {
                        putExtra("garabu_widget_action", action)
                        this.action = "com.garabu.app.WIDGET_ACTION_$action"
                    }
                }
                return PendingIntent.getActivity(
                    context,
                    reqCode,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            }

            if (isUnlinked) {
                views.setViewVisibility(R.id.widget_note_image, View.GONE)
                views.setViewVisibility(R.id.widget_note_author, View.GONE)
                views.setViewVisibility(R.id.widget_note_caption, View.GONE)
                views.setViewVisibility(R.id.widget_btn_send_note, View.GONE)
                views.setViewVisibility(R.id.widget_stats_bar, View.GONE)
                views.setViewVisibility(R.id.widget_empty_state, View.VISIBLE)
                views.setImageViewResource(R.id.widget_pet_image, R.mipmap.ic_launcher)
                views.setTextViewText(R.id.widget_empty_hint, "Abre Garabu para vincular tu mascota")
                views.setOnClickPendingIntent(R.id.widget_note_container, makeActionIntent(null, 200))
                views.setOnClickPendingIntent(R.id.widget_root, makeActionIntent(null, 200))
                manager.updateAppWidget(appWidgetId, views)
                return
            }

            views.setViewVisibility(R.id.widget_stats_bar, View.VISIBLE)
            views.setTextViewText(R.id.widget_empty_hint, "Toca para dibujar una notita")
            views.setTextViewText(R.id.widget_streak_count, "$streak")

            when {
                isStreakFrozen -> {
                    views.setImageViewResource(R.id.widget_streak_icon, R.drawable.ic_widget_frozen)
                    views.setTextColor(R.id.widget_streak_count, Color.parseColor("#0277BD"))
                    views.setInt(
                        R.id.widget_streak_pill,
                        "setBackgroundResource",
                        R.drawable.garabu_widget_streak_inactive_bg
                    )
                }
                isLitToday -> {
                    views.setImageViewResource(R.id.widget_streak_icon, R.drawable.ic_widget_flame_active)
                    views.setTextColor(R.id.widget_streak_count, Color.parseColor("#2C2420"))
                    views.setInt(
                        R.id.widget_streak_pill,
                        "setBackgroundResource",
                        R.drawable.garabu_widget_streak_active_bg
                    )
                }
                else -> {
                    views.setImageViewResource(R.id.widget_streak_icon, R.drawable.ic_widget_flame_inactive)
                    views.setTextColor(R.id.widget_streak_count, Color.parseColor("#9E9E9E"))
                    views.setInt(
                        R.id.widget_streak_pill,
                        "setBackgroundResource",
                        R.drawable.garabu_widget_streak_inactive_bg
                    )
                }
            }

            // Mini barras ultradiscretas del estado del Garabu
            views.setProgressBar(R.id.widget_bar_food, 100, hunger, false)
            views.setProgressBar(R.id.widget_bar_water, 100, thirst, false)
            views.setProgressBar(R.id.widget_bar_heart, 100, happiness, false)

            if (isSleeping) {
                views.setImageViewResource(R.id.widget_sleep_icon, R.drawable.ic_widget_bolt)
                views.setViewVisibility(R.id.widget_bar_sleep, View.GONE)
                views.setViewVisibility(R.id.widget_bar_sleep_charging, View.VISIBLE)
                views.setProgressBar(R.id.widget_bar_sleep_charging, 100, energy, false)
            } else {
                views.setImageViewResource(R.id.widget_sleep_icon, R.drawable.ic_widget_sleep)
                views.setViewVisibility(R.id.widget_bar_sleep, View.VISIBLE)
                views.setViewVisibility(R.id.widget_bar_sleep_charging, View.GONE)
                views.setProgressBar(R.id.widget_bar_sleep, 100, energy, false)
            }

            // Notita dibujada protagonista (o estado inicial con mini Garabu si aún no hay notita)
            var noteRendered = false
            if (hasNote) {
                try {
                    val noteFile = File(context.filesDir, "garabu_widget_note.png")
                    if (noteFile.exists()) {
                        val bmp = BitmapFactory.decodeFile(noteFile.absolutePath)
                        if (bmp != null) {
                            views.setImageViewBitmap(R.id.widget_note_image, bmp)
                            views.setViewVisibility(R.id.widget_note_image, View.VISIBLE)
                            views.setViewVisibility(R.id.widget_empty_state, View.GONE)
                            noteRendered = true
                        }
                    }
                } catch (_: Exception) {}
            }

            if (noteRendered) {
                if (noteAuthor.isNotBlank()) {
                    views.setTextViewText(R.id.widget_note_author, noteAuthor)
                    views.setViewVisibility(R.id.widget_note_author, View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.widget_note_author, View.GONE)
                }
                if (noteCaption.isNotBlank()) {
                    views.setTextViewText(R.id.widget_note_caption, noteCaption)
                    views.setViewVisibility(R.id.widget_note_caption, View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.widget_note_caption, View.GONE)
                }
                views.setViewVisibility(R.id.widget_btn_send_note, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.widget_note_image, View.GONE)
                views.setViewVisibility(R.id.widget_empty_state, View.VISIBLE)
                views.setViewVisibility(R.id.widget_note_author, View.GONE)
                views.setViewVisibility(R.id.widget_note_caption, View.GONE)
                views.setViewVisibility(R.id.widget_btn_send_note, View.GONE)
                try {
                    val imgFile = File(context.filesDir, "garabu_widget_pet.png")
                    if (imgFile.exists()) {
                        val bmp = BitmapFactory.decodeFile(imgFile.absolutePath)
                        if (bmp != null) {
                            views.setImageViewBitmap(R.id.widget_pet_image, bmp)
                        } else {
                            views.setImageViewResource(R.id.widget_pet_image, R.mipmap.ic_launcher)
                        }
                    } else {
                        views.setImageViewResource(R.id.widget_pet_image, R.mipmap.ic_launcher)
                    }
                } catch (_: Exception) {}
            }

            // Tocar el centro del widget: abre la nota en grande (si hay una) o el lienzo (si está vacío)
            views.setOnClickPendingIntent(
                R.id.widget_note_container,
                makeActionIntent(if (noteRendered) "view_note" else "draw_note", if (noteRendered) 202 else 201)
            )
            // Tocar el botoncito "Enviar una": siempre abre directo el lienzo para dibujar
            views.setOnClickPendingIntent(
                R.id.widget_btn_send_note,
                makeActionIntent("draw_note", 201)
            )
            // Tocar la franja de barritas abajo: abre la pantalla principal de Garabu
            views.setOnClickPendingIntent(
                R.id.widget_stats_bar,
                makeActionIntent(null, 200)
            )

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
