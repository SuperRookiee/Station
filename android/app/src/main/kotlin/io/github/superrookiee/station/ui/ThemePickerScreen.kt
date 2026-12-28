package io.github.superrookiee.station.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.superrookiee.station.AppModel

// 설정에서 테마를 고르는 화면. 테마마다 라이트와 다크의 모습을 나란히 보여 준다.
@Composable
fun ThemePickerScreen(model: AppModel, onBack: () -> Unit) {
    CardScreen(bar = { TopBar("테마", onBack) }) {
        Spacer(Modifier.height(4.dp))
        ThemeChoices(model)
        Spacer(Modifier.height(14.dp))
        Note(
            "테마는 색과 모서리, 글씨 굵기를 바꿉니다. 글꼴과 밝고 어두운 정도는 설정의 글꼴과 화면 모드에서 따로 정합니다. 노선 색은 어느 테마에서나 같습니다.",
            Modifier.padding(horizontal = 4.dp),
        )
    }
}

// 고를 수 있는 테마를 카드로 늘어놓은 것. 설정과 처음 실행 안내가 함께 쓴다.
@Composable
fun ThemeChoices(model: AppModel) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        for (style in ThemeStyle.entries) {
            ThemeCard(style, selected = model.settings.theme == style) { model.settings.theme = style }
        }
    }
}

// 테마 하나의 이름과 미리 보기
@Composable
private fun ThemeCard(style: ThemeStyle, selected: Boolean, onClick: () -> Unit) {
    val p = LocalPalette.current
    val spec = style.spec
    val shape = RoundedCornerShape(p.radiusLarge)
    Column(
        Modifier
            .fillMaxWidth()
            .card(p.row, outlined = false)
            .border(if (selected) 2.dp else 1.dp, if (selected) p.ink else p.hairline, shape)
            .pressClickable(wash = p.ink, role = Role.RadioButton, onClick = onClick)
            .semantics(mergeDescendants = true) {
                contentDescription = "${spec.name}, ${spec.summary}"
                this.selected = selected
            }
            .padding(12.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            ThemePreview(style, dark = false, label = "라이트", modifier = Modifier.weight(1f))
            ThemePreview(style, dark = true, label = "다크", modifier = Modifier.weight(1f))
        }
        Spacer(Modifier.height(12.dp))
        Row(Modifier.padding(horizontal = 4.dp).clearAndSetSemantics {}, verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Label(spec.name, weight = FontWeight.SemiBold)
                Spacer(Modifier.height(2.dp))
                Label(spec.summary, TextSize.caption)
            }
            Spacer(Modifier.width(8.dp))
            SelectionMark(selected, inactive = p.hairline)
        }
    }
}

// 안내 화면을 줄여 그린 것: 도착 예상 색 판과 버튼, 색 판 색들.
// 실제 화면을 줄인 그림이라 글씨 크기를 고정한다.
@Composable
private fun ThemePreview(style: ThemeStyle, dark: Boolean, label: String, modifier: Modifier = Modifier) {
    val spec = style.spec
    val corner = (minOf(spec.radiusLarge, 24) * 0.6f).dp
    val outer = RoundedCornerShape(corner + 4.dp)

    @Composable
    fun text(value: String, size: Int, weight: FontWeight, color: Color) {
        BasicText(value, style = textStyle(size.sp, weight, color).copy(lineHeight = (size * 1.2f).sp), maxLines = 1)
    }

    Column(
        modifier
            .clip(outer)
            .background(spec.canvas.color(dark))
            .border(1.dp, spec.hairline.color(dark), outer)
            .padding(9.dp)
            .clearAndSetSemantics {},
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(corner))
                .background(spec.blockArrival.color(dark))
                .padding(horizontal = 10.dp, vertical = 8.dp),
        ) {
            text("도착 예상", 9, FontWeight.Medium, spec.onBlock.color(dark))
            Spacer(Modifier.height(1.dp))
            text("10:57", 24, spec.displayWeight, spec.onBlock.color(dark))
        }
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.clip(CircleShape).background(spec.ink.color(dark)).padding(horizontal = 9.dp, vertical = 4.dp)) {
                text("안내", 9, FontWeight.Medium, spec.onInk.color(dark))
            }
            Spacer(Modifier.weight(1f))
            for (tone in listOf(spec.blockRoute, spec.blockNotice, spec.blockDone, spec.accent)) {
                Spacer(Modifier.width(5.dp))
                Box(Modifier.size(11.dp).clip(CircleShape).background(tone.color(dark)).border(0.5.dp, spec.hairline.color(dark), CircleShape))
            }
        }
        Spacer(Modifier.height(8.dp))
        text(label, 9, FontWeight.Medium, spec.ink.color(dark))
    }
}
