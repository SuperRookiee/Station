import CoreLocation

/// 현재 위치에서 가장 가까운 역을 찾는다. 위치는 기기 안에서만 쓰고 어디로도 보내지 않는다.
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

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var isAuthorized: Bool {
        manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways
    }

    /// `prompt`가 참이면 아직 묻지 않은 경우 위치 권한을 묻는다.
    func nearestStation(prompt: Bool) async -> Result<String, Failure> {
        if manager.authorizationStatus == .notDetermined {
            guard prompt else { return .failure(.denied) }
            manager.requestWhenInUseAuthorization()
            await withCheckedContinuation { authWaiters.append($0) }
        }
        guard isAuthorized else { return .failure(.denied) }

        let location: CLLocation? = await withCheckedContinuation { continuation in
            waiters.append(continuation)
            if waiters.count == 1 { manager.requestLocation() }
        }
        guard let location else { return .failure(.unavailable) }
        guard let (name, km) = Self.nearest(to: location.coordinate), km <= Self.maxDistance else { return .failure(.tooFar) }
        return .success(name)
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
