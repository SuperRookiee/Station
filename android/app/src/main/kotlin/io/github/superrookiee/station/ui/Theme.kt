package io.github.superrookiee.station.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.superrookiee.station.R
import io.github.superrookiee.station.model.SubwayLine

// 설정에서 고르는 테마. 테마마다 색·모서리·글씨 굵기가 다르고, 모두 라이트와 다크를 갖는다.
// 노선 색은 이 앱의 내용이므로 어느 테마에서나 그대로 둔다. 글꼴은 테마와 따로 고른다 (`ThemeFont`). 값은 iOS 앱의 `Shared/Theme.swift`와 같다.
// `raw`는 설정에 저장하는 이름이다.
enum class ThemeStyle(val raw: String) {
    STANDARD("standard"),
    PASTEL("pastel"),
    MONO("mono"),
    PAPER("paper"),
    MIDNIGHT("midnight"),
    FOREST("forest"),
    BOARD("board"),
    BLOSSOM("blossom"),
    OCEAN("ocean"),
    SUNSET("sunset"),
    LAVENDER("lavender"),
    TERMINAL("terminal");

    val spec: ThemeSpec get() = ThemeSpec.all.getValue(this)

    companion object {
        fun stored(name: String?): ThemeStyle? = entries.firstOrNull { it.raw == name }
    }
}

// 설정에서 고르는 글꼴. 테마와 따로 골라서 어느 테마에나 얹을 수 있다. 이름과 설명은 iOS 앱의 것과 같다.
// 시스템 글꼴 말고는 앱에 넣어 둔 것이고(`res/font`), 그 글꼴에 없는 글자는 시스템 글꼴로 나온다.
// `raw`는 설정에 저장하는 이름이다.
enum class ThemeFont(val raw: String, val title: String, val summary: String) {
    // 기기의 글꼴. 따로 고르지 않으면 이 글꼴이다.
    SYSTEM("system", "시스템", "기기의 기본 글꼴"),
    MYEONGJO("myeongjo", "나눔명조", "또박또박한 명조"),
    ORBIT("orbit", "오르빗", "반듯하고 가벼운 글씨"),
    SUNFLOWER("sunflower", "해바라기", "둥글고 부드러운 글씨"),
    DOHYEON("dohyeon", "도현", "굵고 네모난 간판 글씨");

    // null이면 시스템 글꼴을 쓴다.
    val family: FontFamily?
        get() = when (this) {
            SYSTEM -> null
            MYEONGJO -> ThemeFonts.nanumMyeongjo
            ORBIT -> ThemeFonts.orbit
            SUNFLOWER -> ThemeFonts.sunflower
            DOHYEON -> ThemeFonts.doHyeon
        }

    // 여러 줄 글의 줄 높이 배수. 넣어 둔 글꼴 가운데 줄이 바짝 붙어 나오는 것만 더 띄운다.
    val lineHeight: Float
        get() = when (this) {
            MYEONGJO -> 1.45f
            SUNFLOWER -> 1.55f
            else -> 1.3f
        }

    companion object {
        fun stored(name: String?): ThemeFont? = entries.firstOrNull { it.raw == name }

        // 글꼴 설정이 없던 때에 그 테마에 묶여 있던 글꼴. 그때 고른 테마의 모습이 업데이트 뒤에도 그대로이도록, 글꼴을 고른 적이 없으면 이것으로 시작한다.
        fun formerly(theme: ThemeStyle): ThemeFont = when (theme) {
            ThemeStyle.PAPER -> MYEONGJO
            ThemeStyle.MIDNIGHT -> ORBIT
            ThemeStyle.FOREST -> SUNFLOWER
            ThemeStyle.BOARD -> DOHYEON
            else -> SYSTEM
        }
    }
}

