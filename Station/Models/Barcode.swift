import Foundation

/// 승차권마다 다른 바코드 무늬. 읽히는 부호는 아니고, 같은 글에서는 늘 같은 무늬가 나오게 해서
/// 승차권을 다시 그리거나 순서를 바꿔도 그 장의 무늬가 그대로이게 한다. 안드로이드와 같은 규칙을 쓴다.
enum Barcode {
    /// 실제 바코드처럼 양 끝에 두는 가는 막대 둘(막대·틈·막대)
    static let guardBars = [1, 1, 1]
    /// 양 끝 막대 사이에 놓는 막대와 틈의 수. 틈으로 시작해 틈으로 끝나야 하므로 홀수다.
    static let middle = 25
    /// 가는 것이 더 자주 나오게 한 폭의 후보. 굵은 것만 이어지면 바코드가 아니라 줄무늬로 보인다.
    private static let choices = [1, 1, 2, 2, 3, 1, 2, 4]

    /// 막대와 틈의 폭. 막대부터 시작해 번갈아 놓는다.
    static func widths(seed: String) -> [Int] {
        // FNV-1a로 글을 수 하나로 줄이고, xorshift로 그 수를 이어서 굴린다.
        var state: UInt32 = 2_166_136_261
        for byte in seed.utf8 { state = (state ^ UInt32(byte)) &* 16_777_619 }
        if state == 0 { state = 1 }
        var result = guardBars
        for _ in 0..<middle {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            result.append(choices[Int(state % UInt32(choices.count))])
        }
        return result + guardBars
    }
}
