package com.garabu.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.widget.RemoteViews
import java.io.File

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

        private fun updateSingleWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val petName = prefs.getString("pet_name", "Garabu") ?: "Garabu"
            val streak = prefs.getInt("streak", 1)
            val hunger = prefs.getInt("hunger", 100)
            val thirst = prefs.getInt("thirst", 100)
            val energy = prefs.getInt("energy", 100)
            val happiness = prefs.getInt("happiness", 100)
            val isSleeping = prefs.getBoolean("is_sleeping", false)

            val views = RemoteViews(context.packageName, R.layout.garabu_home_widget)
            views.setTextViewText(R.id.widget_pet_name, petName)
            views.setTextViewText(R.id.widget_streak, "Racha ${streak}d")
            views.setTextViewText(
                R.id.widget_status_line1,
                "Comida $hunger%  ·  Sed $thirst%"
            )
            views.setTextViewText(
                R.id.widget_status_line2,
                if (isSleeping) "Durmiendo Zzz... $energy%" else "Sueño $energy%  ·  Ánimo $happiness%"
            )

            try {
                val imgFile = File(context.filesDir, "garabu_widget_pet.png")
                if (imgFile.exists()) {
                    val bmp = BitmapFactory.decodeFile(imgFile.absolutePath)
                    if (bmp != null) {
                        views.setImageViewBitmap(R.id.widget_pet_image, bmp)
                    }
                }
            } catch (_: Exception) {
                // Mantiene ícono predeterminado si aún no hay imagen guardada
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