// 앱에 넣어 둔 글꼴들 (SIL Open Font License 1.1, `assets/licenses`)
object ThemeFonts {
    val nanumMyeongjo = FontFamily(
        Font(R.font.nanummyeongjo_regular, FontWeight.Normal),
        Font(R.font.nanummyeongjo_bold, FontWeight.Bold),
    )
    val orbit = FontFamily(Font(R.font.orbit_regular, FontWeight.Normal))
    val sunflower = FontFamily(
        Font(R.font.sunflower_light, FontWeight.Light),
        Font(R.font.sunflower_medium, FontWeight.Medium),
        Font(R.font.sunflower_bold, FontWeight.Bold),
    )
    val doHyeon = FontFamily(Font(R.font.dohyeon_regular, FontWeight.Normal))
}

// 라이트와 다크에서 쓸 색 한 쌍 (0xRRGGBB)
class Tone(val light: Int, val dark: Int) {
    // 두 모드에서 같은 색
    constructor(both: Int) : this(both, both)

    fun color(dark: Boolean): Color = rgb(if (dark) this.dark else light)
}

fun rgb(hex: Int): Color = Color(0xFF000000 or (hex.toLong() and 0xFFFFFF))

// 테마 한 벌의 값
class ThemeSpec(
    val name: String,
    // 설정에서 이름 아래에 붙는 한 줄 설명
    val summary: String,
    // 화면 바탕
    val canvas: Tone,
    // 글씨와 주된 버튼
    val ink: Tone,
    // `ink` 바탕 위의 글씨
    val onInk: Tone,
    // 테두리를 두른 카드의 안쪽
    val card: Tone,
    // 목록의 줄
    val row: Tone,
    // 바탕에서 살짝 뜬 칸: 덜 중요한 버튼, 아이콘 버튼
    val surfaceSoft: Tone,
    // 카드 테두리와 구분선
    val hairline: Tone,
    // 스위치와 누를 수 있는 글씨의 색
    val tint: Tone,
    // 색 판: 중요한 내용을 올리는 큼직한 칸. 쓰임새마다 하나씩 있다.
    // 홈의 출발·경유·도착
    val blockRoute: Tone,
    // 도착 예상 시각
    val blockArrival: Tone,
    // 알아 둘 것
    val blockNotice: Tone,
    // 안내 완료
    val blockDone: Tone,
    // 알림 관련
    val blockAlert: Tone,
    // 그 밖의 아이콘
    val blockExtra: Tone,
    // 색 판 위의 글씨
    val onBlock: Tone,
    // 색 판이 화면 모드를 따라 어두워지는지. 아니면 색 판은 늘 밝고 그 위의 글씨는 늘 어둡다.
    val blocksFollowScheme: Boolean,
    // 한 화면에 한 번만 쓰는 강조색
    val accent: Tone,
    val onAccent: Tone,
    // 켜짐·정상 표시
    val success: Tone,
    // 카드와 색 판의 모서리
    val radiusLarge: Int,
    // 작은 칸의 모서리
    val radiusSmall: Int,
    // 큰 제목과 시각의 굵기
    val displayWeight: FontWeight,
) {
    companion object {
        val all: Map<ThemeStyle, ThemeSpec> = mapOf(
            // 무채색 화면: 바탕보다 한 단계 짙거나 밝은 회색 카드로 칸을 가른다. 굵은 제목.
            // 다크는 새까만 바탕 대신 어두운 회색을 깔고 카드를 그보다 밝게 올린다 (디스코드처럼). 검은 바탕에서는 카드가 선으로만 갈려 덩어리로 읽히지 않는다.
            // 색 판도 회색으로 두어, 이 테마에서 색을 띠는 것은 노선 색과 켜짐 표시뿐이다.
            ThemeStyle.STANDARD to ThemeSpec(
                name = "기본", summary = "무채색 바탕과 회색 카드",
                canvas = Tone(0xFFFFFF, 0x1E1F22), ink = Tone(0x0A0A0A, 0xF2F3F5), onInk = Tone(0xFAFAFA, 0x1E1F22),
                card = Tone(0xF3F3F5, 0x2B2D31), row = Tone(0xF3F3F5, 0x2B2D31), surfaceSoft = Tone(0xE8E8EB, 0x383A40),
                hairline = Tone(0xDEDEE2, 0x3F4147), tint = Tone(0x171717, 0xE5E5E5),
                blockRoute = Tone(0xEDEDF0, 0x2B2D31), blockArrival = Tone(0xE6E6EA, 0x313338), blockNotice = Tone(0xF3F3F5, 0x2B2D31),
                blockDone = Tone(0xE6E6EA, 0x35373C), blockAlert = Tone(0xE1E1E5, 0x383A40), blockExtra = Tone(0xE4E4E8, 0x404249),
                onBlock = Tone(0x0A0A0A, 0xF2F3F5), blocksFollowScheme = true,
                accent = Tone(0x171717, 0xE5E5E5), onAccent = Tone(0xFAFAFA, 0x1E1F22), success = Tone(0x34C759, 0x30D158),
                radiusLarge = 20, radiusSmall = 8, displayWeight = FontWeight.Bold,
            ),
            // 흑백 바탕, 파스텔 색 판, 가는 제목. 색 판은 두 모드에서 같은 색이고 그 위의 글씨는 늘 검다.
            ThemeStyle.PASTEL to ThemeSpec(
                name = "파스텔", summary = "흑백 바탕과 파스텔 색 판",
                canvas = Tone(0xFFFFFF, 0x000000), ink = Tone(0x000000, 0xFFFFFF), onInk = Tone(0xFFFFFF, 0x000000),
                card = Tone(0xFFFFFF, 0x000000), row = Tone(0xF7F7F5, 0x171717), surfaceSoft = Tone(0xF7F7F5, 0x171717),
                hairline = Tone(0xE6E6E6, 0x2E2E2E), tint = Tone(0x000000, 0xFFFFFF),
                blockRoute = Tone(0xDCEEB1), blockArrival = Tone(0xC5B0F4), blockNotice = Tone(0xF4ECD6),
                blockDone = Tone(0xC8E6CD), blockAlert = Tone(0xF3C9B6), blockExtra = Tone(0xEFD4D4),
                onBlock = Tone(0x000000), blocksFollowScheme = false,
                accent = Tone(0xFF3D8B), onAccent = Tone(0xFFFFFF), success = Tone(0x1EA64A),
                radiusLarge = 24, radiusSmall = 8, displayWeight = FontWeight.Light,
            ),
            // 색을 쓰지 않는다. 밝기와 굵기로만 나눈다.
            ThemeStyle.MONO to ThemeSpec(
                name = "모노", summary = "색 없이 흑백만",
                canvas = Tone(0xFFFFFF, 0x000000), ink = Tone(0x111111, 0xF5F5F5), onInk = Tone(0xFFFFFF, 0x000000),
                card = Tone(0xFFFFFF, 0x000000), row = Tone(0xF2F2F2, 0x1A1A1A), surfaceSoft = Tone(0xF2F2F2, 0x1A1A1A),
                hairline = Tone(0xD9D9D9, 0x363636), tint = Tone(0x111111, 0xF5F5F5),
                blockRoute = Tone(0xE8E8E8, 0xF2F2F2), blockArrival = Tone(0xDADADA, 0xFFFFFF), blockNotice = Tone(0xF0F0F0, 0xE4E4E4),
                blockDone = Tone(0xE2E2E2, 0xF2F2F2), blockAlert = Tone(0xD4D4D4, 0xDADADA), blockExtra = Tone(0xEBEBEB, 0xEDEDED),
                onBlock = Tone(0x111111), blocksFollowScheme = false,
                accent = Tone(0x111111, 0xF5F5F5), onAccent = Tone(0xFFFFFF, 0x000000), success = Tone(0x2B2B2B, 0x8E8E93),
                radiusLarge = 10, radiusSmall = 5, displayWeight = FontWeight.SemiBold,
            ),
            // 따뜻한 종이 바탕에 흙빛 색 판.
            ThemeStyle.PAPER to ThemeSpec(
                name = "종이", summary = "따뜻한 종이와 흙빛",
                canvas = Tone(0xF5ECD9, 0x2A2118), ink = Tone(0x2A2420, 0xF3E8D2), onInk = Tone(0xF5ECD9, 0x2A2118),
                card = Tone(0xF5ECD9, 0x2A2118), row = Tone(0xEBDFC6, 0x382C20), surfaceSoft = Tone(0xEBDFC6, 0x382C20),
                hairline = Tone(0xD6C6A6, 0x54432F), tint = Tone(0x2A2420, 0xF3E8D2),
                blockRoute = Tone(0xE6CFA3), blockArrival = Tone(0xE8BFA0), blockNotice = Tone(0xF2E2B4),
                blockDone = Tone(0xD3DBB4), blockAlert = Tone(0xE9B595), blockExtra = Tone(0xE2CBBB),
                onBlock = Tone(0x2A2420), blocksFollowScheme = false,
                accent = Tone(0xB84A24, 0xE07A52), onAccent = Tone(0xFFFFFF, 0x2A2118), success = Tone(0x5E8C4A, 0x8DBA78),
                radiusLarge = 14, radiusSmall = 6, displayWeight = FontWeight.Normal,
            ),
            // 짙은 남색 바탕에 선명한 색 판.
            ThemeStyle.MIDNIGHT to ThemeSpec(
                name = "미드나이트", summary = "짙은 남색과 선명한 색",
                canvas = Tone(0xECF0FC, 0x0A1030), ink = Tone(0x0B1226, 0xEAF0FF), onInk = Tone(0xFFFFFF, 0x0A1030),
                card = Tone(0xECF0FC, 0x0A1030), row = Tone(0xDDE4F8, 0x161F4A), surfaceSoft = Tone(0xDDE4F8, 0x161F4A),
                hairline = Tone(0xC3CEEC, 0x2E3B73), tint = Tone(0x4B4DFF, 0x9C9EFF),
                blockRoute = Tone(0x9FE8FF), blockArrival = Tone(0xB9B4FF), blockNotice = Tone(0xFFE58A),
                blockDone = Tone(0x9FF5C8), blockAlert = Tone(0xFFB4A1), blockExtra = Tone(0xF5B8FF),
                onBlock = Tone(0x0B1226), blocksFollowScheme = false,
                accent = Tone(0x4B4DFF, 0x9C9EFF), onAccent = Tone(0xFFFFFF, 0x0A1030), success = Tone(0x0FA97C, 0x2EE6B8),
                radiusLarge = 20, radiusSmall = 8, displayWeight = FontWeight.Medium,
            ),
            // 풀빛 바탕에 잎과 볏짚 색, 둥근 모서리.
            ThemeStyle.FOREST to ThemeSpec(
                name = "숲", summary = "풀빛과 둥근 모서리",
                canvas = Tone(0xEAF3E3, 0x0E2217), ink = Tone(0x16241A, 0xE3EEE5), onInk = Tone(0xEAF3E3, 0x0E2217),
                card = Tone(0xEAF3E3, 0x0E2217), row = Tone(0xDBE9D2, 0x183325), surfaceSoft = Tone(0xDBE9D2, 0x183325),
                hairline = Tone(0xC0D4B6, 0x2F5240), tint = Tone(0x1F7A45, 0x6FD694),
                blockRoute = Tone(0xCFE8A8), blockArrival = Tone(0xA9DDB8), blockNotice = Tone(0xF2E6B4),
                blockDone = Tone(0xBFE3D0), blockAlert = Tone(0xF4C9A0), blockExtra = Tone(0xE3D5BB),
                onBlock = Tone(0x16241A), blocksFollowScheme = false,
                accent = Tone(0xE8702A, 0xFF9655), onAccent = Tone(0x16241A, 0x0E2217), success = Tone(0x2F9E5B, 0x5FCB88),
                radiusLarge = 28, radiusSmall = 10, displayWeight = FontWeight.Medium,
            ),
            // 역 전광판: 다크에서는 검은 판에 호박색 글씨, 모서리는 각지게.
            ThemeStyle.BOARD to ThemeSpec(
                name = "전광판", summary = "검은 판에 호박색 글씨",
                canvas = Tone(0xF6F4EC, 0x000000), ink = Tone(0x111111, 0xFFB000), onInk = Tone(0xFFFFFF, 0x000000),
                card = Tone(0xF6F4EC, 0x000000), row = Tone(0xEAE7DC, 0x151105), surfaceSoft = Tone(0xEAE7DC, 0x151105),
                hairline = Tone(0xD3CFC0, 0x3D300A), tint = Tone(0x111111, 0xFFB000),
                blockRoute = Tone(0xFFD23F, 0xFFB000), blockArrival = Tone(0xFFB000, 0xFFC93C), blockNotice = Tone(0xFFE9A8, 0xFFE08A),
                blockDone = Tone(0xB8F2A0, 0x9BE86E), blockAlert = Tone(0xFF9E80, 0xFF8A65), blockExtra = Tone(0xFFD9B0, 0xFFCF99),
                onBlock = Tone(0x111111), blocksFollowScheme = false,
                accent = Tone(0xD93025, 0xFF5A4F), onAccent = Tone(0xFFFFFF, 0x000000), success = Tone(0x2E9E3F, 0x7CFF6B),
                radiusLarge = 6, radiusSmall = 3, displayWeight = FontWeight.Bold,
            ),
            // 연분홍 바탕에 꽃잎 색 판, 둥근 모서리.
            ThemeStyle.BLOSSOM to ThemeSpec(
                name = "벚꽃", summary = "연분홍 바탕과 꽃잎 색",
                canvas = Tone(0xFDF1F3, 0x2A141B), ink = Tone(0x3A1F28, 0xFBE6EB), onInk = Tone(0xFDF1F3, 0x2A141B),
                card = Tone(0xFDF1F3, 0x2A141B), row = Tone(0xF8E1E6, 0x3B1F29), surfaceSoft = Tone(0xF8E1E6, 0x3B1F29),
                hairline = Tone(0xEBC6CF, 0x5E3443), tint = Tone(0xC2456B, 0xFF9DB8),
                blockRoute = Tone(0xFFC9D6), blockArrival = Tone(0xF7B5C8), blockNotice = Tone(0xFFE9C9),
                blockDone = Tone(0xCDE8C9), blockAlert = Tone(0xFFC2A8), blockExtra = Tone(0xE5CFF2),
                onBlock = Tone(0x3A1F28), blocksFollowScheme = false,
                accent = Tone(0xD6336C, 0xFF7FA5), onAccent = Tone(0xFFFFFF, 0x2A141B), success = Tone(0x3E9B5F, 0x7BD49A),
                radiusLarge = 26, radiusSmall = 10, displayWeight = FontWeight.Medium,
            ),
            // 옅은 물빛 바탕에 바다와 모래 색, 강조는 산호색.
            ThemeStyle.OCEAN to ThemeSpec(
                name = "바다", summary = "물빛 바탕과 산호색 강조",
                canvas = Tone(0xE8F5F7, 0x06222B), ink = Tone(0x0C2A33, 0xDFF3F7), onInk = Tone(0xE8F5F7, 0x06222B),
                card = Tone(0xE8F5F7, 0x06222B), row = Tone(0xD5EBEF, 0x0F3440), surfaceSoft = Tone(0xD5EBEF, 0x0F3440),
                hairline = Tone(0xB5D5DC, 0x245563), tint = Tone(0x0B7A8F, 0x5FD3E6),
                blockRoute = Tone(0xA5E4EC), blockArrival = Tone(0x9CCBF5), blockNotice = Tone(0xF6E7B8),
                blockDone = Tone(0xA9E8CF), blockAlert = Tone(0xFFC4AE), blockExtra = Tone(0xC9D8F0),
                onBlock = Tone(0x0C2A33), blocksFollowScheme = false,
                accent = Tone(0xE4572E, 0xFF8A65), onAccent = Tone(0xFFFFFF, 0x06222B), success = Tone(0x0E9F7A, 0x3DDBB0),
                radiusLarge = 18, radiusSmall = 8, displayWeight = FontWeight.SemiBold,
            ),
            // 해 질 녘: 라이트는 살구빛 하늘, 다크는 보랏빛 땅거미. 굵은 제목.
            ThemeStyle.SUNSET to ThemeSpec(
                name = "노을", summary = "살구빛 하늘과 보랏빛 땅거미",
                canvas = Tone(0xFFF0E4, 0x241232), ink = Tone(0x34182A, 0xFFE7D6), onInk = Tone(0xFFF0E4, 0x241232),
                card = Tone(0xFFF0E4, 0x241232), row = Tone(0xFBE0CC, 0x351C47), surfaceSoft = Tone(0xFBE0CC, 0x351C47),
                hairline = Tone(0xEBC4A8, 0x56326E), tint = Tone(0xC2410C, 0xFFA366),
                blockRoute = Tone(0xFFC48A), blockArrival = Tone(0xFFA98F), blockNotice = Tone(0xFFE3A3),
                blockDone = Tone(0xD9E4A6), blockAlert = Tone(0xF7A8B8), blockExtra = Tone(0xD9B8F0),
                onBlock = Tone(0x34182A), blocksFollowScheme = false,
                accent = Tone(0x7C3AED, 0xC4A1FF), onAccent = Tone(0xFFFFFF, 0x241232), success = Tone(0x4F9A3F, 0x9BD67C),
                radiusLarge = 22, radiusSmall = 8, displayWeight = FontWeight.Bold,
            ),
            // 연보라 바탕에 차분한 보라와 하늘색, 강조는 청록.
            ThemeStyle.LAVENDER to ThemeSpec(
                name = "라벤더", summary = "연보라 바탕과 청록 강조",
                canvas = Tone(0xF3F0FB, 0x181230), ink = Tone(0x221A3D, 0xECE7FB), onInk = Tone(0xF3F0FB, 0x181230),
                card = Tone(0xF3F0FB, 0x181230), row = Tone(0xE6E0F6, 0x251C47), surfaceSoft = Tone(0xE6E0F6, 0x251C47),
                hairline = Tone(0xCDC3EA, 0x403470), tint = Tone(0x6A4BD1, 0xB6A2FF),
                blockRoute = Tone(0xD3C5FA), blockArrival = Tone(0xBFC9FA), blockNotice = Tone(0xF5E8C8),
                blockDone = Tone(0xC4E8D5), blockAlert = Tone(0xF7C6D6), blockExtra = Tone(0xE7C9F2),
                onBlock = Tone(0x221A3D), blocksFollowScheme = false,
                accent = Tone(0x0F9B8E, 0x4FE0D0), onAccent = Tone(0xFFFFFF, 0x181230), success = Tone(0x2E9E6B, 0x6FDDA6),
                radiusLarge = 16, radiusSmall = 7, displayWeight = FontWeight.Normal,
            ),
            // 옛 단말기 화면: 다크에서는 검은 바탕에 초록 글씨, 모서리는 각지게. 전광판과 달리 강조만 호박색이다.
            ThemeStyle.TERMINAL to ThemeSpec(
                name = "터미널", summary = "검은 화면에 초록 글씨",
                canvas = Tone(0xF1F5EE, 0x050A06), ink = Tone(0x0F2A14, 0x4AF26A), onInk = Tone(0xF1F5EE, 0x050A06),
                card = Tone(0xF1F5EE, 0x050A06), row = Tone(0xE2EADC, 0x0D1A10), surfaceSoft = Tone(0xE2EADC, 0x0D1A10),
                hairline = Tone(0xC4D2BC, 0x1D3D24), tint = Tone(0x1B7A2E, 0x4AF26A),
                blockRoute = Tone(0xB9F2B0, 0x4AF26A), blockArrival = Tone(0x8FE8A0, 0x7CFF9A), blockNotice = Tone(0xE4F5B8, 0xD6F58A),
                blockDone = Tone(0xA8EBD8, 0x6FE8C8), blockAlert = Tone(0xFFD08A, 0xFFC04D), blockExtra = Tone(0xCFE3C8, 0xB8E0B0),
                onBlock = Tone(0x0F2A14), blocksFollowScheme = false,
                accent = Tone(0xB85C00, 0xFFB000), onAccent = Tone(0xFFFFFF, 0x050A06), success = Tone(0x1B8A34, 0x4AF26A),
                radiusLarge = 4, radiusSmall = 2, displayWeight = FontWeight.SemiBold,
            ),
        )
    }
}

