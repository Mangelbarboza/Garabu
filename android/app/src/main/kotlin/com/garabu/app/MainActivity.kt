package com.garabu.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val widgetChannel = "com.garabu.app/widget"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "updateWidget" -> {
                        try {
                            val prefs = getSharedPreferences(
                                GarabuHomeWidgetProvider.PREFS_NAME,
                                Context.MODE_PRIVATE
                            )
                            val editor = prefs.edit()
                            (call.argument<String>("petName"))?.let { editor.putString("pet_name", it) }
                            (call.argument<Int>("streak"))?.let { editor.putInt("streak", it) }
                            (call.argument<String>("streakLitDate"))?.let {
                                editor.putString("streak_lit_date", it)
                            }
                            (call.argument<Boolean>("isStreakFrozen"))?.let {
                                editor.putBoolean("is_streak_frozen", it)
                            }
                            (call.argument<Int>("hunger"))?.let { editor.putInt("hunger", it) }
                            (call.argument<Int>("thirst"))?.let { editor.putInt("thirst", it) }
                            (call.argument<Int>("energy"))?.let { editor.putInt("energy", it) }
                            (call.argument<Int>("happiness"))?.let { editor.putInt("happiness", it) }
                            (call.argument<Boolean>("isSleeping"))?.let { editor.putBoolean("is_sleeping", it) }
                            editor.apply()

                            val imageBytes = call.argument<ByteArray>("imageBytes")
                            if (imageBytes != null && imageBytes.isNotEmpty()) {
                                File(filesDir, "garabu_widget_pet.png").writeBytes(imageBytes)
                            }

                            GarabuHomeWidgetProvider.updateAllWidgets(this)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "requestPinWidget" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val appWidgetManager = AppWidgetManager.getInstance(this)
                            val provider = ComponentName(this, GarabuHomeWidgetProvider::class.java)
                            if (appWidgetManager.isRequestPinAppWidgetSupported) {
                                val requested = appWidgetManager.requestPinAppWidget(provider, null, null)
                                result.success(requested)
                            } else {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
