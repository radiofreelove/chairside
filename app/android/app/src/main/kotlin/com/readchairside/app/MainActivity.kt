package com.readchairside.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale
import java.util.UUID

class MainActivity : FlutterActivity(), TextToSpeech.OnInitListener {
    private val channelName = "com.readchairside.app/clinic_tools"
    private val mainHandler = Handler(Looper.getMainLooper())

    private var clinicChannel: MethodChannel? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var ttsFailed = false
    private var pendingSpeechText: String? = null
    private var pendingSpeakResult: MethodChannel.Result? = null
    private var activeFinalUtteranceId: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (tts == null && !ttsFailed) {
            tts = TextToSpeech(applicationContext, this)
        }
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "shareText" -> {
                    val text = (call.argument<String>("text") ?: "").trim()
                    val subject = (call.argument<String>("subject") ?: "Chairside Clinic Visit Prep").trim()
                    if (text.isEmpty()) {
                        result.success(false)
                    } else {
                        result.success(sharePlainText(text, subject))
                    }
                }

                "isTtsAvailable" -> {
                    result.success(!ttsFailed)
                }

                "speak" -> {
                    val text = (call.argument<String>("text") ?: "").trim()
                    if (text.isEmpty() || ttsFailed) {
                        result.success(false)
                    } else if (ttsReady) {
                        result.success(speakText(text))
                    } else {
                        pendingSpeakResult?.success(false)
                        pendingSpeechText = text
                        pendingSpeakResult = result
                    }
                }

                "stopSpeech" -> {
                    stopSpeechInternal(notifyFlutter = false)
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
        clinicChannel = channel
    }

    override fun onInit(status: Int) {
        if (status == TextToSpeech.SUCCESS) {
            val engine = tts
            if (engine == null) {
                ttsFailed = true
                resolvePendingSpeak(false)
                return
            }
            val langResult = engine.setLanguage(Locale.getDefault())
            if (langResult == TextToSpeech.LANG_MISSING_DATA ||
                langResult == TextToSpeech.LANG_NOT_SUPPORTED
            ) {
                engine.setLanguage(Locale.US)
            }
            engine.setSpeechRate(0.9f)
            engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {}

                override fun onDone(utteranceId: String?) {
                    mainHandler.post {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            activeFinalUtteranceId = null
                            clinicChannel?.invokeMethod("onSpeechFinished", null)
                        }
                    }
                }

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    mainHandler.post {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            activeFinalUtteranceId = null
                            clinicChannel?.invokeMethod("onSpeechFinished", null)
                        }
                    }
                }

                override fun onError(utteranceId: String?, errorCode: Int) {
                    mainHandler.post {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            activeFinalUtteranceId = null
                            clinicChannel?.invokeMethod("onSpeechFinished", null)
                        }
                    }
                }
            })
            ttsReady = true
            val queued = pendingSpeechText
            val callback = pendingSpeakResult
            pendingSpeechText = null
            pendingSpeakResult = null
            if (queued != null && callback != null) {
                callback.success(speakText(queued))
            }
        } else {
            ttsFailed = true
            resolvePendingSpeak(false)
        }
    }

    private fun resolvePendingSpeak(success: Boolean) {
        pendingSpeechText = null
        pendingSpeakResult?.success(success)
        pendingSpeakResult = null
    }

    private fun sharePlainText(text: String, subject: String): Boolean {
        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            if (subject.isNotEmpty()) {
                putExtra(Intent.EXTRA_SUBJECT, subject)
            }
        }
        if (sendIntent.resolveActivity(packageManager) == null) {
            return false
        }
        return try {
            val chooser = Intent.createChooser(
                sendIntent,
                if (subject.isNotEmpty()) subject else "Share visit list"
            )
            startActivity(chooser)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    private fun speakText(text: String): Boolean {
        val engine = tts ?: return false
        engine.setSpeechRate(0.9f)
        val maxLen = TextToSpeech.getMaxSpeechInputLength().coerceAtLeast(500)
        val chunks = splitIntoChunks(text, maxLen)
        if (chunks.isEmpty()) return false

        engine.stop()
        var finalId: String? = null
        for ((index, chunk) in chunks.withIndex()) {
            val utteranceId = UUID.randomUUID().toString()
            if (index == chunks.lastIndex) {
                finalId = utteranceId
                activeFinalUtteranceId = finalId
            }
            val queueMode = if (index == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
            val code = engine.speak(chunk, queueMode, null, utteranceId)
            if (code != TextToSpeech.SUCCESS) {
                activeFinalUtteranceId = null
                return false
            }
        }
        return true
    }

    private fun splitIntoChunks(text: String, maxLen: Int): List<String> {
        if (text.length <= maxLen) return listOf(text)
        val chunks = mutableListOf<String>()
        var start = 0
        while (start < text.length) {
            var end = (start + maxLen).coerceAtMost(text.length)
            if (end < text.length) {
                val breakAt = text.lastIndexOf(' ', end)
                if (breakAt > start + (maxLen / 2)) {
                    end = breakAt
                }
            }
            val piece = text.substring(start, end).trim()
            if (piece.isNotEmpty()) {
                chunks.add(piece)
            }
            start = end
        }
        return chunks
    }

    private fun stopSpeechInternal(notifyFlutter: Boolean) {
        val wasActive = activeFinalUtteranceId != null
        pendingSpeechText = null
        pendingSpeakResult?.success(false)
        pendingSpeakResult = null
        activeFinalUtteranceId = null
        tts?.stop()
        if (notifyFlutter && wasActive) {
            clinicChannel?.invokeMethod("onSpeechFinished", null)
        }
    }

    override fun onStop() {
        stopSpeechInternal(notifyFlutter = true)
        super.onStop()
    }

    override fun onDestroy() {
        pendingSpeechText = null
        pendingSpeakResult?.success(false)
        pendingSpeakResult = null
        activeFinalUtteranceId = null
        tts?.stop()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }
}
