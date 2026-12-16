package com.mini.teslacamviewer.data

import android.net.Uri
import java.time.LocalDateTime

enum class Camera(val key: String, val label: String) {
    FRONT("front", "전방"),
    BACK("back", "후방"),
    LEFT_REPEATER("left_repeater", "좌측 리피터"),
    RIGHT_REPEATER("right_repeater", "우측 리피터"),
    LEFT_PILLAR("left_pillar", "좌측 필러"),
    RIGHT_PILLAR("right_pillar", "우측 필러");

    companion object {
        fun fromKey(key: String): Camera? = entries.firstOrNull { it.key == key }
    }
}

data class ClipFile(
    val camera: Camera,
    val uri: Uri,
    val name: String,
    val sizeBytes: Long
)

/** 같은 시각에 촬영된 채널 묶음 (보통 1분 단위) */
data class ClipGroup(
    val startTime: LocalDateTime,
    val folderName: String,
    val clips: Map<Camera, ClipFile>,
    val event: EventInfo? = null
) {
    val id: String get() = "$folderName/${startTime}"
    val frontOrFirst: ClipFile? get() = clips[Camera.FRONT] ?: clips.values.firstOrNull()
}

data class EventInfo(
    val timestamp: String?,
    val reason: String?,
    val city: String?,
    val latitude: Double?,
    val longitude: Double?,
    val camera: String?
) {
    val badgeLabel: String
        get() = when {
            reason == null -> "이벤트"
            reason.contains("accident", true) -> "사고 감지"
            reason.contains("object_detection", true) -> "센트리 · 물체 감지"
            reason.contains("sentry", true) -> "센트리"
            reason.contains("honk", true) -> "경적 저장"
            reason.contains("user_interaction", true) -> "수동 저장"
            else -> reason
        }
}

enum class GridLayout(val label: String) {
    GRID_3X2("3×2 그리드"),
    GRID_2X2("2×2 그리드"),
    FRONT_FOCUS("전방 중심"),
    FRONT_BACK("전·후방")
}

enum class SpeedUnit(val label: String) {
    KMH("km/h"),
    MPH("mph")
}
