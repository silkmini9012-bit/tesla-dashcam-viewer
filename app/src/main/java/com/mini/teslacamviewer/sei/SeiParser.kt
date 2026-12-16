package com.mini.teslacamviewer.sei

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * 테슬라 대시캠 SEI 텔레메트리 파서.
 *
 * 포맷 근거: Tesla 공식 dashcam 저장소(github.com/teslamotors/dashcam)의
 * dashcam.proto `SeiMetadata` 메시지. H.264 SEI NAL(type 6)의
 * user_data_unregistered(payload type 5) 안에 0x42('B') 반복 + 0x69('i')
 * 마커 뒤에 protobuf 메시지가 들어 있다.
 *
 * 필드: 1 version(uint32), 2 gear_state(enum), 3 frame_seq_no(uint64),
 * 4 vehicle_speed_mps(float), 5 accelerator_pedal_position(float),
 * 6 steering_wheel_angle(float), 7 blinker_on_left(bool),
 * 8 blinker_on_right(bool), 9 brake_applied(bool),
 * 10 autopilot_state(enum), 11 latitude_deg(double),
 * 12 longitude_deg(double), 13 heading_deg(double),
 * 14~16 linear_acceleration_mps2_x/y/z(double)
 *
 * 주의: SEI는 비교적 최근 펌웨어(2025.44.25+, HW3+)에서만 기록된다.
 * 구형 클립에서는 빈 목록이 반환될 수 있다.
 */
data class SeiFrame(
    val timeUs: Long,
    val gear: Int = 0,
    val speedMps: Float = 0f,
    val accelerator: Float = 0f,
    val steeringAngle: Float = 0f,
    val blinkerLeft: Boolean = false,
    val blinkerRight: Boolean = false,
    val brake: Boolean = false,
    val autopilot: Int = 0,
    val latitude: Double = 0.0,
    val longitude: Double = 0.0,
    val heading: Double = 0.0
) {
    val gearLabel: String
        get() = when (gear) {
            0 -> "P"; 1 -> "D"; 2 -> "R"; 3 -> "N"; else -> "?"
        }
    val autopilotLabel: String
        get() = when (autopilot) {
            1 -> "FSD"; 2 -> "오토스티어"; 3 -> "TACC"; else -> "수동"
        }
    val hasGps: Boolean get() = latitude != 0.0 || longitude != 0.0
}

object SeiParser {

