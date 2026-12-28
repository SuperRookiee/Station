import Foundation

/// 처음 실행했을 때 차례로 거치는 단계: 권한을 안내한 뒤 테마와 글꼴을 고르고, 자주 가는 경로를 넣는다.
enum WelcomeStep: Int, CaseIterable {
    case permissions, theme, font, favorite

    var next: WelcomeStep? { WelcomeStep(rawValue: rawValue + 1) }

    /// 되돌아갈 단계. 권한은 시스템 창을 다시 띄울 수 없으므로 그 단계로는 돌아가지 않는다.
    var previous: WelcomeStep? {
        guard let step = WelcomeStep(rawValue: rawValue - 1), step != .permissions else { return nil }
        return step
    }

    /// 앱을 열 때 이어서 보여 줄 단계. 보여 줄 것이 없으면 nil.
    /// `saved`는 안내 도중에 적어 둔 단계이고, `canAskPermissions`는 권한을 아직 묻지 않았는지다.
    static func resume(finished: Bool, saved: Int?, canAskPermissions: Bool) -> WelcomeStep? {
        if finished { return nil }
        // 권한을 묻고 난 뒤에 앱이 꺼졌으면 그다음 단계부터 잇는다.
        if let step = saved.flatMap(WelcomeStep.init(rawValue:)), step != .permissions { return step }
        // 적어 둔 단계 없이 권한에 이미 답한 사람은 이 안내가 생기기 전부터 쓰던 사람이므로 안내하지 않는다.
        return canAskPermissions ? .permissions : nil
    }
}
