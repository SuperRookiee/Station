package io.github.superrookiee.station.service

import io.github.superrookiee.station.model.Express
import io.github.superrookiee.station.model.SeoulTime
import io.github.superrookiee.station.model.SubwayLine
import io.github.superrookiee.station.model.Train
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.ConnectException
import java.net.HttpURLConnection
import java.net.NoRouteToHostException
import java.net.SocketTimeoutException
import java.net.URI
import java.net.URLEncoder
import java.net.UnknownHostException
import java.time.Duration
import java.time.Instant
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.format.DateTimeParseException
import java.util.Locale
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

interface TrainService {
    suspend fun trains(line: SubwayLine): List<Train>

    // 그 역으로 오는 그 노선 열차들의 도착 예정 시각
    suspend fun arrivals(station: String, line: SubwayLine): Arrivals = Arrivals(emptyMap(), unsupported = true)
}

// 한 역으로 오는 열차들의 도착 예정 시각. 서버가 남은 시간을 초로 알려 주는 노선에서만 채워진다.
data class Arrivals(
    // 열차 번호(`key`로 다듬은 것) → 역에 들어올 시각
    val due: Map<String, Instant>,
    // 이 노선은 남은 시간 없이 "몇 번째 전역"만 알려 준다. 다시 물어도 얻을 것이 없다.
    val unsupported: Boolean,
) {
    companion object {
        // 위치 정보와 도착 정보가 열차 번호 앞의 0을 다르게 적는 경우가 있어 떼고 견준다.
        fun key(trainNo: String): String = trainNo.trimStart('0').ifEmpty { trainNo }
    }
}

sealed class TrainServiceError(message: String) : Exception(message) {
    object InvalidKey : TrainServiceError("인증키가 올바르지 않습니다. 설정의 개인 API 키를 확인해 주세요.")
    object QuotaExceeded : TrainServiceError(
        "오늘 쓸 수 있는 실시간 조회 횟수(하루 ${String.format(Locale.KOREA, "%,d", SeoulTrainService.DAILY_QUOTA)}회)를 모두 썼습니다.",
    )
    object Offline : TrainServiceError("인터넷에 연결되어 있지 않습니다.")
    object Timeout : TrainServiceError("서버 응답이 늦어지고 있습니다. 곧 다시 시도합니다.")
    object Network : TrainServiceError("열차 정보를 받아오지 못했습니다. 곧 다시 시도합니다.")
    class Server(val code: String) : TrainServiceError("서울시 서버가 오류를 돌려주었습니다. ($code)")
    object BadResponse : TrainServiceError("서버 응답을 해석하지 못했습니다.")
}

// 서울 열린데이터광장 실시간 열차 위치 API.
class SeoulTrainService(val key: String) : TrainService {
    @Serializable
    private class Status(val code: String? = null, val message: String? = null)

    @Serializable
    private class Row(
        val statnNm: String,
        val trainNo: String,
        val updnLine: String,
        val trainSttus: String,
        val statnTnm: String? = null,
        val directAt: String? = null,
        val lstcarAt: String? = null,
        val recptnDt: String? = null,
    )

    @Serializable
    private class Response(
        val errorMessage: Status? = null,
        val realtimePositionList: List<Row>? = null,
        // 오류 응답은 최상위에 code와 message가 온다.
        val code: String? = null,
        val message: String? = null,
    )

    // 오류 응답에서 코드와 설명만 읽을 때 쓴다.
    @Serializable
    private class Envelope(val errorMessage: Status? = null, val code: String? = null, val message: String? = null)

    @Serializable
    private class ArrivalRow(
        val subwayId: String? = null,
        val btrainNo: String? = null,
        // 도착까지 남은 초. 주지 않는 노선은 "0"
        val barvlDt: String? = null,
        // 99면 아직 몇 정거장 떨어져 운행 중
        val arvlCd: String? = null,
        val recptnDt: String? = null,
    )

    @Serializable
    private class ArrivalResponse(val realtimeArrivalList: List<ArrivalRow>? = null)

    override suspend fun trains(line: SubwayLine): List<Train> {
        // sample 키는 0/5 범위만 허용된다.
        val data = fetch("realtimePosition", if (key == SAMPLE_KEY) 5 else 200, line.name)
        val decoded = decode<Response>(data) ?: throw TrainServiceError.BadResponse
        return trains(decoded, line)
    }

    override suspend fun arrivals(station: String, line: SubwayLine): Arrivals {
        // 시험용 키는 정해진 역만 답하므로 묻지 않는다.
        if (key == SAMPLE_KEY || subwayIds[line.name] == null) return Arrivals(emptyMap(), unsupported = true)
        val data = fetch("realtimeStationArrival", 30, SubwayLine.normalize(station))
        // 도착 정보는 없어도 안내가 되므로 다른 오류는 빈 값으로 넘기지만, 한도 초과는 알려야 한다.
        if (failure(data) is TrainServiceError.QuotaExceeded) throw TrainServiceError.QuotaExceeded
        return arrivals(data, line.name, Instant.now())
    }

