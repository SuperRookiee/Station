package io.github.superrookiee.station.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel

// 설정에서 글꼴을 고르는 화면. 글꼴마다 역 이름과 시각을 그 글꼴로 적어 보여 준다.
@Composable
fun FontPickerScreen(model: AppModel, onBack: () -> Unit) {
    CardScreen(bar = { TopBar("글꼴", onBack) }) {
        Spacer(Modifier.height(4.dp))
        FontChoices(model)
        Spacer(Modifier.height(14.dp))
        Note(
            "글꼴은 어느 테마에나 쓸 수 있습니다. 고른 글꼴에 없는 글자는 기기의 기본 글꼴로 나옵니다.",
            Modifier.padding(horizontal = 4.dp),
        )
    }
}

// 고를 수 있는 글꼴을 카드로 늘어놓은 것. 설정과 처음 실행 안내가 함께 쓴다.
@Composable
fun FontChoices(model: AppModel) {
    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        for (font in ThemeFont.entries) {
            FontCard(font, selected = model.settings.font == font) { model.settings.font = font }
        }
    }
}

// 글꼴 하나의 보기 글과 이름
@Composable
private fun FontCard(font: ThemeFont, selected: Boolean, onClick: () -> Unit) {
    val p = LocalPalette.current
    Row(
        Modifier
            .fillMaxWidth()
            .card(p.row, outlined = false)
            .border(if (selected) 2.dp else 1.dp, if (selected) p.ink else p.hairline, RoundedCornerShape(p.radiusLarge))
            .pressClickable(wash = p.ink, role = Role.RadioButton, onClick = onClick)
            .semantics(mergeDescendants = true) {
                contentDescription = "${font.title}, ${font.summary}"
                this.selected = selected
            }
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f).clearAndSetSemantics {}) {
            // 안내 화면에서 가장 크게 읽는 것이 역 이름과 시각이라 그 둘을 보기로 적는다.
            BasicText("서울 10:57", style = textStyle(TextSize.title2, p.displayWeight, p.ink, font), maxLines = 1)
            Spacer(Modifier.height(6.dp))
            // 이름과 설명은 보기와 달리 지금 고른 글꼴로 적어, 낯선 글꼴에서도 읽기 쉽게 한다.
            Label(font.title, weight = FontWeight.SemiBold)
            Spacer(Modifier.height(2.dp))
            Label(font.summary, TextSize.caption)
        }
        Spacer(Modifier.width(8.dp))
        SelectionMark(selected, inactive = p.hairline)
    }
}
