package io.github.superrookiee.station.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import io.github.superrookiee.station.AppModel
import io.github.superrookiee.station.model.StationDirectory

// 알약 모양의 검색 칸. 적힌 글은 `state.text`로 읽는다.
@Composable
fun SearchField(
    state: TextFieldState,
    placeholder: String,
    modifier: Modifier = Modifier,
    focusRequester: FocusRequester = remember { FocusRequester() },
    onFocusChange: (Boolean) -> Unit = {},
    // 화면 위에 띄워 두는 칸: 바탕에서 떠 보이게 카드처럼 그린다.
    raised: Boolean = false,
    onSubmit: () -> Unit = {},
) {
    val p = LocalPalette.current
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = if (raised) 50.dp else 44.dp)
            .then(if (raised) Modifier.card(p.row, radius = 25.dp) else Modifier.clip(CircleShape).background(p.surfaceSoft))
            .padding(start = if (raised) 18.dp else 14.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Search, contentDescription = null, tint = p.ink, modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(8.dp))
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
            if (state.text.isEmpty()) Label(placeholder, maxLines = 1)
            BasicTextField(
                state = state,
                lineLimits = TextFieldLineLimits.SingleLine,
                textStyle = textStyle(TextSize.body, color = p.ink),
                cursorBrush = SolidColor(p.tint),
                keyboardOptions = KeyboardOptions(autoCorrectEnabled = false, imeAction = ImeAction.Search),
                onKeyboardAction = { onSubmit() },
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(focusRequester)
                    .onFocusChanged { onFocusChange(it.isFocused) },
            )
        }
        if (state.text.isNotEmpty()) {
            IconButton(onClick = { state.clearText() }) {
                Icon(Icons.Close, contentDescription = "검색어 지우기", tint = p.ink, modifier = Modifier.size(18.dp))
            }
        } else {
            Spacer(Modifier.width(10.dp))
        }
    }
}

// 검색어에 맞는 역 목록.
@Composable
fun StationResults(
    query: String,
    model: AppModel,
    modifier: Modifier = Modifier,
    // 목록에서 뺄 역 (도착역을 고를 때의 출발역)
    exclude: String? = null,
    onSelect: (String) -> Unit,
) {
    val p = LocalPalette.current
    val results = remember(query, exclude) { StationDirectory.search(query).map { it.name }.filter { it != exclude } }
    LaunchedEffect(Unit) { model.refreshNearby() }

    if (results.isEmpty()) {
        Column(
            modifier.fillMaxSize().padding(32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Spacer(Modifier.size(48.dp))
            Icon(Icons.Search, contentDescription = null, tint = p.ink, modifier = Modifier.size(40.dp))
            Spacer(Modifier.size(12.dp))
            Label("찾는 역이 없어요", TextSize.title3, FontWeight.SemiBold)
            Spacer(Modifier.size(6.dp))
            BasicLabelCentered("‘$query’와 맞는 역이 없습니다. 역 이름의 일부나 초성(예: ㄱㄴ)으로 찾아보세요.")
        }
        return
    }

    LazyColumn(modifier.fillMaxSize().imePadding()) {
        if (query.isBlank()) {
            // 아무것도 넣지 않았을 때는 고를 만한 역부터 보여 준다.
            val nearby = model.nearby.filter { it != exclude }
            val recents = model.recents.filter { it != exclude && it !in nearby }
            val favorites = model.favoriteStations.filter { it != exclude && it !in nearby && it !in recents }
            group("가까운 역", Icons.NearMe, nearby, onSelect)
            group("최근", Icons.Clock, recents, onSelect)
            group("즐겨찾기", Icons.Star, favorites, onSelect)
            if (nearby.isNotEmpty() || recents.isNotEmpty() || favorites.isNotEmpty()) item(key = "header-all") { GroupHeader("모든 역", null) }
        }
        rows("all", results, onSelect)
    }
}

@Composable
private fun BasicLabelCentered(text: String) {
    androidx.compose.foundation.text.BasicText(
        text,
        style = textStyle(TextSize.subheadline, color = LocalPalette.current.ink).copy(textAlign = TextAlign.Center),
    )
}

@Composable
private fun GroupHeader(title: String, icon: ImageVector?) {
    val p = LocalPalette.current
    Row(
        Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, top = 18.dp, bottom = 6.dp).semantics { heading() },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, contentDescription = null, tint = p.ink, modifier = Modifier.size(14.dp))
            Spacer(Modifier.width(6.dp))
        }
        Eyebrow(title)
    }
}

