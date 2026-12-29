# 스테이션 (Station)

수도권 지하철에서 내릴 역을 놓치지 않게 알려 주는 앱이다. 도착역을 고르면 환승을 포함한 경로를 찾고, 사용자가 탄 열차의 실시간 위치를 따라가며 하차·환승 시점에 알림과 음성으로 알린다. iOS 판(SwiftUI)이 원본이고, 안드로이드 판(Kotlin, Jetpack Compose)은 그것을 옮긴 것이다. 서버는 없고, 밖으로 나가는 통신은 서울시 실시간 지하철 API 하나뿐이다.

## 폴더

| 경로 | 내용 |
|---|---|
| `Station/` | iOS 앱. `App/`(상태와 안내 로직), `Models/`(노선·경로·급행·환승), `Services/`(API, 알림, 위치, 음성, 키체인), `Views/` |
| `Shared/` | 앱과 위젯 확장이 함께 쓰는 코드: `Theme.swift`(테마 12벌과 따로 고르는 글꼴), `TripActivityAttributes.swift`, 글꼴 |
| `StationWidgets/` | 잠금 화면과 다이내믹 아일랜드의 Live Activity |
| `StationTests/` | XCTest. 가짜 운행 데이터는 `Support.swift`의 `MockTrainService`와 `Fixture` |
| `android/core/` | 안드로이드에 기대지 않는 순수 Kotlin 모듈(모델, `TrainService`, `TripTracker`). JVM에서 바로 테스트한다 |
| `android/app/` | Compose 화면, 포그라운드 서비스(`trip/TripService.kt`), 알림, 설정 |
| `Config/` | 원본 자료(`*.json`), 생성 스크립트(`gen_*.py`), 빌드 설정(`*.xcconfig`, `Info.plist`), `export.sh` |

`Export/`와 `build/`는 산출물이고 저장소에 올리지 않는다.

## 핵심 구조

iOS와 안드로이드는 같은 이름의 타입을 같은 역할로 쓴다. 한쪽을 읽으면 다른 쪽도 찾을 수 있다.

- `SubwayLine`: 운행 계통 하나와 그 역 순서. 역 배열의 인덱스가 곧 노선 위의 위치다. 지선이 있는 노선은 같은 `name`으로 계통마다 하나씩 만든다.
- `Train`: 열차 한 대의 위치. 좌표가 아니라 "어느 역에 진입·도착·출발"로 표현된다.
- `RoutePlanner`(`Route.swift`): 역 이름 두 개로 최단 경로를 찾아 `Leg`(갈아타지 않는 구간) 배열로 돌려준다. 경유역과 경로 종류(`RouteOption`)를 고를 수 있다.
- `TripTracker`: 안내의 중심이다. `Leg`를 차례로 따라가며 고른 열차의 위치로 단계(`choosing`, `waiting(n)`, `riding(n)`, `arrived`, `lost`)를 계산하고 알림을 보낸다. 다음 호출까지의 간격은 `pollSeconds`가 정한다.
- `TrainService` / `SeoulTrainService`: `http://swopenapi.seoul.go.kr/api/subway/{키}/json/...`의 `realtimePosition`(열차 위치)과 `realtimeStationArrival`(도착 예정)을 부른다.
- `Express`: 급행 열차가 어느 역에 서는지 판별한다. 코레일 노선은 시각표의 열차 번호로, 번호를 모르면 행선지로 좁힌다. 확신할 수 없으면 사용자가 확인하도록 표시한다.
- `FastTransfer`: 환승 통로와 가까운 칸·문. `Holidays`: 평일·휴일 시각표 판별. `NetworkMap`: 2호선을 원으로 두고 나머지를 가로·세로·대각선으로 이은 도식 노선도. 역의 자리는 실제 위치가 아니라 `Config/map_layout.json`에 적은 도식 좌표이고(`StationLayout`), 실제 위도·경도(`StationCoordinates`)는 가까운 역을 찾는 데만 쓴다.
- `AppModel`: 앱 전체 상태(출발역, 최근에 간 역, 즐겨찾기 경로(`FavoriteRoute`, 정해진 시각 알림 포함), 진행 중인 안내의 저장과 복원). `AppSettings`: 사용자 설정.

플랫폼에 따라 다른 점:

- iOS는 안내 중에 `Speaker`가 소리 없는 오디오를 틀어 앱을 깨워 두므로(`Speaker.staysAwake`, 끄는 설정은 없다) 앱을 내려 두거나 화면을 잠가도 열차 위치를 확인한다. 다만 iOS는 오디오로만 깨어 있는 앱의 Live Activity 갱신을 버리므로, 위치 권한이 있으면 안내 중에 위치 업데이트도 켜 둔다(`LocationService.keepActive`). 앱이 꺼졌을 때는 미리 걸어 둔 예상 시각 알림(`fallbackID`, `arrivalID`)과 Live Activity의 남은 시간 표시에 기댄다.
- 안드로이드는 `TripService`(포그라운드 서비스)가 앱을 내려 둬도 계속 추적하고, `TripTracker`는 바뀌지 않는 `TripState`를 내보내 화면이 그것만 보고 그린다.
- 안드로이드에는 위젯과 단축어가 아직 없다. iOS에는 Siri 단축어(`App/Shortcuts.swift`)가 있다.

