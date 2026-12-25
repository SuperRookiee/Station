# 스테이션

수도권 지하철에서 내릴 역을 놓치지 않게 알려 주는 iPhone 앱입니다. 도착역만 고르면 환승 경로를 찾고, 탄 열차의 실제 위치를 따라가며 하차·환승 시점에 알림을 보냅니다.

## 기능

- **경로 안내**: 도착역을 검색하면 환승을 포함한 경로를 자동으로 찾습니다. 초성 검색(ㅎㅎ → 혜화)을 지원합니다.
- **경로 선택**: 가장 빠른 경로와 환승이 적은 경로가 다르면 안내 화면에서 고를 수 있습니다. 열차를 타기 전까지 바꿀 수 있고, 고른 기준은 다음 안내에도 적용됩니다.
- **실시간 열차 추적**: 승차역으로 오는 열차 가운데 탈 열차를 고르면, 그 열차의 위치로 남은 정거장을 계산합니다. 환승역에서는 다음 구간으로 자동으로 넘어갑니다.
- **알림**: 정거장마다, 하차·환승 1~3정거장 전, 내릴 역 도착 시점에 알립니다. 설정에서 음성으로 읽게 할 수 있고, 무음 모드에서도 들립니다.
- **잠금 화면·다이내믹 아일랜드**: 남은 정거장 수와 도착 예상 시각을 실시간 현황(Live Activity)으로 보여 줍니다.
- **출발역 자동 인식**: 현재 위치에서 가장 가까운 역을 출발역으로 잡습니다.
- **출퇴근 경로**: 출근·퇴근 경로를 등록해 한 번에 안내를 시작하고, 요일과 시각을 정해 알림을 받을 수 있습니다.
- **빠른 환승**: 환승 통로와 가까운 칸·문 위치를 알려 줍니다.
- **이어서 안내**: 안내 중에 앱이 꺼져도 3시간 안에 다시 열면 타고 있던 열차부터 이어서 안내합니다.
- **다크 모드**: 기본은 다크이고, 설정에서 라이트나 시스템 설정으로 바꿀 수 있습니다.

## 지원 노선

1~9호선, 경의중앙선, 공항철도, 경춘선, 수인분당선, 신분당선, 우이신설선, 서해선, 경강선, 신림선, GTX-A (19개 노선, 565개 역)

- 1호선은 광명·서동탄 지선을, 6호선은 한 방향으로만 도는 응암순환 구간(역촌·불광·독바위·연신내·구산)을 포함합니다.
- GTX-A는 운정중앙–서울역, 수서–동탄 두 구간이며 서울역과 수서 사이는 아직 이어지지 않아 다른 노선으로 안내합니다.

다음은 빠져 있습니다.

- 김포골드라인, 인천 1·2호선, 의정부경전철, 에버라인: 서울시 실시간 API가 열차 위치를 주지 않아 추적할 수 없습니다.
- 경춘선 광운대 지선

## 실행 방법

필요한 것: Xcode 16 이상, iOS 17 이상

1. `Station.xcodeproj`를 Xcode로 엽니다.
2. `Station` 스킴과 시뮬레이터(또는 기기)를 고르고 실행합니다.
3. 실제 기기에 올릴 때는 `Station`과 `StationWidgets` 두 타깃 모두에 개발 팀을 지정합니다. 번들 ID는 `io.github.superrookiee.Station`(위젯은 `.Widgets`)이며, 다른 계정으로 빌드한다면 자신의 것으로 바꿔야 합니다.

### 실시간 데이터 인증키

인증키 없이도 공개 샘플 키로 동작하지만, 노선당 열차가 5대까지만 보입니다. 전체 열차를 보려면 다음과 같이 합니다.

