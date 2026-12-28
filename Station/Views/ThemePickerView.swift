import SwiftUI

/// 설정에서 테마를 고르는 화면. 테마마다 라이트와 다크의 모습을 나란히 보여 준다.
struct ThemePickerView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ThemeChoices()
                Text("테마는 색과 모서리, 글씨 굵기를 바꿉니다. 글꼴과 밝고 어두운 정도는 설정의 글꼴과 화면 모드에서 따로 정합니다. 노선 색은 어느 테마에서나 같습니다.")
                    .note()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Theme.canvas)
        .navigationTitle("테마")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 고를 수 있는 테마를 카드로 늘어놓은 것. 설정과 처음 실행 안내가 함께 쓴다.
struct ThemeChoices: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 14) {
            ForEach(ThemeStyle.allCases) { style in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { model.settings.theme = style }
                } label: {
                    ThemeCard(style: style, selected: model.settings.theme == style)
                }
                .buttonStyle(PressableButtonStyle(feedback: .selection))
                .accessibilityLabel("\(style.spec.name), \(style.spec.summary)")
                .accessibilityAddTraits(model.settings.theme == style ? .isSelected : [])
            }
        }
    }
}

/// 테마 하나의 이름과 미리 보기
private struct ThemeCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let style: ThemeStyle
    let selected: Bool

    var body: some View {
        let spec = style.spec
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ThemePreview(spec: spec, label: "라이트")
                    .environment(\.colorScheme, .light)
                ThemePreview(spec: spec, label: "다크")
                    .environment(\.colorScheme, .dark)
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(spec.name)
                        .fontWeight(.semibold)
                    Text(spec.summary)
                        .font(Theme.font(.caption))
                }
                .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(Theme.font(.title3))
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    .foregroundStyle(selected ? Theme.ink : Theme.hairline)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 4)
        }
        .padding(12)
        .cardBackground(Theme.row)
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                .strokeBorder(selected ? Theme.ink : Theme.hairline, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous))
    }
}

/// 안내 화면을 줄여 그린 것: 도착 예상 색 판과 버튼, 색 판 색들.
/// 실제 화면을 줄인 그림이라 글씨 크기를 고정한다.
private struct ThemePreview: View {
    let spec: ThemeSpec
    let label: String

    var body: some View {
        let corner = min(spec.radiusLarge, 24) * 0.6
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("도착 예상")
                    .font(Theme.font(size: 9, weight: .medium))
                Text("10:57")
                    .font(Theme.font(size: 24, weight: spec.displayWeight))
                    .monospacedDigit()
            }
            .foregroundStyle(spec.onBlock.color)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(spec.blockArrival.color, in: RoundedRectangle(cornerRadius: corner, style: .continuous))

            HStack(spacing: 5) {
                Text("안내")
                    .font(Theme.font(size: 9, weight: .medium))
                    .foregroundStyle(spec.onInk.color)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(spec.ink.color, in: Capsule())
                Spacer(minLength: 0)
                ForEach(Array([spec.blockRoute, spec.blockNotice, spec.blockDone, spec.accent].enumerated()), id: \.offset) { _, tone in
                    Circle()
                        .fill(tone.color)
                        .overlay { Circle().strokeBorder(spec.hairline.color, lineWidth: 0.5) }
                        .frame(width: 11, height: 11)
                }
            }
            Text(label)
                .font(Theme.font(size: 9, weight: .medium))
                .foregroundStyle(spec.ink.color)
        }
        .padding(9)
        .frame(maxWidth: .infinity)
        .background(spec.canvas.color, in: RoundedRectangle(cornerRadius: corner + 4, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: corner + 4, style: .continuous).strokeBorder(spec.hairline.color, lineWidth: 1) }
        .accessibilityHidden(true)
    }
}
