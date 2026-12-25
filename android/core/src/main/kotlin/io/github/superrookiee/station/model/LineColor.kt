package io.github.superrookiee.station.model

import kotlin.math.pow

// 노선 색(0xRRGGBB) 바탕 위에 올리는 글씨 색을 정한다.
object LineColor {
    // 그 노선 색 바탕에 흰 글씨를 올렸을 때의 명도 대비 (WCAG 기준, 1...21).
    fun whiteContrast(hex: Int): Double {
        fun linear(c: Double) = if (c <= 0.03928) c / 12.92 else ((c + 0.055) / 1.055).pow(2.4)
        val r = linear(((hex shr 16) and 0xFF) / 255.0)
        val g = linear(((hex shr 8) and 0xFF) / 255.0)
        val b = linear((hex and 0xFF) / 255.0)
        return 1.05 / (0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05)
    }

    // 밝은 노선 색에서는 검은 글씨를 쓴다.
    fun usesDarkText(hex: Int): Boolean = whiteContrast(hex) < 3
}
