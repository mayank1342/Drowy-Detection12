package com.example.drowsy_guard

import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Bundle
import android.os.IBinder
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.telephony.PhoneStateListener
import android.telephony.TelephonyManager
import java.util.Locale
import java.util.concurrent.CountDownLatch

/**
 * Listens for the call to actually be CONNECTED (OFFHOOK state),
 * then enables speakerphone and speaks the alert via native TTS.
 * Completely independent of Flutter — runs on its own thread.
 */
class EmergencyCallService : Service() {

    private var tts: TextToSpeech? = null
    private var telephonyManager: TelephonyManager? = null
    private var phoneStateListener: PhoneStateListener? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {

        telephonyManager = getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager

        phoneStateListener = object : PhoneStateListener() {
            @Deprecated("Deprecated in Java")
            override fun onCallStateChanged(state: Int, phoneNumber: String?) {
                if (state == TelephonyManager.CALL_STATE_OFFHOOK) {
                    // Contact picked up the call — unregister listener immediately
                    telephonyManager?.listen(this, PhoneStateListener.LISTEN_NONE)

                    // Small delay so contact hears the start clearly
                    Thread {
                        try {
                            Thread.sleep(1_500)
                            speakEmergencyAlert()
                        } catch (e: Exception) {
                            e.printStackTrace()
                            stopSelf()
                        }
                    }.start()
                }

                // If call ends without being picked up, clean up
                if (state == TelephonyManager.CALL_STATE_IDLE) {
                    telephonyManager?.listen(this, PhoneStateListener.LISTEN_NONE)
                    stopSelf()
                }
            }
        }

        @Suppress("DEPRECATION")
        telephonyManager?.listen(phoneStateListener, PhoneStateListener.LISTEN_CALL_STATE)

        // Safety timeout: stop service after 2 minutes if nothing happens
        Thread {
            Thread.sleep(120_000)
            stopSelf()
        }.start()

        return START_NOT_STICKY
    }

    private fun speakEmergencyAlert() {
        val audioManager = getSystemService(AUDIO_SERVICE) as AudioManager

        try {
            // Enable speakerphone so mic picks up TTS and transmits to contact
            audioManager.mode = AudioManager.MODE_IN_CALL
            audioManager.isSpeakerphoneOn = true

            Thread.sleep(500)

            // Init TTS — block until engine is ready
            val readyLatch = CountDownLatch(1)
            var ttsOk = false
            tts = TextToSpeech(this) { status ->
                ttsOk = status == TextToSpeech.SUCCESS
                readyLatch.countDown()
            }
            readyLatch.await()

            if (!ttsOk) {
                cleanup(audioManager)
                return
            }

            // Route through voice-communication path
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .setFlags(AudioAttributes.FLAG_AUDIBILITY_ENFORCED)
                .build()
            tts!!.setAudioAttributes(attrs)
            tts!!.setSpeechRate(0.42f)
            tts!!.setPitch(1.0f)

            val params = Bundle().apply {
                putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1.0f)
            }

            // ── English ──────────────────────────────────────────────────
            speakAndWait(
                "Emergency Alert. Driver is drowsy. Help urgently at sent location.",
                Locale.US, params, "eng"
            )

            Thread.sleep(700)

            // ── Hindi ────────────────────────────────────────────────────
            speakAndWait(
                "आपातकाल सूचना। ड्राइवर को नींद आ रही है। भेजे गए स्थान पर तुरंत मदद करें।",
                Locale.forLanguageTag("hi-IN"), params, "hin"
            )

            Thread.sleep(500)
            cleanup(audioManager)

        } catch (e: Exception) {
            e.printStackTrace()
            cleanup(audioManager)
        }
    }

    private fun speakAndWait(text: String, locale: Locale, params: Bundle, id: String) {
        tts?.language = locale
        val latch = CountDownLatch(1)
        tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(u: String?) {}
            override fun onDone(u: String?) { latch.countDown() }
            override fun onError(u: String?) { latch.countDown() }
        })
        tts?.speak(text, TextToSpeech.QUEUE_FLUSH, params, id)
        latch.await()
    }

    private fun cleanup(audioManager: AudioManager) {
        try {
            tts?.shutdown()
            tts = null
            audioManager.isSpeakerphoneOn = false
            audioManager.mode = AudioManager.MODE_NORMAL
        } catch (_: Exception) {}
        stopSelf()
    }

    override fun onDestroy() {
        try {
            telephonyManager?.listen(phoneStateListener, PhoneStateListener.LISTEN_NONE)
            tts?.shutdown()
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