1. [서울 열린데이터광장](https://data.seoul.go.kr/)에서 **실시간 지하철 인증키**를 발급받습니다.
2. 앱의 설정 → 데이터에 키를 넣고 "인증키 확인"을 누릅니다.

키는 기기의 키체인에만 저장됩니다. 저장소에 키를 넣지 마세요.

직접 빌드한다면 키를 빌드에 넣어 둘 수도 있습니다. `Config/Secrets.xcconfig` 파일을 만들고 `SEOUL_API_KEY = 발급받은_키` 한 줄을 적으면, 앱 설정을 비워 둬도 그 키를 씁니다. 이 파일은 `.gitignore`에 들어 있어 저장소에 올라가지 않습니다. 키가 앱 안에 그대로 들어가므로, 이렇게 빌드한 앱은 남에게 배포하지 마세요.

## 알아 둘 점

- **앱이 화면에 떠 있을 때만 실제 위치를 확인합니다.** 앱을 내려 두거나 화면이 꺼지면 예상 시각 기준의 알림만 울리고, 잠금 화면 표시도 예상 시각까지 남은 시간만 줄어듭니다. 내려 둔 상태에서 실제 위치를 반영하려면 푸시를 보내는 서버가 필요하며, 아직 없습니다.
- **인증키는 암호화 없이 전송됩니다.** 서울시 실시간 지하철 서버가 HTTPS를 지원하지 않기 때문입니다. HTTP 예외는 그 서버(`swopenapi.seoul.go.kr`) 하나로 한정했습니다.
- **도착 예상 시각은 어림값입니다.** 역 사이 운행 시간에 정차 시간 30초를 더해 계산합니다. 운행 시간은 서울교통공사 구간(1호선 서울역–청량리, 2·5·6호선 전 구간, 3호선 지축–오금, 4호선 불암산–남태령, 7호선 장암–온수, 8호선 암사역사공원–모란)은 공사 자료를, 1·4호선의 나머지 구간과 경의중앙선·경춘선·수인분당선·서해선은 코레일 시각표에서 계산한 값을 씁니다. 코레일 급행은 급행 계통별 시각으로 따로 계산합니다. 그 밖의 구간(9호선, 공항철도, 신분당선, 3호선 일산선 등)은 노선별 평균값입니다. 환승은 한 번에 7분으로 잡습니다.
- **급행 정차역은 운영사 자료 기준입니다.** 1·4호선, 수인분당선, 경의중앙선, 경춘선의 급행은 한국철도공사 시각표(2026년 8·9월 개정)에서 열차 번호별 정차역을 뽑았고, 9호선 급행과 공항철도 직통열차는 운영사 누리집의 정차역 안내와 대조했습니다. 타는 역이나 내릴 역에 서지 않는 급행은 목록에서 빼고, 열차 번호로도 가릴 수 없을 때만 "정차 확인"으로 표시합니다. 실시간 자료에 급행 표시가 빠져 오는 급행도 번호로 가려냅니다. 시각표가 개정되면 자료를 다시 만들어야 합니다.
- **공휴일 목록은 2027년까지 들어 있습니다.** 평일과 휴일에 정차역이 다른 급행을 가리는 데 씁니다(`Station/Models/Holidays.swift`). 목록이 없는 해의 평일과, 나중에 정해지는 임시공휴일에는 맞지 않을 수 있어 해마다 더해야 합니다.
- **실시간 조회는 키 하나에 하루 1,000회까지입니다.** 열차를 따라가는 동안에는 10초마다(알림을 줄 역이 아직 멀면 15초마다) 확인하므로, 하루에 2시간 40분쯤 안내하면 한도가 찹니다. 열차를 고르지 않은 채 오래 켜 두면 간격을 2분까지 늘립니다. 서버가 알려 주는 것은 "어느 역에 진입·도착·출발"뿐이라, 화면에서 열차가 역 사이를 움직이는 모습은 지난 시간으로 어림해 그린 것입니다.
- **내리는 문 방향은 안내하지 않습니다.** 믿을 만한 공개 자료를 구하지 못했습니다.
- 위치 정보는 기기 안에서 가까운 역을 찾는 데만 쓰고, 저장하거나 전송하지 않습니다. 앱이 다루는 정보는 [개인정보 처리방침](PRIVACY.md)에 정리했습니다.

## 프로젝트 구성

```
Station/            앱
  App/              앱 상태(AppModel), 열차 추적(TripTracker)
  Models/           노선·역·경로 계산·빠른 환승 자료
  Services/         실시간 API, 알림, 위치, 음성, 키체인, 실시간 현황 제어
  Views/            홈·검색·안내·설정·출퇴근 화면
StationWidgets/     잠금 화면·다이내믹 아일랜드 화면 (위젯 확장)
Shared/             앱과 위젯 확장이 함께 쓰는 정의
StationTests/       단위 테스트 (급행 판별, 공휴일, 경로, 소요 시간, 확인 간격, 안내 복원)
Config/             Info.plist, 원본 자료와 생성 스크립트
```

`Station/Models`의 `LineCatalog.swift`, `StationCoordinates.swift`, `FastTransferData.swift`, `ExpressData.swift`, `SegmentTimeData.swift`는 스크립트가 만든 파일입니다. 직접 고치지 말고 원본을 고친 뒤 다시 만드세요.

```bash
python3 Config/gen_lines.py Config/lines.json Station/Models/LineCatalog.swift
python3 Config/gen_fast_transfer.py Config/fast_transfer.json Station/Models/FastTransferData.swift
python3 Config/gen_express.py Config/express.json Config/lines.json Station/Models/ExpressData.swift
python3 Config/gen_segment_times.py Config/segment_times.json Config/lines.json Station/Models/SegmentTimeData.swift
swift Config/gen_icon.swift Station/Assets.xcassets/AppIcon.appiconset
```

코레일 노선의 급행 정차역과 역 사이 운행 시간은 시각표에서 뽑습니다. 시각표가 개정되면 [코레일 열차운임/시간표](https://www.korail.com/ticket/reserve/train-timeTable)에서 광역전철 시각표(xlsx)를 받아 아래처럼 `Config/express.json`과 `Config/segment_times.json`을 고친 뒤 `gen_express.py`와 `gen_segment_times.py`를 다시 돌리세요. 세 번째 인자는 시각표 시행일입니다.

```bash
python3 -I Config/gen_express_korail.py Config/lines.json Config/express.json "2026.9.1." \
    1호선-평일=<파일> 1호선-휴일=<파일> 경의중앙-평일=<파일> 경의중앙-휴일=<파일> 수인분당=<파일> 안산과천=<파일>
```

```bash
python3 -I Config/gen_segment_times_korail.py Config/lines.json Config/segment_times.json "2026.9.1." \
    1호선-평일=<파일> 1호선-휴일=<파일> 경의중앙-평일=<파일> 경의중앙-휴일=<파일> 수인분당=<파일> 안산과천=<파일>
```

역 좌표를 다시 만드는 방법은 `Config/gen_coords.py` 맨 위의 설명에 있습니다.

### 테스트

Xcode에서 `Station` 스킴으로 테스트(⌘U)를 돌리거나, 아래처럼 실행합니다. 시뮬레이터 이름은 설치된 것으로 바꾸세요.

```bash
xcodebuild test -project Station.xcodeproj -scheme Station -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## 자료 출처

- 열차 운행 정보: 서울특별시 공공데이터 ([서울 열린데이터광장](https://data.seoul.go.kr/)) 실시간 지하철 위치 정보
- 빠른 환승 위치: 서울교통공사 「서울 도시철도 환승정보」 ([공공데이터포털](https://www.data.go.kr/data/15098252/fileData.do))
- 역 사이 운행 시간: 서울교통공사 「역간거리 및 소요시간」 ([서울 열린데이터광장](https://data.seoul.go.kr/dataList/OA-12034/F/1/datasetView.do), 2024년 8월 기준), 코레일 구간은 한국철도공사 광역전철 시각표에서 계산
- 역 좌표: © [OpenStreetMap](https://www.openstreetmap.org/copyright) contributors (ODbL)
- 급행 정차역과 급행 열차 번호: 한국철도공사 광역전철 시각표 (1·4호선, 수인분당선, 경의중앙선, 경춘선)
- 9호선 급행 정차역: [서울시메트로9호선 열차이용안내](https://www.metro9.co.kr/kor/sub01_04.do), 공항철도 직통열차: [공항철도 직통열차 소개](https://www.airportrailroad.com/train/express/introduce)
- 공휴일: 한국천문연구원 [달력자료(월력요항)](https://astro.kasi.re.kr/kor/life/post/calendarData) 2027년
- 역 목록: 한국어 위키백과의 각 노선 문서 (CC BY-SA)

운행 정보는 실제 운행과 차이가 날 수 있습니다.

## 라이선스

코드는 [MIT 라이선스](LICENSE)를 따릅니다. 저장소에 함께 들어 있는 자료(역 좌표, 역 목록, 운행 시간, 빠른 환승 위치 등)는 위 출처 각각의 이용 조건을 따릅니다.
