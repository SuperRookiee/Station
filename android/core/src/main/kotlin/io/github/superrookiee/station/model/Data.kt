package io.github.superrookiee.station.model

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

// 앱에 넣어 둔 자료 파일(`resources/data`)을 읽는다.
// 이 파일들은 `Config/gen_android.py`가 만든다. 직접 고치지 말고 원본을 고친 뒤 다시 만든다.
internal object DataFiles {
    val json = Json { ignoreUnknownKeys = true }

    fun text(name: String): String =
        checkNotNull(DataFiles::class.java.getResourceAsStream("/data/$name")) { "자료 파일이 없습니다: $name" }
            .use { it.readBytes().toString(Charsets.UTF_8) }

    inline fun <reified T> read(name: String): T = json.decodeFromString(text(name))
}

object LineCatalog {
    // 운행 계통 하나의 역 순서. 같은 노선의 지선은 `line`이 같은 항목으로 따로 들어 있다.
    // `oneWay`인 계통은 첫 역에서 끝 역 쪽으로만 달리고, 같은 역이 두 번 나올 수 있다(6호선 응암순환).
    @Serializable
    data class Route(val line: String, val label: String, val isLoop: Boolean, val oneWay: Boolean, val stations: List<String>)

    val routes: List<Route> = DataFiles.read("lines.json")
}

object ExpressData {
    // 일부 열차만 서는 역에 대해, 시각표에서 그 역에 서는 열차 번호와 지나는 열차 번호
    @Serializable
    data class Partial(
        val weekdayStop: Set<String>,
        val weekdayPass: Set<String>,
        val holidayStop: Set<String>,
        val holidayPass: Set<String>,
    )

    @Serializable
    data class Pattern(
        val line: String,
        // 급행 또는 특급
        val kind: String,
        val name: String,
        // 이 계통의 열차가 모두 서는 역
        val stations: List<String>,
        // 일부 열차만 서는 역
        val partial: List<String>,
        // 이 계통에 속한 열차 번호(실시간 자료의 형식). 비어 있으면 번호로 가릴 수 없다.
        val trains: Set<String>,
        val partialTrains: Map<String, Partial>,
    )

    @Serializable
    private class File(val patterns: List<Pattern>, val noExpress: Set<String>)

    private val file: File = DataFiles.read("express.json")

    val patterns: List<Pattern> get() = file.patterns

    // 급행이 다니지 않는 것으로 확인한 노선
    val noExpress: Set<String> get() = file.noExpress
}

object FastTransferData {
    // 타고 온 노선, 환승역, 진행 방향의 다음 역, 갈아탈 노선, 갈아탈 방향의 다음 역, 내릴 칸-문
    data class Row(val line: String, val station: String, val toward: String, val to: String, val toToward: String, val door: String)

    val rows: List<Row> = DataFiles.read<List<List<String>>>("fast_transfer.json").map { Row(it[0], it[1], it[2], it[3], it[4], it[5]) }
}

object SegmentTimeData {
    @Serializable
    private class File(val seconds: Map<String, Int>, val express: Map<String, Int>)

    private val file: File = DataFiles.read("segment_times.json")

    // "노선|역|이웃 역" → 두 역 사이 운행 시간(초). 정차 시간은 들어 있지 않다.
    val seconds: Map<String, Int> get() = file.seconds

    // "노선|급행 계통|역|이웃 역" → 그 계통의 급행이 두 역 사이를 가는 시간(초).
    // 앞 역을 떠나거나 지난 때부터 다음 역을 떠나거나 지날 때까지라, 다음 역에 서는 계통이면 정차 시간이 들어 있다.
    val express: Map<String, Int> get() = file.express
}

object StationCoordinates {
    data class LatLon(val lat: Double, val lon: Double)

    // 역 이름 → 위도·경도. 좌표 원본: © OpenStreetMap contributors (ODbL)
    val all: Map<String, LatLon> = DataFiles.read<Map<String, List<Double>>>("coordinates.json").mapValues { LatLon(it.value[0], it.value[1]) }
}

// 노선도의 도식 좌표. 실제 위치가 아니라 읽기 좋게 놓은 자리다. 원본은 `Config/map_layout.json`.
object StationLayout {
    @Serializable
    private class File(val points: Map<String, List<Double>>, val bends: Map<String, List<List<Double>>>)

    private val file: File = DataFiles.read("layout.json")

    // 역 이름 → 노선도 위의 자리. 동쪽이 +x, 남쪽이 +y이고 2호선 원의 가운데가 원점이다.
    val points: Map<String, NetworkMap.Point> = file.points.mapValues { NetworkMap.Point(it.value[0], it.value[1]) }

    // "가|나" → 가에서 나로 가는 선이 꺾이는 점들. 여기에 없는 구간은 곧은 선이다.
    val bends: Map<String, List<NetworkMap.Point>> = file.bends.mapValues { bend -> bend.value.map { NetworkMap.Point(it[0], it[1]) } }
}
