import CoreLocation
import UIKit

/// 현재 위치에서 가장 가까운 역을 찾는다. 위치는 기기 안에서만 쓰고 어디로도 보내지 않는다.
/// 안내 중에는 잠금 화면 현황을 갱신할 수 있도록 앱을 깨워 두는 일도 맡는다(`keepActive`).
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    enum Failure: Error {
        case denied, unavailable, tooFar

        var message: String {
            switch self {
            case .denied: "위치 사용이 꺼져 있습니다. 설정 앱에서 스테이션의 위치 접근을 허용해 주세요."
            case .unavailable: "현재 위치를 확인하지 못했습니다. 지하에서는 위치가 잘 잡히지 않을 수 있습니다."
            case .tooFar: "가까운 곳에 지원하는 역이 없습니다."
            }
        }
    }

    /// 이보다 먼 역은 "가까운 역"으로 보지 않는다. (km)
    private static let maxDistance = 2.0

    private let manager = CLLocationManager()
    private var waiters: [CheckedContinuation<CLLocation?, Never>] = []
    private var authWaiters: [CheckedContinuation<Void, Never>] = []

    /// 안내 중에 앱을 깨워 두는 데만 쓰는 관리자. 가까운 역을 찾는 쪽과 정확도 설정이 섞이지 않게 따로 둔다.
    private var keeper: CLLocationManager?
    private var session: CLBackgroundActivitySession?

    /// 안내 중에 위치 업데이트를 켜 두거나 끈다. 같은 값으로 여러 번 불러도 된다.
    /// iOS는 소리 없는 오디오로만 깨어 있는 앱이 잠금 화면 현황을 갱신하지 못하게 막고, 위치를 받는 앱의 갱신은 받아 준다.
    /// 받은 위치는 쓰지 않고 버린다. 필요한 것은 깨어 있는 상태뿐이라 정확도도 가장 낮게 둔다.
    /// 권한은 여기서 묻지 않는다. 허용하지 않은 사용자는 알림과 예상 시각 표시로 안내받는다.
    func keepActive(_ on: Bool) {
        guard on else {
            guard keeper != nil else { return }
            keeper?.stopUpdatingLocation()
            keeper = nil
            session?.invalidate()
            session = nil
            return
        }
        // '앱을 쓰는 동안' 권한으로는 화면에 있을 때 시작한 업데이트만 뒤에서 이어진다.
        guard keeper == nil, isAuthorized, UIApplication.shared.applicationState != .background else { return }
        session = CLBackgroundActivitySession()
        let keeper = CLLocationManager()
        keeper.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        keeper.distanceFilter = 1000
        keeper.pausesLocationUpdatesAutomatically = false
        keeper.allowsBackgroundLocationUpdates = true
        keeper.startUpdatingLocation()
        self.keeper = keeper
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isAuthorized: Bool {
        manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }

    /// 위치 권한을 아직 물은 적이 없는지
    var isUndetermined: Bool { manager.authorizationStatus == .notDetermined }

    /// 아직 묻지 않았으면 위치 권한을 묻고, 사용자가 답할 때까지 기다린다.
    func requestAuthorization() async {
        guard isUndetermined else { return }
        manager.requestWhenInUseAuthorization()
        await withCheckedContinuation { authWaiters.append($0) }
    }

    /// `prompt`가 참이면 아직 묻지 않은 경우 위치 권한을 묻는다.
    func nearestStation(prompt: Bool) async -> Result<String, Failure> {
        switch await currentLocation(prompt: prompt) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let location):
            guard let (name, km) = Self.nearest(to: location.coordinate), km <= Self.maxDistance else { return .failure(.tooFar) }
            return .success(name)
        }
    }

    /// 가까운 순서로 역 몇 곳. 권한을 묻지 않으며, 위치를 모르면 빈 목록.
    func nearbyStations(count: Int) async -> [String] {
        guard case .success(let location) = await currentLocation(prompt: false) else { return [] }
        return Self.nearest(to: location.coordinate, count: count, within: Self.maxDistance)
    }

    private func currentLocation(prompt: Bool) async -> Result<CLLocation, Failure> {
        if isUndetermined {
            guard prompt else { return .failure(.denied) }
            await requestAuthorization()
        }
        guard isAuthorized else { return .failure(.denied) }

        let location: CLLocation? = await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if waiters.count == 1 { manager.requestLocation() }
        }
        guard let location else { return .failure(.unavailable) }
        return .success(location)
    }

    /// `km` 안에 있는 역을 가까운 순서로 `count`곳까지.
    static func nearest(to point: CLLocationCoordinate2D, count: Int, within km: Double) -> [String] {
        let cosLat = cos(point.latitude * .pi / 180)
        return StationCoordinates.all.map { name, c -> (String, Double) in
            let dy = (c.lat - point.latitude) * 111.0, dx = (c.lon - point.longitude) * 111.0 * cosLat
            return (name, (dx * dx + dy * dy).squareRoot())
        }
        .filter { $0.1 <= km }
        .sorted { $0.1 < $1.1 }
        .prefix(count)
        .map(\.0)
    }

    static func nearest(to point: CLLocationCoordinate2D) -> (name: String, km: Double)? {
        let cosLat = cos(point.latitude * .pi / 180)
        var best: (String, Double)?
        for (name, c) in StationCoordinates.all {
            // 가까운 거리끼리 비교하는 것이라 평면 근사로 충분하다.
            let dy = (c.lat - point.latitude) * 111.0, dx = (c.lon - point.longitude) * 111.0 * cosLat
            let km = (dx * dx + dy * dy).squareRoot()
            if best == nil || km < best!.1 { best = (name, km) }
        }
        return best
    }

    private func finish(_ location: CLLocation?) {
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(returning: location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.finish(last) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(nil) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            guard manager.authorizationStatus != .notDetermined else { return }
            let pending = self.authWaiters
            self.authWaiters = []
            pending.forEach { $0.resume() }
        }
    }
}
