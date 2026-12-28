package io.github.superrookiee.station

import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.edit
import io.github.superrookiee.station.model.RouteOption
import io.github.superrookiee.station.service.KeyChoice
import io.github.superrookiee.station.trip.TripSettings
import io.github.superrookiee.station.ui.ThemeFont
import io.github.superrookiee.station.ui.ThemeStyle
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import kotlin.properties.ReadWriteProperty
import kotlin.reflect.KProperty

// 화면이 지켜보는 값 하나를 저장소와 함께 묶은 것: 바꾸면 화면이 다시 그려지고 바로 저장된다.
private class Stored<T>(initial: T, private val save: (T) -> Unit) : ReadWriteProperty<Any?, T> {
    private var state by mutableStateOf(initial)

    override fun getValue(thisRef: Any?, property: KProperty<*>): T = state

    override fun setValue(thisRef: Any?, property: KProperty<*>, value: T) {
        if (state == value) return
        state = value
        save(value)
    }
}

// 설정. 저장하는 값의 이름과 기본값은 iOS 앱의 것과 같다.
class AppSettings(private val prefs: SharedPreferences) : TripSettings {
    private fun flag(key: String, default: Boolean) = Stored(prefs.getBoolean(key, default)) { prefs.edit { putBoolean(key, it) } }

    init {
        // 알림 설정의 뜻이 바뀌었다(몇 정거장 전에 한 번 → 그때부터 역마다). 예전에 골라 둔 값은 한 번만 지워서 새 기본값에서 시작한다.
        if (!prefs.getBoolean("alertDefaultsReset", false)) {
            prefs.edit(commit = true) {
                remove("stationAlerts")
                remove("alightStopsBefore")
                putBoolean("alertDefaultsReset", true)
            }
        }
    }

    // 설정에서 직접 넣은 개인 인증키. 설정 파일에 그대로 두지 않고 기기의 키 저장소로 암호화해 둔다. 비어 있으면 빌드에 넣은 키를 쓴다.
    var apiKey: String by Stored(KeyVault.read(prefs) ?: "") { KeyVault.write(prefs, it.trim()) }
    // 지나는 역마다 알릴지. 끄면 내릴 역이 가까워졌을 때부터만 알린다.
    override var stationAlerts: Boolean by flag("stationAlerts", false)

    // 하차·환승역 몇 정거장 전부터 알릴지
    override var alightStopsBefore: Int by Stored(prefs.getInt("alightStopsBefore", 3).coerceIn(1, 3)) { prefs.edit { putInt("alightStopsBefore", it) } }

    // 안내 화면이 떠 있는 동안 화면이 꺼지지 않게 한다. (화면이 꺼지면 실제 위치 확인이 멈춘다)
    // 안내 현황을 잠금 화면과 알림창에 띄우고, 앱을 내려 둬도 열차 위치를 계속 확인한다.
    var liveActivity: Boolean by flag("liveActivity", true)
    var keepAwake: Boolean by flag("keepAwake", true)

    // 하차·환승 알림을 소리 내어 읽는다.
    var voiceGuide: Boolean by flag("voiceGuide", false)

    // 무음 모드에서도 소리 내어 읽을지. 끄면 무음·진동 모드일 때는 읽지 않는다.
    var voiceInSilent: Boolean by flag("voiceInSilent", true)

    // 위치 권한이 있으면 앱을 열 때 가까운 역을 출발역으로 잡는다.
    var autoDeparture: Boolean by flag("autoDeparture", true)

    // 경로가 여럿일 때 안내 화면에서 마지막으로 고른 기준. 고른 적이 없으면 null이고, 그때는 앱이 알아서 정한다.
    var routePreference: RouteOption.Kind? by Stored(RouteOption.Kind.of(prefs.getString("routePreference", null))) {
        prefs.edit { putString("routePreference", it?.raw) }
    }

    // 화면 모드: "system"(기기 설정), "light", "dark". 따로 고르지 않았다면 다크 모드다.
    var appearance: String by Stored(prefs.getString("appearance", null) ?: "dark") { prefs.edit { putString("appearance", it) } }

    // 고른 테마. 바꾸면 화면이 곧바로 그 테마로 바뀐다.
    var theme: ThemeStyle by Stored(ThemeStyle.stored(prefs.getString("theme", null)) ?: ThemeStyle.STANDARD) { prefs.edit { putString("theme", it.raw) } }

    // 고른 글꼴. 테마와 따로 고르고, 바꾸면 화면이 곧바로 그 글꼴로 바뀐다.
    // 글꼴이 테마에 묶여 있던 때에 고른 테마라면 그 글꼴에서 시작한다. 뒤에 테마를 바꿔도 글꼴이 따라 바뀌지 않게 곧바로 적어 둔다.
    var font: ThemeFont by Stored(
        ThemeFont.stored(prefs.getString("font", null)) ?: ThemeFont.formerly(theme).also { prefs.edit { putString("font", it.raw) } },
    ) { prefs.edit { putString("font", it.raw) } }

    // 어느 인증키를 쓰는지: 개인 키, 빌드에 넣은 키, 공개 샘플 키 순이다.
    val keys: KeyChoice get() = KeyChoice(personal = apiKey, builtIn = builtInKey)

    companion object {
        // 빌드할 때 `Config/Secrets.xcconfig`로 넣은 키. 넣지 않았거나 형식이 맞지 않으면 null.
        val builtInKey: String? = KeyChoice.builtIn(BuildConfig.SEOUL_API_KEY)
    }
}

// 개인 인증키를 두는 곳. 기기의 키 저장소(Android Keystore)에 만든 키로 암호화해서 설정 파일에 넣는다.
// 암호를 푸는 키는 기기 밖으로 나오지 않으므로, 설정 파일만 빼내서는 인증키를 읽을 수 없다.
private object KeyVault {
    private const val ALIAS = "station-api-key"
    private const val PREF = "apiKeySealed"

    private fun secret(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    fun read(prefs: SharedPreferences): String? {
        val sealed = prefs.getString(PREF, null) ?: return null
        return try {
            val bytes = Base64.decode(sealed, Base64.NO_WRAP)
            // 앞의 12바이트는 암호화할 때 쓴 초기값이다.
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, secret(), GCMParameterSpec(128, bytes, 0, 12))
            String(cipher.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8)
        } catch (_: Exception) {
            // 기기를 옮겼거나 키 저장소가 지워져 풀 수 없으면 없는 것으로 본다.
            null
        }
    }

    fun write(prefs: SharedPreferences, value: String) {
        if (value.isEmpty()) {
            prefs.edit { remove(PREF) }
            return
        }
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, secret())
            val sealed = cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8))
            prefs.edit { putString(PREF, Base64.encodeToString(sealed, Base64.NO_WRAP)) }
        } catch (_: Exception) {
            // 암호화하지 못하면 저장하지 않는다. 키는 이번 실행 동안에만 쓰인다.
            prefs.edit { remove(PREF) }
        }
    }
}
