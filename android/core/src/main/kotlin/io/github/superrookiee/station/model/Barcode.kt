package io.github.superrookiee.station.model

// 승차권마다 다른 바코드 무늬. 읽히는 부호는 아니고, 같은 글에서는 늘 같은 무늬가 나오게 해서
// 승차권을 다시 그리거나 순서를 바꿔도 그 장의 무늬가 그대로이게 한다. iOS와 같은 규칙을 쓴다.
object Barcode {
    // 실제 바코드처럼 양 끝에 두는 가는 막대 둘(막대·틈·막대)
    val guardBars = listOf(1, 1, 1)

    // 양 끝 막대 사이에 놓는 막대와 틈의 수. 틈으로 시작해 틈으로 끝나야 하므로 홀수다.
    const val MIDDLE = 25

    // 가는 것이 더 자주 나오게 한 폭의 후보. 굵은 것만 이어지면 바코드가 아니라 줄무늬로 보인다.
    private val choices = intArrayOf(1, 1, 2, 2, 3, 1, 2, 4)

    // 막대와 틈의 폭. 막대부터 시작해 번갈아 놓는다.
    fun widths(seed: String): List<Int> {
        // FNV-1a로 글을 수 하나로 줄이고, xorshift로 그 수를 이어서 굴린다.
        var state = 2_166_136_261u
        for (byte in seed.toByteArray(Charsets.UTF_8)) state = (state xor (byte.toUInt() and 0xFFu)) * 16_777_619u
        if (state == 0u) state = 1u
        val result = guardBars.toMutableList()
        repeat(MIDDLE) {
            state = state xor (state shl 13)
            state = state xor (state shr 17)
            state = state xor (state shl 5)
            result += choices[(state % choices.size.toUInt()).toInt()]
        }
        return result + guardBars
    }
}