// 지금 고른 테마를 화면 모드에 맞춰 풀어 놓은 색·모양. 화면은 테마를 직접 가리지 않고 여기서 값을 꺼내 쓴다.
//
// 어느 테마에서나 지키는 규칙:
// - 회색 글씨를 쓰지 않고 굵기와 크기로 위아래를 나눈다.
// - 중요한 내용은 큼직한 색 판 하나에 올린다. 한 화면에 색 판은 되도록 하나만 둔다.
// - 누르는 것은 알약 모양, 아이콘 버튼은 동그라미다.
// - 카드는 색과 가는 선으로 구분하고, 바탕에서 살짝 떠 보일 만큼만 옅은 그림자를 깐다. (`Modifier.card`)
class Palette(spec: ThemeSpec, val dark: Boolean) {
    val canvas = spec.canvas.color(dark)
    val ink = spec.ink.color(dark)
    val onInk = spec.onInk.color(dark)
    val card = spec.card.color(dark)
    val row = spec.row.color(dark)
    val surfaceSoft = spec.surfaceSoft.color(dark)
    val hairline = spec.hairline.color(dark)
    val tint = spec.tint.color(dark)

    // 되돌릴 수 없는 동작과 오류를 알리는 빨강. 노선 색처럼 어느 테마에서나 같아야 알아본다.
    val danger = rgb(if (dark) 0xFF453A else 0xFF3B30)

