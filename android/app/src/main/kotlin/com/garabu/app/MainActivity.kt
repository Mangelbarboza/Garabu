package com.garabu.app

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val widgetChannel = "com.garabu.app/widget"
    private val tiltChannel = "com.garabu.app/tilt"
    private var widgetMethodChannel: MethodChannel? = null
    private var pendingWidgetAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        applyImmersiveFullscreen()
        captureWidgetAction(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureWidgetAction(intent)
    }

    private fun captureWidgetAction(intent: Intent?) {
        val action = intent?.getStringExtra("garabu_widget_action")
        if (!action.isNullOrBlank()) {
            intent.removeExtra("garabu_widget_action")
            val channel = widgetMethodChannel
            if (channel != null) {
                pendingWidgetAction = null
                channel.invokeMethod("onWidgetAction", action)
            } else {
                pendingWidgetAction = action
            }
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyImmersiveFullscreen()
        }
    }

    private fun applyImmersiveFullscreen() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val lp = window.attributes
            lp.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = lp
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let { controller ->
                controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                controller.systemBarsBehavior =
                    WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_FULLSCREEN
                )
        }
    }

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
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannel)
        widgetMethodChannel = channel
        channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumePendingWidgetAction" -> {
                        val action = pendingWidgetAction
                        pendingWidgetAction = null
                        result.success(action)
                    }

                    "updateWidget" -> {
                        try {
                            val prefs = getSharedPreferences(
                                GarabuHomeWidgetProvider.PREFS_NAME,
                                Context.MODE_PRIVATE
                            )
                            val editor = prefs.edit()
                            editor.putBoolean("is_unlinked", false)
                            (call.argument<String>("petId"))?.let { editor.putString("pet_id", it) }
                            (call.argument<String>("coupleId"))?.let { editor.putString("couple_id", it) }
                            (call.argument<String>("userId"))?.let { editor.putString("user_id", it) }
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
                            (call.argument<Number>("hungerBase"))?.let { editor.putFloat("hunger_base", it.toFloat()) }
                            (call.argument<Number>("thirstBase"))?.let { editor.putFloat("thirst_base", it.toFloat()) }
                            (call.argument<Number>("energyBase"))?.let { editor.putFloat("energy_base", it.toFloat()) }
                            (call.argument<Number>("happinessBase"))?.let { editor.putFloat("happiness_base", it.toFloat()) }
                            (call.argument<Number>("lastFedAtMs"))?.let { editor.putLong("last_fed_ms", it.toLong()) }
                            (call.argument<Number>("lastWateredAtMs"))?.let { editor.putLong("last_watered_ms", it.toLong()) }
                            (call.argument<Number>("lastPettedAtMs"))?.let { editor.putLong("last_petted_ms", it.toLong()) }
                            (call.argument<Number>("sleepStartedAtMs"))?.let { editor.putLong("sleep_started_ms", it.toLong()) }
                            (call.argument<Number>("lastSleptAtMs"))?.let { editor.putLong("last_slept_ms", it.toLong()) }
                            (call.argument<Boolean>("isSleeping"))?.let { editor.putBoolean("is_sleeping", it) }
                            (call.argument<String>("noteAuthor"))?.let { editor.putString("note_author", it) }
                            (call.argument<String>("noteCaption"))?.let { editor.putString("note_caption", it) }
                            (call.argument<String>("lastSeenNoteAt"))?.let {
                                if (it.isNotBlank()) editor.putString("last_seen_note_at", it)
                            }
                            (call.argument<String>("lastSeenLetterId"))?.let {
                                if (it.isNotBlank()) editor.putString("last_seen_letter_id", it)
                            }
                            (call.argument<String>("lastSeenDqDate"))?.let {
                                if (it.isNotBlank()) editor.putString("last_seen_dq_date", it)
                            }
                            (call.argument<String>("lastSeenCustodyAt"))?.let {
                                if (it.isNotBlank()) editor.putString("last_seen_custody_at", it)
                            }
                            val expiresAtMs = (call.argument<Number>("noteExpiresAtMs"))?.toLong() ?: 0L
                            editor.putLong("note_expires_at_ms", expiresAtMs)

                            val imageBytes = call.argument<ByteArray>("imageBytes")
                            if (imageBytes != null && imageBytes.isNotEmpty()) {
                                File(filesDir, "garabu_widget_pet.png").writeBytes(imageBytes)
                            }

                            val noteBytes = call.argument<ByteArray>("noteImageBytes")
                            if (noteBytes != null && noteBytes.isNotEmpty()) {
                                File(filesDir, "garabu_widget_note.png").writeBytes(noteBytes)
                                editor.putBoolean("has_note", true)
                            } else if (call.argument<Boolean>("clearNote") == true) {
                                File(filesDir, "garabu_widget_note.png").delete()
                                editor.putBoolean("has_note", false)
                            }
                            editor.apply()

                            GarabuHomeWidgetProvider.updateAllWidgets(this)
                            GarabuBackgroundSyncWorker.schedulePeriodic(this)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }

                    "clearWidget" -> {
                        try {
                            val prefs = getSharedPreferences(
                                GarabuHomeWidgetProvider.PREFS_NAME,
                                Context.MODE_PRIVATE
                            )
                            prefs.edit()
                                .clear()
                                .putBoolean("is_unlinked", true)
                                .apply()
                            File(filesDir, "garabu_widget_pet.png").delete()
                            File(filesDir, "garabu_widget_note.png").delete()
                            GarabuBackgroundSyncWorker.cancel(this)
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