## 지켜야 할 제약

- **호출 한도**: 인증키 하나에 하루 1,000회다(위치 조회와 도착 조회를 합쳐 센다). 호출을 늘리는 변경은 `pollSeconds`의 간격 규칙을 함께 본다. 호출 사이에는 역 사이 운행 시간으로 화면의 열차를 어림해 움직인다.
- **인증키**: 저장소에 넣지 않는다. `Config/Secrets.xcconfig`(gitignore됨)의 `SEOUL_API_KEY`를 두 앱의 빌드가 함께 읽는다. 키가 없으면 공개 샘플 키로 동작하고 노선당 열차가 5대까지만 보인다. 사용자가 넣은 키는 iOS 키체인에 둔다.
- **HTTP**: 서울시 서버는 HTTPS를 받지 않는다. 그 호스트 하나만 예외로 열어 두었다(`Config/Info.plist`, 안드로이드 `network_security_config.xml`). 키가 주소에 들어가므로 오류 문구나 로그에 주소를 내보내지 않는다.
- **개인정보**: 수집하지 않는다. 위치는 가까운 역을 찾는 데와 iOS에서 안내 중 앱을 깨워 두는 데(`LocationService.keepActive`, 받은 값은 버린다)만 쓰고 저장하거나 보내지 않는다. 다루는 정보가 달라지면 `PRIVACY.md`도 고친다.
- **생성 파일**: `Station/Models/`의 `LineCatalog.swift`, `ExpressData.swift`, `FastTransferData.swift`, `SegmentTimeData.swift`, `StationCoordinates.swift`, `StationLayout.swift`와 `android/core/src/main/resources/data/*.json`은 직접 고치지 않는다. `Config/`의 원본을 고친 뒤 스크립트로 다시 만든다. 각 스크립트 맨 위에 사용법이 있다.
- **안내 음성**: 소리 내어 읽는 문장은 모두 `Station/Voice/`에 문장마다 mp3 하나로 미리 만들어 두고(`Config/gen_voice.py`, MeloTTS), 두 앱이 같은 폴더를 읽는다. 파일이 없는 문장은 기기 음성이 읽어 목소리가 바뀌므로, 읽는 문장을 바꾸거나 역·노선이 늘면 음성도 다시 만든다. 빠진 파일은 두 앱의 테스트가 알려 준다. 어느 파일이 어느 문장인지는 `Config/voice_index.tsv`에 있다.
- **양쪽 맞추기**: 모델 로직이나 자료 규칙을 바꾸면 iOS와 안드로이드를 함께 고친다. 자료를 거르는 규칙은 iOS 쪽 `gen_*.py`와 `gen_android.py`가 같아야 한다.
- **디자인 규칙**: 화면은 색과 글꼴을 직접 정하지 않고 `Theme`에서 꺼내 쓴다. 회색 글씨 대신 굵기와 크기로 위아래를 나누고, 누르는 것은 알약 모양, 아이콘 버튼은 동그라미다. 노선 색은 어느 테마에서나 그대로 둔다. 자세한 규칙은 `Shared/Theme.swift`의 `Theme` 주석에 있다.

## 화면 설계 원칙

이동 중에 잠깐 봐도 지금 무엇을 확인하고 어떤 행동을 해야 하는지 알 수 있게 한다. **한 화면에서 가장 중요한 정보나 행동 하나를 먼저 정한다.** 새 항목을 추가할 때는 기존 항목 중 무엇을 줄이거나 접을 수 있는지도 함께 검토한다.

| 화면·단계 | 가장 먼저 보일 정보와 행동 |
|---|---|
| 홈 | 목적지 검색과 즐겨찾기 선택. 겹친 승차권은 출발역과 도착역이 먼저 읽히게 한다. |
| 카드 상세 | 홈에서 승차권 한 장을 꺼낸 화면이다. 소요 시간과 환승 횟수를 비교하고 출발할 수 있게 한다. |
| 열차 선택 | 탈 수 있는 열차의 행선지와 도착 예정 시간 |
| 열차 대기 | 선택한 열차가 승차역에 도착하기까지 남은 시간 |
| 탑승 중 | 다음 환승역이나 하차역까지 남은 정거장 수와 시간 |
| 환승 직전 | 환승역, 갈아탈 노선과 방면, 빠른 환승 칸·문 |
| 하차 직전 | 내릴 역과 하차 시점 |
| 도착 | 도착 확인과 안내 종료 |

