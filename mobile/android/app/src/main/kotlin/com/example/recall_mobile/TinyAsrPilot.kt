package com.example.recall_mobile

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.os.Process
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.io.File
import java.util.concurrent.Executors

internal object TinyAsrNative {
    val available by lazy {
        try {
            System.loadLibrary("recall_tinyasr")
            true
        } catch (_: UnsatisfiedLinkError) {
            false
        }
    }

    external fun load(model: String, vad: String): Long
    external fun begin(models: Long, context: ByteArray): Long
    external fun push(session: Long, pcm: ShortArray, length: Int): ByteArray?
    external fun finish(session: Long): ByteArray?
    external fun end(session: Long)
    external fun unload(models: Long)
}

internal class TinyAsrPilot(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val PERMISSION_REQUEST = 24131
        private const val RATE = 16000
        private const val CHUNK = 1600
    }

    private class Capture {
        @Volatile var stopping = false
        @Volatile var cancelled = false
        var reply: MethodChannel.Result? = null
    }

    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val channel = MethodChannel(messenger, "recall/tinyasr")
    private var capture: Capture? = null
    private var permission: MethodChannel.Result? = null
    private var models = 0L

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "prepare" -> when {
                    !TinyAsrNative.available -> result.success(false)
                    activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO)
                        == PackageManager.PERMISSION_GRANTED -> prepare(result)
                    permission != null -> result.success(false)
                    else -> {
                        permission = result
                        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
                    }
                }
                "start" -> start((call.arguments as? String).orEmpty().toByteArray(Charsets.UTF_8), result)
                "stop" -> {
                    val active = capture
                    if (active == null || active.reply != null) {
                        result.success(null)
                    } else {
                        active.reply = result
                        active.stopping = true
                    }
                }
                "cancel" -> {
                    capture?.cancelled = true
                    capture?.stopping = true
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun permissionResult(granted: Boolean) {
        val pending = permission ?: return
        permission = null
        if (granted) prepare(pending) else pending.success(false)
    }

    private fun modelFile(name: String): File {
        val directory = File(activity.noBackupFilesDir, "tinyasr-v10-pilot")
        directory.mkdirs()
        val file = File(directory, name)
        if (file.isFile) return file
        val temporary = File(directory, "$name.partial")
        activity.assets.open("tinyasr/$name").use { input ->
            temporary.outputStream().use { input.copyTo(it) }
        }
        check(temporary.renameTo(file))
        return file
    }

    private fun prepare(result: MethodChannel.Result) {
        worker.execute {
            val ready = runCatching {
                if (models == 0L) {
                    models = TinyAsrNative.load(modelFile("english.tzf").path, modelFile("vad.onnx").path)
                }
                models != 0L
            }.getOrDefault(false)
            main.post { result.success(ready) }
        }
    }

    private fun start(context: ByteArray, result: MethodChannel.Result) {
        if (capture != null) {
            result.error("busy", "The microphone is already recording.", null)
            return
        }
        val active = Capture()
        capture = active
        worker.execute { record(active, context, result) }
    }

    private fun record(active: Capture, context: ByteArray, start: MethodChannel.Result) {
        val text = TinyAsrText()
        var audio: AudioRecord? = null
        var session = 0L
        var started = false
        var failure = false
        try {
            check(models != 0L && !active.stopping)
            Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
            session = TinyAsrNative.begin(models, context)
            check(session != 0L)
            val minimum = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            check(minimum > 0)
            audio = AudioRecord(
                MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, maxOf(minimum, CHUNK * 2 * 8),
            )
            check(audio.state == AudioRecord.STATE_INITIALIZED)
            audio.startRecording()
            check(audio.recordingState == AudioRecord.RECORDSTATE_RECORDING)
            started = true
            main.post { start.success(null) }
            val pcm = ShortArray(CHUNK)
            while (!active.stopping) {
                val count = audio.read(pcm, 0, pcm.size, AudioRecord.READ_BLOCKING)
                check(count >= 0)
                if (count == 0 || active.cancelled) continue
                val previous = text.value
                text.apply(TinyAsrNative.push(session, pcm, count))
                if (text.value != previous) {
                    val partial = text.value
                    main.post {
                        if (capture === active && !active.cancelled) channel.invokeMethod("partial", partial)
                    }
                }
            }
            if (!active.cancelled) text.apply(TinyAsrNative.finish(session))
        } catch (_: Exception) {
            failure = true
        } finally {
            if (audio != null) {
                runCatching { audio.stop() }
                audio.release()
            }
            if (session != 0L) TinyAsrNative.end(session)
            main.post {
                capture = null
                if (!started) start.error("recording", "TinyASR could not start recording.", null)
                val reply = active.reply
                if (reply != null) {
                    if (failure) reply.error("recording", "TinyASR could not finish recording.", null)
                    else reply.success(text.value)
                } else if (failure && started && !active.cancelled) {
                    channel.invokeMethod("failed", null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        permission?.success(false)
        permission = null
        capture?.cancelled = true
        capture?.stopping = true
        worker.execute { if (models != 0L) TinyAsrNative.unload(models) }
        worker.shutdown()
    }
}

private class TinyAsrText {
    private val committed = mutableListOf<String>()
    private var partial = emptyList<String>()
    val value get() = (committed + partial).joinToString(" ")

    fun apply(payload: ByteArray?) {
        if (payload == null) return
        val events = JSONArray(payload.toString(Charsets.UTF_8))
        for (index in 0 until events.length()) {
            val event = events.getJSONObject(index)
            when (event.getString("type")) {
                "commit" -> {
                    committed.addAll(words(event.optJSONArray("words")))
                    partial = emptyList()
                }
                "replace" -> {
                    committed.clear()
                    committed.addAll(words(event.optJSONArray("words")))
                    partial = emptyList()
                }
                "partial" -> partial = words(event.optJSONArray("open")) + words(event.optJSONArray("tail"))
            }
        }
    }

    private fun words(array: JSONArray?): List<String> =
        if (array == null) emptyList()
        else List(array.length()) { array.getJSONObject(it).getString("text") }
}