    private suspend fun fetch(service: String, count: Int, name: String): String {
        if (!isWellFormed(key)) throw TrainServiceError.InvalidKey
        // 서울시 서버는 HTTPS를 받지 않는다. (앱의 네트워크 보안 설정에 이 호스트만 예외로 둠)
        val encoded = URLEncoder.encode(name, "UTF-8").replace("+", "%20")
        val url = URI("http://$HOST/api/subway/$key/json/$service/0/$count/$encoded").toURL()
        if (url.host != HOST) throw TrainServiceError.BadResponse

        return withContext(Dispatchers.IO) {
            var connection: HttpURLConnection? = null
            try {
                connection = (url.openConnection() as HttpURLConnection).apply {
                    // 인증키가 든 요청이 다른 서버로 넘어가지 않도록 리디렉션을 따라가지 않고, 응답을 디스크에 남기지 않는다.
                    instanceFollowRedirects = false
                    useCaches = false
                    connectTimeout = 10_000
                    readTimeout = 10_000
                }
                val status = connection.responseCode
                if (status == 429) throw TrainServiceError.QuotaExceeded
                val stream = (if (status >= 400) connection.errorStream else connection.inputStream) ?: throw TrainServiceError.BadResponse
                val body = ByteArrayOutputStream()
                stream.use { input ->
                    val buffer = ByteArray(16 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        body.write(buffer, 0, read)
                        if (body.size() > MAX_RESPONSE_BYTES) throw TrainServiceError.BadResponse
                    }
                }
                body.toString("UTF-8")
            } catch (error: TrainServiceError) {
                throw error
            } catch (error: CancellationException) {
                throw error
            } catch (error: IOException) {
                // 원래 오류 설명에는 인증키가 든 주소가 섞일 수 있어 그대로 내보내지 않는다.
                throw when (error) {
                    is UnknownHostException, is ConnectException, is NoRouteToHostException -> TrainServiceError.Offline
                    is SocketTimeoutException -> TrainServiceError.Timeout
                    else -> TrainServiceError.Network
                }
            } finally {
                connection?.disconnect()
            }
        }
    }