    val blockRoute = spec.blockRoute.color(dark)
    val blockArrival = spec.blockArrival.color(dark)
    val blockNotice = spec.blockNotice.color(dark)
    val blockDone = spec.blockDone.color(dark)
    val blockAlert = spec.blockAlert.color(dark)
    val blockExtra = spec.blockExtra.color(dark)
    val onBlock = spec.onBlock.color(dark)

    // 색 판이 화면 모드를 따라 어두워지는지. 그런 색 판에만 어두운 화면에서 가는 선을 두른다.
    val blocksFollowScheme = spec.blocksFollowScheme

    // 색 판 위의 구분선
    val blockRule = onBlock.copy(alpha = 0.14f)

    // 색 판 위에 놓는 동그란 버튼의 바탕
    val blockControl = if (spec.blocksFollowScheme) onBlock.copy(alpha = 0.1f) else Color.White.copy(alpha = 0.6f)

    val accent = spec.accent.color(dark)
    val onAccent = spec.onAccent.color(dark)
    val success = spec.success.color(dark)

    val radiusLarge: Dp = spec.radiusLarge.dp
    val radiusSmall: Dp = spec.radiusSmall.dp
    val displayWeight = spec.displayWeight

    // 큰 글씨 옆에 붙는 덜 중요한 글씨의 굵기. 가는 제목을 쓰는 테마에서만 가늘다.
    val detailWeight = if (spec.displayWeight == FontWeight.Light) FontWeight.Light else FontWeight.Normal

