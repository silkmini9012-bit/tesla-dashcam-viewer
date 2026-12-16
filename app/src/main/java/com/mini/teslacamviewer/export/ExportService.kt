package com.mini.teslacamviewer.export

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import com.mini.teslacamviewer.R
import com.mini.teslacamviewer.data.Camera
import com.mini.teslacamviewer.data.GridLayout
import com.mini.teslacamviewer.data.SpeedUnit
import com.mini.teslacamviewer.sei.SeiParser
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.time.LocalDateTime

/**
 * 내보내기 포그라운드 서비스.
 * Intent extras:
 *  - mode: "MERGE" | "GRID"
 *  - uris: ArrayList<String> (MERGE: 같은 채널 클립들 / GRID: 채널 순서대로)
 *  - cameras: ArrayList<String> (GRID 전용, uris와 같은 순서의 Camera.key)
 *  - layout: GridLayout.name (GRID 전용)
 *  - startTime: ISO LocalDateTime 문자열 (GRID 오버레이용)
 *  - speedUnit: SpeedUnit.name
 *  - outputName: 저장 파일명
 */
class ExportService : Service() {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        startForegroundCompat(buildNotification(0, "내보내기 준비 중"))
        scope.launch {
            runExport(intent)
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun runExport(intent: Intent) {
        val mode = intent.getStringExtra(EXTRA_MODE) ?: ExportMode.GRID.name
        val uriStrings = intent.getStringArrayListExtra(EXTRA_URIS) ?: arrayListOf()
        val uris = uriStrings.map { Uri.parse(it) }
        val outputName = intent.getStringExtra(EXTRA_OUTPUT_NAME)
            ?: "teslacam-export.mp4"
        val outputUri = MediaStoreHelper.createVideoUri(this, outputName)
        if (outputUri == null || uris.isEmpty()) {
            ExportState.update(
                ExportProgress(error = "출력 파일을 만들 수 없습니다")
            )
            return
        }
        ExportState.update(ExportProgress(running = true, percent = 0, message = "시작"))
        try {
            val onProgress: (Int) -> Unit = { pct ->
                ExportState.update(
                    ExportProgress(running = true, percent = pct, message = "내보내는 중")
                )
                notifyProgress(pct)
            }
            if (mode == ExportMode.MERGE.name) {
                MergeExporter.merge(this, uris, outputUri, onProgress)
            } else {
                val cameraKeys = intent.getStringArrayListExtra(EXTRA_CAMERAS)
                    ?: arrayListOf()
                val channels = uris.mapIndexed { i, uri ->
                    val cam = cameraKeys.getOrNull(i)
                        ?.let { Camera.fromKey(it) } ?: Camera.FRONT
                    GridExporter.ChannelInput(cam, uri)
                }
                val layout = runCatching {
                    GridLayout.valueOf(
                        intent.getStringExtra(EXTRA_LAYOUT) ?: GridLayout.GRID_3X2.name
                    )
                }.getOrDefault(GridLayout.GRID_3X2)
                val startTime = runCatching {
                    LocalDateTime.parse(intent.getStringExtra(EXTRA_START_TIME))
                }.getOrDefault(LocalDateTime.now())
                val speedUnit = runCatching {
                    SpeedUnit.valueOf(
                        intent.getStringExtra(EXTRA_SPEED_UNIT) ?: SpeedUnit.KMH.name
                    )
                }.getOrDefault(SpeedUnit.KMH)
                // SEI는 전방(없으면 첫 채널) 기준
                val seiSource = channels.firstOrNull { it.camera == Camera.FRONT }
                    ?: channels.first()
                val seiFrames = SeiParser.extract(this, seiSource.uri)
                GridExporter.export(
                    this, channels, layout, startTime, seiFrames,
                    speedUnit, outputUri, onProgress
                )
            }
            MediaStoreHelper.markFinished(this, outputUri)
            ExportState.update(
                ExportProgress(
                    running = false, percent = 100,
                    message = "완료: Movies/TeslaCamViewer/$outputName",
                    finishedUri = outputUri
                )
            )
        } catch (e: Exception) {
            MediaStoreHelper.delete(this, outputUri)
            ExportState.update(
                ExportProgress(error = "내보내기 실패: ${e.message}")
            )
        }
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= 35) {
            // mediaProcessing 타입은 API 35부터 존재
            startForeground(
                NOTIFICATION_ID, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROCESSING
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun notifyProgress(percent: Int) {
        val nm = getSystemService(NotificationManager::class.java)
        nm?.notify(NOTIFICATION_ID, buildNotification(percent, "내보내는 중 $percent%"))
    }

    private fun buildNotification(percent: Int, text: String): Notification {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm != null && nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID, "영상 내보내기",
                    NotificationManager.IMPORTANCE_LOW
                )
            )
        }
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_launcher)
            .setContentTitle("TeslaCam Viewer")
            .setContentText(text)
            .setProgress(100, percent, percent == 0)
            .setOngoing(true)
            .build()
    }

    override fun onDestroy() {
        scope.cancel()
        super.onDestroy()
    }

    companion object {
        const val EXTRA_MODE = "mode"
        const val EXTRA_URIS = "uris"
        const val EXTRA_CAMERAS = "cameras"
        const val EXTRA_LAYOUT = "layout"
        const val EXTRA_START_TIME = "start_time"
        const val EXTRA_SPEED_UNIT = "speed_unit"
        const val EXTRA_OUTPUT_NAME = "output_name"
        private const val CHANNEL_ID = "export"
        private const val NOTIFICATION_ID = 1001

        fun start(context: Context, intent: Intent) {
            val svc = Intent(context, ExportService::class.java).apply {
                putExtras(intent)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(svc)
            } else {
                context.startService(svc)
            }
        }
    }
}
