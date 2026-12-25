package io.github.superrookiee.station.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

// 카드와 화면 가장자리, 카드와 그 안의 글 사이의 간격. iOS 앱의 `CardSlice`와 같은 값이다.
object CardMetrics {
    // 화면 가장자리에서 카드까지
    val margin = 16.dp

    // 카드 가장자리에서 그 안의 글까지
    val padding = 20.dp
}

// 카드에 넣을 줄들을 모으는 곳
class CardRowsScope {
    internal val rows = mutableListOf<@Composable () -> Unit>()

    fun row(content: @Composable () -> Unit) {
        rows += content
    }
}

// 한 묶음의 줄들을 옅은 그림자가 깔린 카드 한 장으로 그린다. 줄 사이에는 글이 시작하는 자리부터 가는 선을 긋는다.
@Composable
fun CardRows(
    modifier: Modifier = Modifier,
    color: Color = LocalPalette.current.row,
    rule: Color = LocalPalette.current.hairline,
    // 줄 사이의 선이 시작하는 자리 (카드 왼쪽 가장자리에서)
    ruleInset: Dp = CardMetrics.padding,
    outlined: Boolean = true,
    content: CardRowsScope.() -> Unit,
) {
    val rows = CardRowsScope().apply(content).rows
    Column(modifier.fillMaxWidth().card(color, outlined = outlined)) {
        rows.forEachIndexed { i, row ->
            if (i > 0) HorizontalDivider(Modifier.padding(start = ruleInset, end = CardMetrics.padding), color = rule)
            row()
        }
    }
}

// 카드 안의 한 줄에 두는 여백
@Composable
fun CardRow(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier.fillMaxWidth().heightIn(min = 54.dp).padding(horizontal = CardMetrics.padding, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

// 카드 위에 붙는 작은 이름표
@Composable
fun GroupTitle(text: String) {
    Eyebrow(text, Modifier.padding(start = CardMetrics.padding, top = 22.dp, bottom = 8.dp).semantics { heading() })
}

// 카드 아래에 붙는 설명
@Composable
fun GroupNote(text: String, color: Color = LocalPalette.current.ink) {
    Note(text, Modifier.padding(start = CardMetrics.padding, end = CardMetrics.padding, top = 8.dp), color)
}

// 위쪽 막대 아래로 카드들이 내려가는 화면의 틀. 내용은 위아래로 밀 수 있다.
@Composable
fun CardScreen(bar: @Composable () -> Unit, content: @Composable () -> Unit) {
    val p = LocalPalette.current
    Column(Modifier.fillMaxSize().background(p.canvas).statusBarsPadding()) {
        bar()
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = CardMetrics.margin)
                .padding(bottomInset(32.dp)),
        ) {
            content()
        }
    }
}

// 화면 맨 아래에 둘 여백: 시스템 내비게이션 막대만큼에 `extra`를 더한다.
@Composable
fun bottomInset(extra: Dp = 0.dp): PaddingValues {
    val bars = WindowInsets.navigationBars.asPaddingValues()
    return PaddingValues(bottom = bars.calculateBottomPadding() + extra)
}
