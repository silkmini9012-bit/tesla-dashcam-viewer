package com.mini.teslacamviewer.export

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

enum class ExportMode { MERGE, GRID }

data class ExportProgress(
    val running: Boolean = false,
    val percent: Int = 0,
    val message: String = "",
    val finishedUri: Uri? = null,
    val error: String? = null
)

/** 서비스와 UI가 공유하는 내보내기 진행 상태 */
object ExportState {
    private val _progress = MutableStateFlow(ExportProgress())
    val progress: StateFlow<ExportProgress> = _progress

    fun update(p: ExportProgress) { _progress.value = p }
    fun reset() { _progress.value = ExportProgress() }
}

object MediaStoreHelper {
    /** Movies/TeslaCamViewer 아래에 파일을 만들고 Uri를 반환 (IS_PENDING 상태) */
    fun createVideoUri(context: Context, displayName: String): Uri? {
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, displayName)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(
                    MediaStore.Video.Media.RELATIVE_PATH,
                    Environment.DIRECTORY_MOVIES + "/TeslaCamViewer"
                )
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }
        return context.contentResolver.insert(
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values
        )
    }

    fun markFinished(context: Context, uri: Uri) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.IS_PENDING, 0)
            }
            runCatching { context.contentResolver.update(uri, values, null, null) }
        }
    }

    fun delete(context: Context, uri: Uri) {
        runCatching { context.contentResolver.delete(uri, null, null) }
    }
}
