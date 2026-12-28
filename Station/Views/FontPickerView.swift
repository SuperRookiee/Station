import SwiftUI

/// 설정에서 글꼴을 고르는 화면. 글꼴마다 역 이름과 시각을 그 글꼴로 적어 보여 준다.
struct FontPickerView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                FontChoices()
                Text("글꼴은 어느 테마에나 쓸 수 있습니다. 고른 글꼴에 없는 글자는 기기의 기본 글꼴로 나옵니다.")
                    .note()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal)
            .padding(.vertical, 12)
        }
        .background(Theme.canvas)
        .navigationTitle("글꼴")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 고를 수 있는 글꼴을 카드로 늘어놓은 것. 설정과 처음 실행 안내가 함께 쓴다.
struct FontChoices: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 14) {
            ForEach(ThemeFont.allCases) { font in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { model.settings.font = font }
                } label: {
                    FontCard(font: font, selected: model.settings.font == font)
                }
                .buttonStyle(PressableButtonStyle(feedback: .selection))
                .accessibilityLabel("\(font.name), \(font.summary)")
                .accessibilityAddTraits(model.settings.font == font ? .isSelected : [])
            }
        }
    }
}

/// 글꼴 하나의 보기 글과 이름
private struct FontCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let font: ThemeFont
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                // 안내 화면에서 가장 크게 읽는 것이 역 이름과 시각이라 그 둘을 보기로 적는다.
                Text("서울 10:57")
                    .font(font.font(.title2).weight(Theme.displayWeight))
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    // 이름과 설명은 보기와 달리 지금 고른 글꼴로 적어, 낯선 글꼴에서도 읽기 쉽게 한다.
                    Text(font.name)
                        .fontWeight(.semibold)
                    Text(font.summary)
                        .font(Theme.font(.caption))
                }
            }
            .foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                .font(Theme.font(.title3))
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .foregroundStyle(selected ? Theme.ink : Theme.hairline)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardBackground(Theme.row)
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous)
                .strokeBorder(selected ? Theme.ink : Theme.hairline, lineWidth: selected ? 2 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: Theme.radiusLarge, style: .continuous))
    }
}
