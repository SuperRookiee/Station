package io.github.superrookiee.station.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicSecureTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextObfuscationMode
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.service.SeoulTrainService
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.launch

private sealed interface KeyCheck {
    data object Idle : KeyCheck
    data object Running : KeyCheck
    data class Ok(val trains: Int) : KeyCheck
    data class Failed(val message: String) : KeyCheck
}

// 설정 > 개인 API 키 입력. 넣은 키가 있으면 빌드에 넣은 키 대신 그 키로 열차 위치를 받는다.
@Composable
fun ApiKeyScreen(model: AppModel, onBack: () -> Unit) {
    val p = LocalPalette.current
    val settings = model.settings
    val field = rememberTextFieldState(settings.apiKey)
    var showing by remember { mutableStateOf(false) }
    var check by remember { mutableStateOf<KeyCheck>(KeyCheck.Idle) }
    val scope = rememberCoroutineScope()
    val uri = LocalUriHandler.current
    val red = if (p.dark) Color(0xFFFF6B60) else Color(0xFFD32F2F)

    // 칸에 적힌 것을 곧바로 설정에 옮긴다.
    LaunchedEffect(field) {
        snapshotFlow { field.text.toString() }.drop(1).collect {
            settings.apiKey = it
            check = KeyCheck.Idle
            model.keyChanged()
        }
    }
    val keys = settings.keys

    CardScreen(bar = { TopBar("개인 API 키", onBack) }) {
        GroupTitle("개인 키")
        CardRows {
            row {
                CardRow {
                    Box(Modifier.weight(1f)) {
                        if (field.text.isEmpty()) Label("인증키 붙여 넣기", maxLines = 1)
                        // 키는 글자 하나하나를 견줘 봐야 하므로 테마 글꼴 대신 고정폭으로 보여 준다.
                        BasicSecureTextField(
                            state = field,
                            textObfuscationMode = if (showing) TextObfuscationMode.Visible else TextObfuscationMode.RevealLastTyped,
                            textStyle = textStyle(TextSize.body, color = p.ink).copy(fontFamily = FontFamily.Monospace),
                            cursorBrush = SolidColor(p.tint),
                            // 키는 영문과 숫자뿐이라 한글 자판이 먼저 뜨지 않게 한다
                            keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, keyboardType = KeyboardType.Password, imeAction = ImeAction.Done),
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                    Box(Modifier.size(36.dp).clickable(role = Role.Button) { showing = !showing }, contentAlignment = Alignment.Center) {
                        Icon(
                            if (showing) Icons.EyeOff else Icons.Eye,
                            contentDescription = if (showing) "인증키 가리기" else "인증키 보기", tint = p.ink, modifier = Modifier.size(22.dp),
                        )
                    }
                }
            }
            if (keys.keyLooksWrong) {
                row {
                    CardRow {
                        Icon(Icons.Warning, contentDescription = null, tint = red, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(8.dp))
                        Label("인증키는 영문과 숫자로만 되어 있습니다. 다시 확인해 주세요.", TextSize.footnote, color = red)
                    }
                }
            }
            if (keys.hasOwnKey) {
                row {
                    CardRow(Modifier.clickable(role = Role.Button) { field.clearText() }) { Label("키 지우기", color = red) }
                }
            }
        }
        GroupNote(
            when {
                keys.keyLooksWrong -> "넣은 키를 쓸 수 없어 조회가 되지 않습니다."
                keys.hasOwnKey -> "지금은 여기에 넣은 키로 열차 위치를 받습니다."
                keys.usesBuiltInKey -> "비어 있으면 앱에 들어 있는 기본 키를 씁니다. 여기에 키를 넣으면 그 키를 대신 씁니다."
                else -> "비어 있으면 공개 샘플 키를 써서 노선당 열차가 5대까지만 보입니다."
            },
        )

        Spacer(Modifier.size(22.dp))
        CardRows {
            row {
                val busy = check == KeyCheck.Running
                CardRow(
                    Modifier.clickable(enabled = !busy && !keys.keyLooksWrong, role = Role.Button) {
                        // 지금 쓰는 키로 2호선을 한 번 조회해 본다.
                        val line = SubwayLine.all.firstOrNull { it.name == "2호선" } ?: return@clickable
                        check = KeyCheck.Running
                        scope.launch {
                            check = try {
                                KeyCheck.Ok(SeoulTrainService(settings.keys.effectiveKey).trains(line).size)
                            } catch (error: Exception) {
                                KeyCheck.Failed(error.message ?: "확인하지 못했습니다.")
                            }
                        }
                    },
                ) {
                    when (val state = check) {
                        KeyCheck.Idle -> Label("지금 쓰는 키 확인", weight = FontWeight.Medium, color = if (keys.keyLooksWrong) p.hairline else p.ink)
                        KeyCheck.Running -> {
                            CircularProgressIndicator(Modifier.size(18.dp), color = p.ink, strokeWidth = 2.dp)
                            Spacer(Modifier.width(8.dp))
                            Label("확인하는 중")
                        }
                        is KeyCheck.Ok -> {
                            Icon(Icons.CheckCircle, contentDescription = null, tint = p.success, modifier = Modifier.size(20.dp))
                            Spacer(Modifier.width(8.dp))
                            Label("정상 · 열차 ${state.trains}대 수신", color = p.success)
                        }
                        is KeyCheck.Failed -> {
                            Icon(Icons.Warning, contentDescription = null, tint = red, modifier = Modifier.size(20.dp))
                            Spacer(Modifier.width(8.dp))
                            Label("확인 실패 · 다시 시도", color = red)
                        }
                    }
                }
            }
            (check as? KeyCheck.Failed)?.let { failed ->
                row { CardRow { Label(failed.message, TextSize.footnote, color = red) } }
            }
            row {
                CardRow(Modifier.clickable(role = Role.Button, onClickLabel = "서울 열린데이터광장 열기") { uri.openUri("https://data.seoul.go.kr/") }) {
                    Label("키 발급받기", weight = FontWeight.Medium, modifier = Modifier.weight(1f))
                    Label("서울 열린데이터광장", weight = p.detailWeight)
                    Spacer(Modifier.width(6.dp))
                    Icon(Icons.ArrowOut, contentDescription = null, tint = p.ink, modifier = Modifier.size(16.dp))
                }
            }
        }
        GroupNote(
            "서울 열린데이터광장에서 ‘실시간 지하철 인증키’를 발급받아 넣습니다. 키 하나로 하루 ${"%,d".format(SeoulTrainService.DAILY_QUOTA)}번까지 조회할 수 있고, 확인도 한 번으로 셉니다. " +
                "넣은 키는 이 기기에만 암호화해 저장합니다. 서울시 서버가 암호화 연결(HTTPS)을 지원하지 않아 조회할 때는 키가 암호화 없이 전송되니 공용 와이파이에서는 유의해 주세요.",
        )
    }
}