private fun LazyListScope.group(title: String, icon: ImageVector?, names: List<String>, onSelect: (String) -> Unit) {
    if (names.isEmpty()) return
    item(key = "header-$title") { GroupHeader(title, icon) }
    rows(title, names, onSelect)
}

private fun LazyListScope.rows(group: String, names: List<String>, onSelect: (String) -> Unit) {
    items(names, key = { "$group-$it" }) { name ->
        Column(Modifier.clickable { onSelect(name) }) {
            StationRow(name, Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 13.dp))
            HorizontalDivider(Modifier.padding(start = 20.dp), color = LocalPalette.current.hairline)
        }
    }
}

// 화면 위쪽의 막대: 동그란 뒤로 가기 단추, 가운데 제목, 오른쪽 끝의 동작.
@Composable
fun TopBar(title: String, onBack: () -> Unit, backLabel: String? = null, trailing: @Composable () -> Unit = {}) {
    Box(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 16.dp), contentAlignment = Alignment.Center) {
        Label(title, TextSize.body, FontWeight.SemiBold, maxLines = 1, modifier = Modifier.padding(horizontal = 76.dp).semantics { heading() })
        Box(Modifier.align(Alignment.CenterStart)) {
            if (backLabel != null) {
                BarButton(backLabel, onClick = onBack)
            } else {
                CircleIconButton(Icons.Back, "뒤로", size = 42.dp, onClick = onBack)
            }
        }
        Box(Modifier.align(Alignment.CenterEnd)) { trailing() }
    }
}

// 막대에 놓는 글씨 단추 (취소, 저장 등)
@Composable
fun BarButton(text: String, enabled: Boolean = true, strong: Boolean = false, color: Color = LocalPalette.current.ink, onClick: () -> Unit) {
    val p = LocalPalette.current
    Box(
        Modifier
            .heightIn(min = 42.dp)
            .clip(CircleShape)
            .background(p.surfaceSoft)
            .pressClickable(wash = p.ink, enabled = enabled, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        // 테마의 강조색은 옅은 바탕 위에서 흐려 보이므로, 본문과 같은 글씨 색으로 굵게 적는다.
        Label(text, TextSize.callout, FontWeight.SemiBold, if (enabled) color else p.hairline, maxLines = 1)
    }
}

// 전 노선의 역을 이름으로 찾는 화면. 출발역·경유역·즐겨찾기 선택에 함께 쓴다.
@Composable
fun StationSearchScreen(
    title: String,
    prompt: String,
    model: AppModel,
    exclude: String? = null,
    onBack: () -> Unit,
    // 위쪽 막대 오른쪽에 놓는 단추
    trailing: @Composable () -> Unit = {},
    onSelect: (String) -> Unit,
) {
    val p = LocalPalette.current
    val field = rememberTextFieldState()
    val query = field.text.toString()
    val focus = remember { FocusRequester() }
    // 화면이 뜨면 바로 자판을 올린다.
    LaunchedEffect(Unit) { focus.requestFocus() }

    Column(Modifier.fillMaxSize().background(p.canvas).safeDrawingPadding()) {
        TopBar(title, onBack, trailing = trailing)
        SearchField(
            field, prompt,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
            focusRequester = focus,
            onSubmit = {
                // 결과가 하나뿐이면 바로 고른다.
                val results = StationDirectory.search(query).filter { it.name != exclude }
                if (results.size == 1) onSelect(results[0].name)
            },
        )
        StationResults(query, model, exclude = exclude, onSelect = onSelect)
    }
}