    // 글자·선에 쓰는 노선 색. 다크 모드에서는 어두운 노선 색을 밝게 올린다.
    fun lineColor(line: SubwayLine): Color {
        val hex = line.hex
        if (!dark) return rgb(hex)
        val r = ((hex shr 16) and 0xFF) / 255f
        val g = ((hex shr 8) and 0xFF) / 255f
        val b = (hex and 0xFF) / 255f
        // 어두운 노선 색일수록 더 많이 밝힌다.
        val lift = (0.45f - (0.299f * r + 0.587f * g + 0.114f * b)).coerceAtLeast(0f)
        return Color(r + (1 - r) * lift, g + (1 - g) * lift, b + (1 - b) * lift)
    }
}

// 글씨 크기 단계. 기기의 글씨 크기 설정을 따라 커진다.
object TextSize {
    val largeTitle: TextUnit = 34.sp
    val title: TextUnit = 28.sp
    val title2: TextUnit = 22.sp
    val title3: TextUnit = 20.sp
    val body: TextUnit = 17.sp
    val callout: TextUnit = 16.sp
    val subheadline: TextUnit = 15.sp
    val footnote: TextUnit = 13.sp
    val caption: TextUnit = 12.sp
    val caption2: TextUnit = 11.sp
}

// 지금 고른 글꼴. `StationTheme`이 테마를 걸 때 맞춰 둔다.
// 글씨 모양을 만드는 `textStyle`이 화면 밖에서도 불리므로 화면 트리 대신 여기에 둔다.
private var activeFont by mutableStateOf(ThemeFont.SYSTEM)

