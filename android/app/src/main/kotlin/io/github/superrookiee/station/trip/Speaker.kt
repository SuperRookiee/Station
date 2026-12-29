package io.github.superrookiee.station.trip

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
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

    // 읽을 문장 하나. 미리 만든 음성 파일(`clip`)이 없거나 틀 수 없으면 같은 글을 기기 음성으로 읽는다.
    private class Line(val clip: String, val text: String)

    // 아직 읽지 않은 문장들. 문장마다 파일이 따로라서 하나가 끝나면 이어서 튼다.
    private val queue = ArrayDeque<Line>()

    // 지난 안내의 종료 콜백이 새 안내의 순서를 건너뛰거나 오디오 포커스를 해제하지 않도록 구분한다.
    private var recording: MediaPlayer? = null
    private var speaking: String? = null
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
    fun speak(message: TripAnnouncement, evenWhenSilent: Boolean) {
        if (!evenWhenSilent && audio?.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        // 새 안내가 오면 지난 역의 안내가 뒤늦게 이어지지 않도록 한다.
        stop()
        queue.add(Line(message.clip.name.lowercase(), "${message.title}."))
        message.sentences.forEach { queue.add(Line(TripAnnouncement.clipName(it), it)) }
        // 문장 사이마다 놓았다 잡으면 듣던 음악의 소리가 오르내리므로, 다 읽을 때까지 쥐고 있는다.
        audio?.requestAudioFocus(focus)
        next()
    }

    private fun next() {
        val line = queue.removeFirstOrNull()
        if (line == null) {
            release()
            return
        }
        val player = MediaPlayer()
        try {
            app.assets.openFd("${line.clip}.mp3").use {
                player.setDataSource(it.fileDescriptor, it.startOffset, it.length)
            }
            player.setAudioAttributes(attributes)
            player.setOnCompletionListener { finishClip(it, line, true) }
            player.setOnErrorListener { source, _, _ ->
                finishClip(source, line, false)
                true
            }
            recording = player
            player.setOnPreparedListener {
                if (recording === it) it.start()
            }
            player.prepareAsync()
        } catch (_: java.io.IOException) {
            player.release()
            recording = null
            read(line.text)
        }
    }

    private fun finishClip(player: MediaPlayer, line: Line, success: Boolean) {
        if (player !== recording) return
        recording = null
        player.release()
        if (success) next() else read(line.text)
    }

    private fun read(text: String) {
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
            // 읽는 엔진이 없는 기기. 다음에 다시 만들어 본다. 이 문장은 건너뛰고, 음성 파일이 있는 나머지를 잇는다.
            engine.shutdown()
            this.engine = null
            waiting.clear()
            next()
            return
        }
        engine.language = Locale.KOREAN
        engine.setAudioAttributes(attributes)
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {}

            override fun onDone(utteranceId: String?) {
                main.post { finished(utteranceId) }
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                main.post { finished(utteranceId) }
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                main.post { finished(utteranceId) }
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
            speaking = "trip-$serial"
        } else {
            next()
        }
    }

    private fun finished(utteranceId: String?) {
        if (utteranceId != speaking) return
        speaking = null
        next()
    }

    // 다 읽었으면 줄여 두었던 다른 소리를 되돌린다.
    private fun release() {
        if (speaking == null && recording == null && queue.isEmpty()) audio?.abandonAudioFocusRequest(focus)
    }

    fun stop() {
        queue.clear()
        waiting.clear()
        engine?.stop()
        recording?.release()
        recording = null
        speaking = null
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
