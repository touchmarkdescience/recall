package com.example.recall_mobile

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private companion object {
        const val DICTATE_REMINDER = "com.touchmarkdes.recall.action.DICTATE_REMINDER"
        const val SPEECH_REQUEST = 24130
    }
    private var voiceChannel: MethodChannel? = null
    private var speechResult: MethodChannel.Result? = null
    private var tinyAsrPilot: TinyAsrPilot? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == DICTATE_REMINDER) {
            setIntent(intent)
            voiceChannel?.invokeMethod("reminderRequested", null)
        }
    }

    private fun listenForReminder(prompt: String, result: MethodChannel.Result) {
        if (speechResult != null) {
            result.error("busy", "Speech recognition is already open.", null)
            return
        }
        speechResult = result
        try {
            startActivityForResult(Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                // Only the installed Google app may supply the dictated text.
                setPackage("com.google.android.googlequicksearchbox")
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            }, SPEECH_REQUEST)
        } catch (_: ActivityNotFoundException) {
            speechResult = null
            result.error("unavailable", "Voice recognition is unavailable on this phone.", null)
        }
    }

    @Deprecated("Activity results are forwarded through FlutterActivity.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SPEECH_REQUEST) return
        val pending = speechResult
        speechResult = null
        val transcript = if (resultCode == Activity.RESULT_OK) {
            data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
        } else null
        pending?.success(transcript)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == TinyAsrPilot.PERMISSION_REQUEST) {
            tinyAsrPilot?.permissionResult(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        tinyAsrPilot?.close()
        tinyAsrPilot = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (TinyAsrNative.available) {
            tinyAsrPilot = TinyAsrPilot(this, flutterEngine.dartExecutor.binaryMessenger)
        }
        voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "recall/android_voice")
        voiceChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeReminderRequest" -> {
                    val pending = intent?.action == DICTATE_REMINDER
                    if (pending) intent.action = null
                    result.success(pending)
                }
                "listenForReminder" -> listenForReminder(call.arguments as String, result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "recall/device_settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "notifications") {
                    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                    result.success(null)
                } else if (call.method == "appVersion") {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    @Suppress("DEPRECATION")
                    val build = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                    result.success(info.versionName?.let { "$it ($build)" })
                } else if (call.method == "openUrl") {
                    val uri = Uri.parse(call.arguments as? String ?: "")
                    if (uri.scheme == "https" && uri.host in setOf("recall-six-azure.vercel.app", "recall.touchmarkdes.com")) {
                        try { startActivity(Intent(Intent.ACTION_VIEW, uri)); result.success(null) }
                        catch (_: Exception) { result.error("unavailable", "No browser available", null) }
                    } else result.error("invalid_url", "Only Recall HTTPS pages can be opened", null)
                } else result.notImplemented()
            }
    }
}