fun textStyle(
    size: TextUnit,
    weight: FontWeight = FontWeight.Normal,
    color: Color = Color.Unspecified,
    font: ThemeFont = activeFont,
): TextStyle =
    TextStyle(fontSize = size, fontWeight = weight, color = color, lineHeight = size * font.lineHeight, fontFamily = font.family)

// 한글이 낱말 중간에서 끊기지 않고 띄어 쓴 자리에서 줄이 바뀌게 한다.
// 시스템은 한글을 글자마다 끊을 수 있다고 보므로, 낱말 안의 글자 사이에 보이지 않는 이음표(U+2060)를 넣어 막는다.
fun keepWords(text: String): String {
    if (text.length < 2 || text.none { it in '\uAC00'..'\uD7A3' }) return text
    val out = StringBuilder(text.length * 2)
    for ((i, c) in text.withIndex()) {
        out.append(c)
        val next = text.getOrNull(i + 1) ?: break
        if (c in '\uAC00'..'\uD7A3' && next in '\uAC00'..'\uD7A3') out.append('\u2060')
    }
    return out.toString()
}

val LocalPalette = staticCompositionLocalOf<Palette> { error("StationTheme 안에서만 쓸 수 있습니다") }

// 화면 모드는 "system"(기기 설정), "light", "dark" 가운데 하나다.
@Composable
fun StationTheme(style: ThemeStyle, font: ThemeFont, appearance: String, content: @Composable () -> Unit) {
    val dark = when (appearance) {
        "light" -> false
        "dark" -> true
        else -> isSystemInDarkTheme()
    }
    val palette = Palette(style.spec, dark)
    activeFont = font
    val scheme = if (dark) {
        darkColorScheme(
            primary = palette.tint, onPrimary = palette.onInk, background = palette.canvas, onBackground = palette.ink,
            surface = palette.row, onSurface = palette.ink, surfaceVariant = palette.surfaceSoft, onSurfaceVariant = palette.ink,
            outline = palette.hairline, surfaceContainerHigh = palette.card, surfaceContainer = palette.card,
            // 시스템이 그리는 창(메뉴, 시각 고르기)도 테마의 색을 쓰게 한다.
            primaryContainer = palette.surfaceSoft, onPrimaryContainer = palette.ink,
            secondaryContainer = palette.surfaceSoft, onSecondaryContainer = palette.ink,
            tertiaryContainer = palette.surfaceSoft, onTertiaryContainer = palette.ink,
            surfaceContainerHighest = palette.canvas, surfaceContainerLow = palette.card, surfaceContainerLowest = palette.card,
            secondary = palette.tint, tertiary = palette.tint, outlineVariant = palette.hairline,
        )
    } else {
        lightColorScheme(
            primary = palette.tint, onPrimary = palette.onInk, background = palette.canvas, onBackground = palette.ink,
            surface = palette.row, onSurface = palette.ink, surfaceVariant = palette.surfaceSoft, onSurfaceVariant = palette.ink,
            outline = palette.hairline, surfaceContainerHigh = palette.card, surfaceContainer = palette.card,
            // 시스템이 그리는 창(메뉴, 시각 고르기)도 테마의 색을 쓰게 한다.
            primaryContainer = palette.surfaceSoft, onPrimaryContainer = palette.ink,
            secondaryContainer = palette.surfaceSoft, onSecondaryContainer = palette.ink,
            tertiaryContainer = palette.surfaceSoft, onTertiaryContainer = palette.ink,
            surfaceContainerHighest = palette.canvas, surfaceContainerLow = palette.card, surfaceContainerLowest = palette.card,
            secondary = palette.tint, tertiary = palette.tint, outlineVariant = palette.hairline,
        )
    }
    CompositionLocalProvider(LocalPalette provides palette) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
