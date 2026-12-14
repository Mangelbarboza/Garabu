package com.garabu.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val widgetChannel = "com.garabu.app/widget"
    private val tiltChannel = "com.garabu.app/tilt"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Sensor ligero de gravedad/inclinación para Fusión de Frutas (sin dependencias externas)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, tiltChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var sensorManager: SensorManager? = null
                private var listener: SensorEventListener? = null

                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val sm = getSystemService(Context.SENSOR_SERVICE) as? SensorManager ?: return
                    val sensor = sm.getDefaultSensor(Sensor.TYPE_GRAVITY)
                        ?: sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
                        ?: return
                    sensorManager = sm
                    listener = object : SensorEventListener {
                        override fun onSensorChanged(event: SensorEvent) {
                            // En Android portrait: values[0] positivo = inclinado a la izquierda; values[1] positivo = vertical normal
                            events?.success(listOf(event.values[0].toDouble(), event.values[1].toDouble()))
                        }
                        override fun onAccuracyChanged(s: Sensor?, accuracy: Int) {}
                    }
                    sm.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_GAME)
                }

                override fun onCancel(arguments: Any?) {
                    listener?.let { sensorManager?.unregisterListener(it) }
                    listener = null
                    sensorManager = null
                }
            })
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
