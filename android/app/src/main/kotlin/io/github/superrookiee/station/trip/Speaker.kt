package io.github.superrookiee.station.trip

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

// 하차·환승 알림을 소리 내어 읽는다. 듣고 있던 음악은 읽는 동안만 작게 줄였다가 되돌린다.
// 메인 스레드에서만 부른다.
class Speaker(context: Context) {
    private val app: Context = context.applicationContext
    private val audio: AudioManager? = app.getSystemService(AudioManager::class.java)
    private val main = Handler(Looper.getMainLooper())

    // 읽는 엔진. 처음 읽을 때 만든다. 준비되기 전에 들어온 글은 `waiting`에 두었다가 읽는다.
    private var engine: TextToSpeech? = null
    private var ready = false
    private val waiting = ArrayList<String>()

    // 아직 다 읽지 않은 글의 수
    private var speaking = 0
    private var serial = 0

    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    // 읽는 동안 다른 소리를 줄여 달라는 요청
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
        .setAudioAttributes(attributes)
        .build()

    // `evenWhenSilent`가 참이면 무음·진동 모드에서도 읽는다.
    // 거짓이면 벨소리 모드를 따라서, 무음·진동 모드일 때는 소리가 나지 않는다.
    fun speak(text: String, evenWhenSilent: Boolean) {
        if (!evenWhenSilent && audio?.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        if (!ready) {
            waiting.add(text)
            if (engine == null) {
                engine = TextToSpeech(app) { status -> main.post { prepared(status == TextToSpeech.SUCCESS) } }
            }
            return
        }
        utter(text)
    }

    private fun prepared(ok: Boolean) {
        val engine = engine ?: return
        if (!ok) {
            // 읽는 엔진이 없는 기기. 다음에 다시 만들어 본다.
            engine.shutdown()
            this.engine = null
            waiting.clear()
            return
        }
        engine.language = Locale.KOREAN
        engine.setAudioAttributes(attributes)
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}

            override fun onDone(utteranceId: String?) {
                main.post { finished() }
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                main.post { finished() }
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                main.post { finished() }
            }
        })
        ready = true
        val texts = ArrayList(waiting)
        waiting.clear()
        texts.forEach(::utter)
    }

    private fun utter(text: String) {
        val engine = engine ?: return
        audio?.requestAudioFocus(focus)
        serial += 1
        if (engine.speak(text, TextToSpeech.QUEUE_ADD, Bundle(), "trip-$serial") == TextToSpeech.SUCCESS) {
            speaking += 1
        } else {
            release()
        }
    }

    private fun finished() {
        speaking = maxOf(0, speaking - 1)
        release()
    }

    // 다 읽었으면 줄여 두었던 다른 소리를 되돌린다.
    private fun release() {
        if (speaking == 0) audio?.abandonAudioFocusRequest(focus)
    }

    fun stop() {
        waiting.clear()
        engine?.stop()
        speaking = 0
        release()
    }

    // 더 쓰지 않을 때 엔진을 놓아준다.
    fun shutdown() {
        stop()
        engine?.shutdown()
        engine = null
        ready = false
    }
}
