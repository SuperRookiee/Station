# 스테이션

수도권 지하철에서 내릴 역을 놓치지 않게 알려 주는 iPhone 앱입니다. 도착역을 고르면 경로를 찾고, 탄 열차의 실제 위치를 따라가며 하차·환승 시점에 알림을 보냅니다.

## 실행

Xcode 16 이상, iOS 17 이상이 필요합니다.

1. `Station.xcodeproj`를 Xcode로 엽니다.
2. `Station` 스킴으로 실행합니다.
3. 실제 기기에 올릴 때는 `Station`과 `StationWidgets` 두 타깃에 개발 팀을 지정하고 번들 ID를 자신의 것으로 바꿉니다.

테스트는 Xcode에서 ⌘U로 돌립니다.

### 안드로이드 (만드는 중)

`android/` 폴더에 Kotlin·Jetpack Compose로 옮기고 있습니다. 열차 추적과 안내, 하차·환승 알림, 노선도, 설정(테마·개인 API 키·출퇴근 경로)까지 옮겼습니다. 안내하는 동안에는 앱을 내려 둬도 열차 위치를 계속 확인하고 남은 정거장을 잠금 화면과 알림창에 보여 줍니다. 위젯과 단축어는 아직 없습니다. JDK 25와 Android SDK(플랫폼 37.2)가 필요하고, SDK 위치는 `android/local.properties`의 `sdk.dir`에 적습니다.

```bash
cd android && ./gradlew :core:test :app:assembleDebug
```

역 목록·급행·환승 자료는 iOS와 같은 원본에서 만듭니다. `Config`의 원본을 고쳤다면 다시 만듭니다.

```bash
python3 Config/gen_android.py Config Station/Models/StationCoordinates.swift android/core/src/main/resources/data
```

## 인증키

인증키 없이도 공개 샘플 키로 동작하지만 노선당 열차가 5대까지만 보입니다. 전체 열차를 보려면 [서울 열린데이터광장](https://data.seoul.go.kr/)에서 실시간 지하철 인증키를 발급받아 앱의 설정 → 개인 API 키 입력에 넣거나, `Config/Secrets.xcconfig`에 `SEOUL_API_KEY = 발급받은_키`를 적고 빌드합니다. 저장소에 키를 넣지 마세요. 안드로이드 빌드도 같은 파일의 키를 읽습니다.

## 자료 출처

- 열차 운행 정보: 서울특별시 [서울 열린데이터광장](https://data.seoul.go.kr/)
- 빠른 환승, 역 사이 운행 시간: 서울교통공사, 한국철도공사 광역전철 시각표
- 역 좌표: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL)
- 역 목록: 한국어 위키백과 (CC BY-SA)
- 공휴일: 한국천문연구원 월력요항
- 글꼴: 나눔명조, Sunflower, 도현, Orbit (SIL Open Font License 1.1, `Shared/Fonts/OFL-*.txt`)

운행 정보는 실제 운행과 차이가 날 수 있습니다. 앱이 다루는 정보는 [개인정보 처리방침](PRIVACY.md)에 정리했습니다.

## 라이선스

코드는 [MIT 라이선스](LICENSE)를 따릅니다. 함께 들어 있는 자료는 위 출처 각각의 이용 조건을 따릅니다.
