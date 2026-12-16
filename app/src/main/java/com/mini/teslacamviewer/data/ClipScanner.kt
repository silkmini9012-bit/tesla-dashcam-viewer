package com.mini.teslacamviewer.data

import android.content.Context
import android.net.Uri
import androidx.documentfile.provider.DocumentFile
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

object ClipScanner {
    // 예: 2024-05-01_12-30-45-front.mp4
    private val CLIP_REGEX = Regex(
        """^(\d{4})-(\d{2})-(\d{2})_(\d{2})-(\d{2})-(\d{2})-(front|back|left_repeater|right_repeater|left_pillar|right_pillar)\.mp4$""",
        RegexOption.IGNORE_CASE
    )

    private const val MAX_DEPTH = 6

    /**
     * 선택한 폴더 아래를 재귀 탐색해 클립을 시각별로 그룹핑한다.
     * TeslaCam 폴더 자체를 골라도, 그 상위(USB 루트)를 골라도 동작한다.
     */
    fun scan(context: Context, treeUri: Uri): List<ClipGroup> {
        val root = DocumentFile.fromTreeUri(context, treeUri) ?: return emptyList()
        val groups = LinkedHashMap<String, MutableMap<Camera, ClipFile>>()
        val groupMeta = HashMap<String, Pair<LocalDateTime, String>>()
        val eventsByFolder = HashMap<String, EventInfo>()

        fun walk(dir: DocumentFile, depth: Int) {
            if (depth > MAX_DEPTH) return
            val children = runCatching { dir.listFiles() }.getOrDefault(emptyArray())
            // event.json 먼저 수집 (같은 폴더의 클립에 붙인다)
            for (child in children) {
                if (child.isFile && child.name.equals("event.json", ignoreCase = true)) {
                    parseEvent(context, child.uri)?.let { eventsByFolder[dir.uri.toString()] = it }
                }
            }
            for (child in children) {
                val name = child.name ?: continue
                if (child.isDirectory) {
                    walk(child, depth + 1)
                } else if (child.isFile) {
                    val m = CLIP_REGEX.matchEntire(name) ?: continue
                    val camera = Camera.fromKey(m.groupValues[7].lowercase()) ?: continue
                    val time = runCatching {
                        LocalDateTime.of(
                            m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt(),
                            m.groupValues[4].toInt(), m.groupValues[5].toInt(), m.groupValues[6].toInt()
                        )
                    }.getOrNull() ?: continue
                    val folderKey = dir.uri.toString()
                    val groupKey = "$folderKey|${m.groupValues[1]}-${m.groupValues[2]}-${m.groupValues[3]}_${m.groupValues[4]}-${m.groupValues[5]}-${m.groupValues[6]}"
                    groups.getOrPut(groupKey) { mutableMapOf() }[camera] =
                        ClipFile(camera, child.uri, name, child.length())
                    groupMeta[groupKey] = time to (dir.name ?: "")
                }
            }
        }
        walk(root, 0)

        return groups.map { (key, clips) ->
            val (time, folderName) = groupMeta[key]!!
            val folderKey = key.substringBefore('|')
            ClipGroup(
                startTime = time,
                folderName = folderName,
                clips = clips.toMap(),
                event = eventsByFolder[folderKey]
            )
        }.sortedByDescending { it.startTime }
    }

    private fun parseEvent(context: Context, uri: Uri): EventInfo? {
        return runCatching {
            val text = context.contentResolver.openInputStream(uri)
                ?.bufferedReader()?.use { it.readText() } ?: return null
            val json = JSONObject(text)
            EventInfo(
                timestamp = json.optString("timestamp").ifBlank { null },
                reason = json.optString("reason").ifBlank { null },
                city = json.optString("city").ifBlank { null },
                latitude = json.optString("est_lat").toDoubleOrNull(),
                longitude = json.optString("est_lon").toDoubleOrNull(),
                camera = json.optString("camera").ifBlank { null }
            )
        }.getOrNull()
    }

    val DATE_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")
    val TIME_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm:ss")
    val FULL_FORMAT: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss")
}