- **필요할 때 펼친다.** 경로가 하나면 선택기를 숨긴다. 여러 개면 경로 이름보다 시간과 환승 횟수를 강조한다. 구간별 상세 정보와 전체 경로는 요청할 때 펼치고, 편집·삭제처럼 드문 동작은 메뉴에 모은다.
- **중복을 줄인다.** 같은 정보는 한 번만 표시한다. 예를 들어 승차권 순서를 숫자와 점으로 중복 표시하지 않는다. 안내 단계가 바뀌면 이미 끝난 선택과 지난 구간의 비중을 낮춘다.
- **여백과 글자 크기로 구분한다.** 승차권처럼 독립적인 내용에 카드를 쓰고, 관련 항목은 여백과 가는 구분선으로 묶는다. 배경색은 선택 상태와 주요 동작을 강조할 때 쓰고 바코드 같은 장식은 작게 둔다.
- **놓치면 안 되는 정보는 남긴다.** 알림이 꺼졌거나 위치 갱신이 멈춘 경우, 급행 정차 여부를 확인해야 하는 경우에는 영향과 필요한 행동을 접지 않는다. 실시간 정보와 예상값을 구분한다.
- **같은 기능은 일관되게 표현한다.** 카드 상세와 안내 화면의 경로 선택처럼 같은 기능은 플랫폼별 공통 컴포넌트를 재사용한다. iOS와 안드로이드에서 용어, 정보 순서, 선택 표시를 맞춘다. 선택이 이번 안내, 해당 카드, 앱 전체 중 어디에 적용되는지 분명히 한다.
- **움직임으로 화면의 관계를 보여 준다.** 어느 승차권을 꺼내도 같은 속도로 전환한다. 좌우로 넘길 때는 카드만 손가락을 따라 움직이고 아래 정보는 제자리에서 부드럽게 바뀐다. 메뉴를 닫으면 즉시 복귀를 시작한다. 시스템의 동작 줄이기 설정을 존중한다.

화면을 바꾼 뒤에는 긴 역 이름, 큰 글씨, 작은 화면에서도 핵심 정보와 주요 버튼이 가려지지 않는지 확인한다. 장식이나 설명을 숨겨도 화면 읽기 기능으로 선택 상태와 버튼의 역할을 알 수 있어야 한다.

## 빌드와 테스트

iOS (Xcode 16 이상, iOS 17 이상, Swift 5). 프로젝트가 폴더 동기화 그룹을 쓰므로 새 파일을 만들어도 `project.pbxproj`를 고칠 필요가 없다.

```bash
xcodebuild test -project Station.xcodeproj -scheme Station -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

안드로이드 (JDK 25, Android SDK 플랫폼 37.2, minSdk 26). JDK는 `/opt/homebrew/opt/openjdk@25`에 있고 PATH에 들어 있지 않으므로 `JAVA_HOME`으로 지정한다. SDK 위치는 `android/local.properties`의 `sdk.dir`에 적는다.

```bash
cd android && JAVA_HOME=/opt/homebrew/opt/openjdk@25 ./gradlew :core:test :app:assembleDebug
```

노선도의 역 자리를 고친 뒤(`Config/map_layout.json`) iOS 자료 다시 만들기. 너무 붙은 역이나 비스듬한 구간이 생기면 경고로 알려 준다:

```bash
python3 Config/gen_layout.py Config/lines.json Config/map_layout.json Station/Models/StationLayout.swift
```

안내 음성 다시 만들기(없는 파일만 만든다. MeloTTS를 설치한 파이썬과 ffmpeg가 필요하다):

```bash
python3 Config/gen_voice.py android/core/src/main/resources/data Station/Voice Config/voice_index.tsv
```

원본 자료를 고친 뒤 안드로이드 자료 다시 만들기:

```bash
python3 Config/gen_android.py Config Station/Models/StationCoordinates.swift android/core/src/main/resources/data
```

`Config/export.sh`는 두 앱을 빌드해 `Export/`에 ipa와 apk를 만들고 연결된 아이폰에 설치한다. `--no-install`을 붙이면 설치를 건너뛴다.

## 작업 방식

- 주석, 화면 문구, 커밋 메시지는 한국어로 쓴다. 주석은 "~한다" 꼴의 평서문이고, 무엇을 하는지보다 왜 그렇게 하는지를 적는다.
- 로직을 바꾸면 테스트를 함께 고친다. 시간에 기대는 로직은 `now`를 인자로 받아 테스트할 수 있게 한다(`TripTracker.pollSeconds`, `Express.stop` 참고).
- 커밋과 푸시는 하지 않는다. 사용자가 직접 하므로 실행할 명령만 알려 준다.
- 커밋 메시지에 `Co-Authored-By` 줄을 넣지 않는다. 메시지 초안이나 커밋 명령을 건넬 때도 마찬가지다. 이 줄이 있으면 GitHub가 그 계정을 기여자로 센다.
- 사용자에게는 한국어로 답한다.