    companion object {
        const val SAMPLE_KEY = "sample"

        // 인증키 하나로 하루에 부를 수 있는 횟수. 위치 조회와 도착 조회를 합쳐 센다.
        const val DAILY_QUOTA = 1_000

        private const val HOST = "swopenapi.seoul.go.kr"
        private const val MAX_RESPONSE_BYTES = 1_000_000

        private val json = Json { ignoreUnknownKeys = true }

        private inline fun <reified T> decode(data: String): T? = try {
            json.decodeFromString<T>(data)
        } catch (_: Exception) {
            null
        }

        // 도착 정보에서 노선을 가리는 번호
        private val subwayIds = mapOf(
            "1호선" to "1001", "2호선" to "1002", "3호선" to "1003", "4호선" to "1004", "5호선" to "1005",
            "6호선" to "1006", "7호선" to "1007", "8호선" to "1008", "9호선" to "1009",
            "GTX-A" to "1032", "경의중앙선" to "1063", "공항철도" to "1065", "경춘선" to "1067",
            "수인분당선" to "1075", "신분당선" to "1077", "경강선" to "1081", "우이신설선" to "1092",
            "서해선" to "1093", "신림선" to "1094",
        )

        private val dateFormat = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss", Locale.ROOT)

        // 서버가 적어 보내는 서울 시각 ("2026-12-25 14:25:00")
        private fun parseDate(text: String?): Instant? = try {
            text?.let { LocalDateTime.parse(it, dateFormat).atZone(SeoulTime.zone).toInstant() }
        } catch (_: DateTimeParseException) {
            null
        }

        // 인증키는 영문·숫자로만 이루어진다. 다른 글자가 섞이면 주소가 바뀔 수 있으므로 보내지 않는다.
        fun isWellFormed(key: String): Boolean =
            key.isNotEmpty() && key.length <= 64 && key.all { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' }

        // 서버가 돌려준 코드와 설명으로 오류의 종류를 가린다.
        // 하루 한도를 넘으면 ERROR-337이 온다. 코드가 달라져도 알아볼 수 있게 설명의 낱말도 함께 본다.
        fun failure(code: String?, message: String?): TrainServiceError {
            if (code == "INFO-100") return TrainServiceError.InvalidKey
            val text = message ?: ""
            val overLimit = text.contains("트래픽") || (text.contains("초과") && (text.contains("호출") || text.contains("건수")))
            if (code == "ERROR-337" || overLimit) return TrainServiceError.QuotaExceeded
            return TrainServiceError.Server((code ?: "알 수 없음").take(20))
        }

        // 응답이 오류를 알리는 것이면 그 오류. 정상 응답이거나 "자료 없음"이면 null.
        fun failure(data: String): TrainServiceError? {
            val envelope = decode<Envelope>(data) ?: return null
            val code = envelope.errorMessage?.code ?: envelope.code ?: return null
            if (code == "INFO-000" || code == "INFO-200") return null
            return failure(code, envelope.errorMessage?.message ?: envelope.message)
        }

        // 도착 정보 응답에서 그 노선 열차의 도착 시각을 뽑는다. 응답이 비었거나 해석할 수 없으면 빈 값.
        fun arrivals(data: String, lineName: String, now: Instant): Arrivals {
            val id = subwayIds[lineName] ?: return Arrivals(emptyMap(), unsupported = true)
            val rows = (decode<ArrivalResponse>(data)?.realtimeArrivalList ?: emptyList()).filter { it.subwayId == id }
            val due = HashMap<String, Instant>()
            for (row in rows) {
                val number = row.btrainNo?.takeIf { it.isNotEmpty() } ?: continue
                val seconds = row.barvlDt?.toDoubleOrNull()?.takeIf { it > 0 && it < 3600 } ?: continue
                // 남은 시간은 서버가 받은 시각 기준이다. 서버 시계가 조금 어긋나 있기도 해서 지난 시간은 범위를 두고 뺀다.
                val age = parseDate(row.recptnDt)?.let { (Duration.between(it, now).toMillis() / 1000.0).coerceIn(0.0, 90.0) } ?: 0.0
                due[Arrivals.key(number.take(12))] = now.plusMillis(((seconds - age).coerceAtLeast(0.0) * 1000).toLong())
            }
            // 아직 몇 정거장 떨어진 열차가 있는데도 남은 시간이 하나도 없으면, 시간을 주지 않는 노선이다.
            return Arrivals(due, unsupported = due.isEmpty() && rows.any { it.arvlCd == "99" })
        }

        private fun trains(decoded: Response, line: SubwayLine): List<Train> {
            val code = decoded.errorMessage?.code ?: decoded.code
            if (code == "INFO-200") return emptyList()   // 해당하는 데이터 없음 (운행 종료 등)
            val rows = decoded.realtimePositionList ?: throw failure(code, decoded.errorMessage?.message ?: decoded.message)

            return rows.mapNotNull { row ->
                val updn = row.updnLine.toIntOrNull() ?: return@mapNotNull null
                val terminus = (row.statnTnm ?: "").replace("종착", "").take(20)
                // 지선 등 내장 역 목록에 없는 역의 열차는 건너뛴다.
                val index = (
                    if (line.oneWay) line.position(row.statnNm, terminus, outbound = updn == line.increasingCode)
                    else line.indexOf(row.statnNm)
                    ) ?: return@mapNotNull null
                val status = when (row.trainSttus) {
                    "1" -> Train.Status.ARRIVED
                    "2" -> Train.Status.DEPARTED
                    else -> Train.Status.APPROACHING   // 0: 진입, 3: 전역 출발
                }
                // 방향은 행선지가 현재 역의 어느 쪽인지로 정하고, 알 수 없을 때만 상·하행 코드를 쓴다.
                var increasing = line.oneWay || updn == line.increasingCode
                if (!line.isLoop && !line.oneWay) {
                    val t = line.indexOf(terminus)
                    if (t != null && t != index) increasing = t > index
                }
                Train(
                    id = row.trainNo.take(12),
                    stationIndex = index,
                    status = status,
                    increasing = increasing,
                    terminus = terminus,
                    // 급행 표시가 빠져 오는 급행이 있어, 시각표의 급행 번호도 함께 본다.
                    isExpress = row.directAt == "1" || row.directAt == "7" || Express.isTimetabled(row.trainNo, line.name),
                    isLimited = row.directAt == "7",
                    isLast = row.lstcarAt == "1",
                    receivedAt = parseDate(row.recptnDt),
                )
            }
        }
    }
}

// 어느 인증키를 쓰는지: 설정에 넣은 개인 키가 먼저고, 없으면 빌드에 넣은 키, 그것도 없으면 공개 샘플 키.
class KeyChoice(private val personal: String, private val builtIn: String?) {
    private val trimmed: String get() = personal.trim()

    // 개인 키를 넣어 두었는지
    val hasOwnKey: Boolean get() = trimmed.isNotEmpty()

    // 넣은 키에 영문·숫자가 아닌 글자가 섞여 있는지
    val keyLooksWrong: Boolean get() = hasOwnKey && !SeoulTrainService.isWellFormed(trimmed)
    val usesBuiltInKey: Boolean get() = !hasOwnKey && builtIn != null

    // 쓸 키가 없어 공개 샘플 키로 받는 중인지 (노선당 5대 제한)
    val usesSampleKey: Boolean get() = !hasOwnKey && builtIn == null

    // 개인 키, 빌드에 넣은 키, 공개 샘플 키 순으로 쓴다.
    val effectiveKey: String get() = if (hasOwnKey) trimmed else builtIn ?: SeoulTrainService.SAMPLE_KEY

    companion object {
        // 빌드할 때 넣은 키. 넣지 않았거나 형식이 맞지 않으면 null.
        fun builtIn(raw: String?): String? = raw?.trim()?.takeIf { it.isNotEmpty() && SeoulTrainService.isWellFormed(it) }
    }
}
