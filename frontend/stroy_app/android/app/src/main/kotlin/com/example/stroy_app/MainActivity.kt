package com.example.stroy_app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import android.speech.tts.TextToSpeech
import android.media.MediaPlayer
import android.util.Base64
import java.io.File
import java.util.Locale

class MainActivity : FlutterActivity() {
    private lateinit var calls: MethodChannel
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var voicePlayer: MediaPlayer? = null
    private var voiceFile: File? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        calls = MethodChannel(engine.dartExecutor.binaryMessenger, "stroy/reminder_calls")
        calls.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "schedule" -> {
                        ReminderAlarms.schedule(this, call.argument<Int>("id")!!, call.argument<Number>("at")!!.toLong())
                        result.success(null)
                    }
                    "pendingAnswer" -> result.success(takeAnswer(intent))
                    "isScheduled" -> result.success(ReminderAlarms.has(this, call.arguments as Int))
                    "cancelAll" -> { ReminderAlarms.cancelAll(this); result.success(null) }
                    "stopSpeaking" -> { tts?.stop(); stopPlayer(); result.success(null) }
                    "playWav" -> playWav(call.arguments as String, result)
                    "speak" -> speak(call.arguments as String, result)
                    else -> result.notImplemented()
                }
            } catch (error: Exception) { result.error("reminder", error.message, null) }
        }
    }

    private fun stopPlayer() {
        voicePlayer?.release()
        voicePlayer = null
        voiceFile?.delete()
        voiceFile = null
    }

    private fun playWav(base64: String, result: MethodChannel.Result) {
        stopPlayer()
        tts?.stop()
        val audio = File.createTempFile("stroy-voice-", ".wav", cacheDir)
        voiceFile = audio
        audio.writeBytes(Base64.decode(base64, Base64.DEFAULT))
        val player = MediaPlayer()
        voicePlayer = player
        player.setDataSource(audio.absolutePath)
        player.setOnCompletionListener { stopPlayer() }
        player.setOnErrorListener { _, _, _ -> stopPlayer(); true }
        player.setOnPreparedListener { it.start() }
        player.prepareAsync()
        result.success(true)
    }

    private fun speak(message: String, result: MethodChannel.Result) {
        fun play() {
            val engine = tts
            val locale = Locale.forLanguageTag("kk-KZ")
            val voice = engine?.voices?.firstOrNull { it.locale.language == "kk" && !it.isNetworkConnectionRequired }
                ?: engine?.voices?.firstOrNull { it.locale.language == "kk" }
            if (engine == null || !ttsReady || voice == null || engine.isLanguageAvailable(locale) < 0) {
                result.success(false)
                return
            }
            engine.voice = voice
            result.success(engine.speak(message, TextToSpeech.QUEUE_FLUSH, null, "stroy-kazakh") == TextToSpeech.SUCCESS)
        }
        if (ttsReady) play() else {
            tts?.shutdown()
            tts = TextToSpeech(this) { state -> runOnUiThread {
                ttsReady = state == TextToSpeech.SUCCESS
                play()
            } }
        }
    }

    private fun takeAnswer(source: Intent?): Int? {
        if (source?.action != ReminderAlarms.ANSWER) return null
        val id = source.getIntExtra("reminderId", 0).takeIf { it > 0 }
        source.removeExtra("reminderId")
        return id
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        takeAnswer(intent)?.let { if (::calls.isInitialized) calls.invokeMethod("answer", it) }
    }

    override fun onDestroy() {
        tts?.shutdown()
        stopPlayer()
        super.onDestroy()
    }
}