    /** 영상 파일에서 SEI 프레임 목록을 추출한다. 실패하면 빈 목록. */
    fun extract(context: Context, uri: Uri): List<SeiFrame> {
        val extractor = MediaExtractor()
        val result = ArrayList<SeiFrame>()
        try {
            extractor.setDataSource(context, uri, null)
            var videoTrack = -1
            for (i in 0 until extractor.trackCount) {
                val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("video/")) { videoTrack = i; break }
            }
            if (videoTrack < 0) return emptyList()
            extractor.selectTrack(videoTrack)

            val buffer = ByteBuffer.allocate(2 * 1024 * 1024)
            while (true) {
                val size = extractor.readSampleData(buffer, 0)
                if (size < 0) break
                val timeUs = extractor.sampleTime
                val sample = ByteArray(size)
                buffer.rewind()
                buffer.get(sample, 0, size)
                parseSample(sample)?.let { frame ->
                    result.add(frame.copy(timeUs = timeUs))
                }
                if (!extractor.advance()) break
            }
        } catch (e: Exception) {
            // SEI가 없거나 파일이 손상된 경우 조용히 빈 결과
            return result
        } finally {
            extractor.release()
        }
        return result
    }

    /** AVCC 형식 샘플(4바이트 길이 접두 NAL 나열)에서 SEI를 찾아 디코딩 */
    private fun parseSample(sample: ByteArray): SeiFrame? {
        var pos = 0
        while (pos + 4 <= sample.size) {
            val nalSize = ByteBuffer.wrap(sample, pos, 4)
                .order(ByteOrder.BIG_ENDIAN).int
            pos += 4
            if (nalSize <= 0 || pos + nalSize > sample.size) break
            val nalType = sample[pos].toInt() and 0x1F
            if (nalType == 6) { // SEI
                val nal = sample.copyOfRange(pos, pos + nalSize)
                decodeSeiNal(nal)?.let { return it }
            }
            pos += nalSize
        }
        return null
    }

    private fun decodeSeiNal(nal: ByteArray): SeiFrame? {
        // emulation prevention byte(0x03) 제거
        val rbsp = stripEmulationPrevention(nal)
        // 'B'(0x42) 반복 + 'i'(0x69) 마커 탐색
        var markerEnd = -1
        var i = 1
        while (i < rbsp.size) {
            if (rbsp[i] == 0x69.toByte()) {
                var j = i - 1
                var count = 0
                while (j >= 0 && rbsp[j] == 0x42.toByte()) { count++; j-- }
                if (count >= 3) { markerEnd = i + 1; break }
            }
            i++
        }
        if (markerEnd < 0 || markerEnd >= rbsp.size) return null
        // 마지막 바이트는 rbsp_trailing_bits(0x80)일 수 있어 제외하고 시도
        var end = rbsp.size
        if (end > markerEnd && rbsp[end - 1] == 0x80.toByte()) end--
        return decodeProtobuf(rbsp, markerEnd, end)
    }

    private fun stripEmulationPrevention(data: ByteArray): ByteArray {
        val out = ArrayList<Byte>(data.size)
        var zeros = 0
        for (b in data) {
            if (zeros >= 2 && b == 0x03.toByte()) {
                zeros = 0
                continue
            }
            out.add(b)
            zeros = if (b == 0.toByte()) zeros + 1 else 0
        }
        return ByteArray(out.size) { out[it] }
    }

    /** protobuf wire format 수동 디코딩 (SeiMetadata 전용) */
    private fun decodeProtobuf(data: ByteArray, start: Int, end: Int): SeiFrame? {
        var pos = start
        var gear = 0
        var speed = 0f
        var accel = 0f
        var steering = 0f
        var blinkL = false
        var blinkR = false
        var brake = false
        var autopilot = 0
        var lat = 0.0
        var lon = 0.0
        var heading = 0.0
        var sawAny = false

        fun readVarint(): Long? {
            var result = 0L
            var shift = 0
            while (pos < end) {
                val b = data[pos++].toInt() and 0xFF
                result = result or ((b and 0x7F).toLong() shl shift)
                if (b and 0x80 == 0) return result
                shift += 7
                if (shift > 63) return null
            }
            return null
        }

        while (pos < end) {
            val key = readVarint() ?: break
            val field = (key shr 3).toInt()
            val wire = (key and 0x7).toInt()
            when (wire) {
                0 -> { // varint
                    val v = readVarint() ?: return null
                    when (field) {
                        2 -> gear = v.toInt()
                        7 -> blinkL = v != 0L
                        8 -> blinkR = v != 0L
                        9 -> brake = v != 0L
                        10 -> autopilot = v.toInt()
                    }
                    sawAny = true
                }
                1 -> { // 64-bit (double)
                    if (pos + 8 > end) return null
                    val v = ByteBuffer.wrap(data, pos, 8)
                        .order(ByteOrder.LITTLE_ENDIAN).double
                    pos += 8
                    when (field) {
                        11 -> lat = v
                        12 -> lon = v
                        13 -> heading = v
                    }
                    sawAny = true
                }
                5 -> { // 32-bit (float)
                    if (pos + 4 > end) return null
                    val v = ByteBuffer.wrap(data, pos, 4)
                        .order(ByteOrder.LITTLE_ENDIAN).float
                    pos += 4
                    when (field) {
                        4 -> speed = v
                        5 -> accel = v
                        6 -> steering = v
                    }
                    sawAny = true
                }
                2 -> { // length-delimited: 건너뜀
                    val len = readVarint() ?: return null
                    pos += len.toInt()
                    if (pos > end) return null
                }
                else -> return null
            }
        }
        if (!sawAny) return null
        return SeiFrame(
            timeUs = 0, gear = gear, speedMps = speed, accelerator = accel,
            steeringAngle = steering, blinkerLeft = blinkL, blinkerRight = blinkR,
            brake = brake, autopilot = autopilot,
            latitude = lat, longitude = lon, heading = heading
        )
    }

    /** 재생 위치(ms)에 가장 가까운 SEI 프레임 */
    fun frameAt(frames: List<SeiFrame>, positionMs: Long): SeiFrame? {
        if (frames.isEmpty()) return null
        val targetUs = positionMs * 1000
        var lo = 0
        var hi = frames.size - 1
        var best = frames[0]
        while (lo <= hi) {
            val mid = (lo + hi) / 2
            val f = frames[mid]
            if (f.timeUs <= targetUs) {
                best = f
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        return best
    }
}
