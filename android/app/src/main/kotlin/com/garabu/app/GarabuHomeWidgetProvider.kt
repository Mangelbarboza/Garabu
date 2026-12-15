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
            val streak = prefs.getInt("streak", 1)
            val streakLitDate = prefs.getString("streak_lit_date", "") ?: ""
            val isStreakFrozen = prefs.getBoolean("is_streak_frozen", false)
            val hunger = prefs.getInt("hunger", 100).coerceIn(0, 100)
            val thirst = prefs.getInt("thirst", 100).coerceIn(0, 100)
            val energy = prefs.getInt("energy", 100).coerceIn(0, 100)
            val happiness = prefs.getInt("happiness", 100).coerceIn(0, 100)
            val isSleeping = prefs.getBoolean("is_sleeping", false)
            val noteAuthor = prefs.getString("note_author", "") ?: ""
            val noteCaption = prefs.getString("note_caption", "") ?: ""
            val hasNote = prefs.getBoolean("has_note", false)

            val isLitToday = !isStreakFrozen && streakLitDate == todayIsoDate()

            val views = RemoteViews(context.packageName, R.layout.garabu_home_widget)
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
            } else {
                views.setViewVisibility(R.id.widget_note_image, View.GONE)
                views.setViewVisibility(R.id.widget_empty_state, View.VISIBLE)
                views.setViewVisibility(R.id.widget_note_author, View.GONE)
                views.setViewVisibility(R.id.widget_note_caption, View.GONE)
                try {
                    val imgFile = File(context.filesDir, "garabu_widget_pet.png")
                    if (imgFile.exists()) {
                        val bmp = BitmapFactory.decodeFile(imgFile.absolutePath)
                        if (bmp != null) {
                            views.setImageViewBitmap(R.id.widget_pet_image, bmp)
                        }
                    }
                } catch (_: Exception) {}
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            manager.updateAppWidget(appWidgetId, views)
        }
    }
}
