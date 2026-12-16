package com.mini.teslacamviewer.ui

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.FileDownload
import androidx.compose.material.icons.filled.Map
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import com.mini.teslacamviewer.data.Camera
import com.mini.teslacamviewer.data.ClipGroup
import com.mini.teslacamviewer.data.ClipScanner
import com.mini.teslacamviewer.data.GridLayout
import com.mini.teslacamviewer.data.Settings
import com.mini.teslacamviewer.data.SpeedUnit
import com.mini.teslacamviewer.export.ExportMode
import com.mini.teslacamviewer.export.ExportService
import com.mini.teslacamviewer.export.ExportState
import com.mini.teslacamviewer.sei.SeiFrame
import com.mini.teslacamviewer.sei.SeiParser
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.time.Duration

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlayerScreen(
    group: ClipGroup,
    allGroups: List<ClipGroup>,
    settings: Settings,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    var layout by remember { mutableStateOf(settings.defaultLayout) }
    var focusedCamera by remember { mutableStateOf<Camera?>(null) }
    var isPlaying by remember { mutableStateOf(true) }
    var speed by remember { mutableFloatStateOf(1f) }
    var positionMs by remember { mutableLongStateOf(0L) }
    var durationMs by remember { mutableLongStateOf(0L) }
    var scrubbing by remember { mutableStateOf(false) }
    var scrubValue by remember { mutableFloatStateOf(0f) }
    var showMap by remember { mutableStateOf(false) }
    var showExportDialog by remember { mutableStateOf(false) }
    var seiFrames by remember { mutableStateOf<List<SeiFrame>>(emptyList()) }

    // 채널별 플레이어
    val players = remember(group.id) {
        group.clips.mapValues { (_, clip) ->
            ExoPlayer.Builder(context).build().apply {
                setMediaItem(MediaItem.fromUri(clip.uri))
                repeatMode = Player.REPEAT_MODE_OFF
                volume = 0f
                prepare()
                playWhenReady = true
            }
        }
    }
    DisposableEffect(group.id) {
        onDispose { players.values.forEach { it.release() } }
    }
    val masterCamera = if (players.containsKey(Camera.FRONT)) {
        Camera.FRONT
    } else {
        players.keys.first()
    }
    val master = players[masterCamera]!!

    // SEI 추출 (전방 기준)
    LaunchedEffect(group.id) {
        val source = group.clips[Camera.FRONT] ?: group.frontOrFirst
        if (source != null) {
            seiFrames = withContext(Dispatchers.IO) {
                SeiParser.extract(context, source.uri)
            }
        }
    }

    // 위치 추적 + 동기화
    LaunchedEffect(group.id) {
        while (true) {
            delay(200)
            if (!scrubbing) {
                positionMs = master.currentPosition.coerceAtLeast(0)
            }
            val dur = master.duration
            if (dur > 0) durationMs = dur
            if (master.playbackState == Player.STATE_ENDED && isPlaying) {
                isPlaying = false
                players.values.forEach { it.playWhenReady = false }
            }
            // 드리프트 보정
            val masterPos = master.currentPosition
            players.forEach { (cam, player) ->
                if (cam != masterCamera &&
                    player.playbackState == Player.STATE_READY &&
                    kotlin.math.abs(player.currentPosition - masterPos) > 400
                ) {
                    player.seekTo(masterPos)
                }
            }
        }
    }

    fun setPlaying(play: Boolean) {
        isPlaying = play
        players.values.forEach { it.playWhenReady = play }
    }

    fun seekAll(ms: Long) {
        players.values.forEach { it.seekTo(ms) }
        positionMs = ms
    }

    BackHandler(enabled = focusedCamera != null) { focusedCamera = null }

    val currentSei = SeiParser.frameAt(seiFrames, positionMs)
    val gpsPoints = remember(seiFrames) {
        seiFrames.filter { it.hasGps }
            .map { it.latitude to it.longitude }
            .distinct()
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(group.startTime.format(ClipScanner.FULL_FORMAT))
                },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = "뒤로"
                        )
                    }
                },
                actions = {
                    if (gpsPoints.isNotEmpty()) {
                        IconButton(onClick = { showMap = !showMap }) {
                            Icon(Icons.Filled.Map, contentDescription = "지도")
                        }
                    }
                    IconButton(onClick = { showExportDialog = true }) {
                        Icon(Icons.Filled.FileDownload, contentDescription = "내보내기")
                    }
                }
            )
        }
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            // 영상 영역
            Box(
                Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .background(Color.Black)
            ) {
                val focused = focusedCamera
                if (focused != null && players.containsKey(focused)) {
                    ChannelView(
                        player = players[focused]!!,
                        label = focused.label,
                        modifier = Modifier.fillMaxSize(),
                        onClick = { focusedCamera = null }
                    )
                } else {
                    GridArea(
                        players = players,
                        layout = layout,
                        onChannelClick = { focusedCamera = it }
                    )
                }
                // SEI 오버레이
                if (currentSei != null) {
                    SeiOverlay(
                        sei = currentSei,
                        speedUnit = settings.speedUnit,
                        modifier = Modifier
                            .align(Alignment.BottomStart)
                            .padding(10.dp)
                    )
                }
            }

            if (showMap && gpsPoints.isNotEmpty()) {
                RouteMap(
                    points = gpsPoints,
                    current = currentSei?.takeIf { it.hasGps }
                        ?.let { it.latitude to it.longitude },
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(220.dp)
                )
            }

            // 컨트롤
            Column(Modifier.padding(horizontal = 12.dp, vertical = 6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(formatMs(positionMs), style = MaterialTheme.typography.bodySmall)
                    Slider(
                        value = if (scrubbing) {
                            scrubValue
                        } else if (durationMs > 0) {
                            positionMs.toFloat() / durationMs
                        } else 0f,
                        onValueChange = {
                            scrubbing = true
                            scrubValue = it
                        },
                        onValueChangeFinished = {
                            scrubbing = false
                            if (durationMs > 0) {
                                seekAll((scrubValue * durationMs).toLong())
                            }
                        },
                        modifier = Modifier.weight(1f)
                    )
                    Text(formatMs(durationMs), style = MaterialTheme.typography.bodySmall)
                }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    IconButton(
                        onClick = {
                            if (!isPlaying &&
                                master.playbackState == Player.STATE_ENDED
                            ) {
                                seekAll(0)
                            }
                            setPlaying(!isPlaying)
                        }
                    ) {
                        Icon(
                            if (isPlaying) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                            contentDescription = if (isPlaying) "일시정지" else "재생",
                            modifier = Modifier.size(32.dp)
                        )
                    }
                    listOf(0.5f, 1f, 2f, 4f).forEach { s ->
                        FilterChip(
                            selected = speed == s,
                            onClick = {
                                speed = s
                                players.values.forEach { it.setPlaybackSpeed(s) }
                            },
                            label = { Text("${s}x") }
                        )
                    }
                }
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.padding(top = 4.dp)
                ) {
                    GridLayout.entries.forEach { item ->
                        FilterChip(
                            selected = layout == item,
                            onClick = { layout = item },
                            label = { Text(item.label) }
                        )
                    }
                }
                group.event?.let { event ->
                    Text(
                        buildString {
                            append(event.badgeLabel)
                            event.city?.let { append(" · $it") }
                            event.timestamp?.let { append(" · $it") }
                        },
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.padding(top = 6.dp)
                    )
                }
            }
        }
    }

    if (showExportDialog) {
        ExportDialog(
            group = group,
            allGroups = allGroups,
            layout = layout,
            settings = settings,
            onDismiss = { showExportDialog = false }
        )
    }
    ExportProgressDialog()
}

@Composable
private fun GridArea(
    players: Map<Camera, ExoPlayer>,
    layout: GridLayout,
    onChannelClick: (Camera) -> Unit
) {
    @Composable
    fun cell(camera: Camera, modifier: Modifier) {
        val player = players[camera]
        Box(modifier.background(Color(0xFF222228))) {
            if (player != null) {
                ChannelView(
                    player = player,
                    label = camera.label,
                    modifier = Modifier.fillMaxSize(),
                    onClick = { onChannelClick(camera) }
                )
            } else {
                Text(
                    camera.label,
                    color = Color.Gray,
                    modifier = Modifier.align(Alignment.Center)
                )
            }
        }
    }

    when (layout) {
        GridLayout.GRID_3X2 -> Column(Modifier.fillMaxSize()) {
            Row(Modifier.weight(1f)) {
                cell(Camera.LEFT_PILLAR, Modifier.weight(1f).fillMaxSize())
                cell(Camera.FRONT, Modifier.weight(1f).fillMaxSize())
                cell(Camera.RIGHT_PILLAR, Modifier.weight(1f).fillMaxSize())
            }
            Row(Modifier.weight(1f)) {
                cell(Camera.LEFT_REPEATER, Modifier.weight(1f).fillMaxSize())
                cell(Camera.BACK, Modifier.weight(1f).fillMaxSize())
                cell(Camera.RIGHT_REPEATER, Modifier.weight(1f).fillMaxSize())
            }
        }
        GridLayout.GRID_2X2 -> Column(Modifier.fillMaxSize()) {
            Row(Modifier.weight(1f)) {
                cell(Camera.FRONT, Modifier.weight(1f).fillMaxSize())
                cell(Camera.BACK, Modifier.weight(1f).fillMaxSize())
            }
            Row(Modifier.weight(1f)) {
                cell(Camera.LEFT_REPEATER, Modifier.weight(1f).fillMaxSize())
                cell(Camera.RIGHT_REPEATER, Modifier.weight(1f).fillMaxSize())
            }
        }
        GridLayout.FRONT_FOCUS -> Column(Modifier.fillMaxSize()) {
            cell(Camera.FRONT, Modifier.weight(2.2f).fillMaxWidth())
            Row(Modifier.weight(1f)) {
                cell(Camera.LEFT_REPEATER, Modifier.weight(1f).fillMaxSize())
                cell(Camera.BACK, Modifier.weight(1f).fillMaxSize())
                cell(Camera.RIGHT_REPEATER, Modifier.weight(1f).fillMaxSize())
            }
        }
        GridLayout.FRONT_BACK -> Row(Modifier.fillMaxSize()) {
            cell(Camera.FRONT, Modifier.weight(1f).fillMaxSize())
            cell(Camera.BACK, Modifier.weight(1f).fillMaxSize())
        }
    }
}

@Composable
private fun ChannelView(
    player: ExoPlayer,
    label: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Box(modifier.clickable { onClick() }) {
        AndroidView(
            factory = { ctx ->
                PlayerView(ctx).apply {
                    useController = false
                    resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                    setShutterBackgroundColor(android.graphics.Color.BLACK)
                }
            },
            update = { view ->
                if (view.player !== player) view.player = player
            },
            modifier = Modifier.fillMaxSize()
        )
        Text(
            label,
            color = Color.White,
            style = MaterialTheme.typography.labelSmall,
            modifier = Modifier
                .align(Alignment.TopStart)
                .padding(6.dp)
                .background(Color(0x88000000))
                .padding(horizontal = 6.dp, vertical = 2.dp)
        )
    }
}

@Composable
private fun SeiOverlay(sei: SeiFrame, speedUnit: SpeedUnit, modifier: Modifier = Modifier) {
    val speedValue = if (speedUnit == SpeedUnit.KMH) {
        sei.speedMps * 3.6f
    } else {
        sei.speedMps * 2.23694f
    }
    Column(
        modifier
            .background(Color(0xAA000000))
            .padding(horizontal = 10.dp, vertical = 6.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                "%.0f".format(speedValue),
                color = Color.White,
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold
            )
            Spacer(Modifier.width(4.dp))
            Text(speedUnit.label, color = Color.White)
            Spacer(Modifier.width(12.dp))
            Text(sei.gearLabel, color = Color.White, fontWeight = FontWeight.Bold)
            Spacer(Modifier.width(8.dp))
            Text(
                sei.autopilotLabel,
                color = if (sei.autopilot != 0) Color(0xFF4FC3F7) else Color.Gray
            )
            if (sei.blinkerLeft) Text("  ◀", color = Color(0xFF8BC34A))
            if (sei.blinkerRight) Text("  ▶", color = Color(0xFF8BC34A))
            if (sei.brake) Text("  브레이크", color = Color(0xFFE82127))
        }
        if (sei.hasGps) {
            Text(
                "%.6f, %.6f · 방향 %.0f°".format(
                    sei.latitude, sei.longitude, sei.heading
                ),
                color = Color.LightGray,
                style = MaterialTheme.typography.bodySmall
            )
        }
    }
}

@Composable
private fun ExportDialog(
    group: ClipGroup,
    allGroups: List<ClipGroup>,
    layout: GridLayout,
    settings: Settings,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val stamp = group.startTime.format(
        java.time.format.DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss")
    )

    fun startGridExport() {
        val ordered = listOf(
            Camera.LEFT_PILLAR, Camera.FRONT, Camera.RIGHT_PILLAR,
            Camera.LEFT_REPEATER, Camera.BACK, Camera.RIGHT_REPEATER
        ).mapNotNull { cam -> group.clips[cam]?.let { cam to it } }
        val intent = Intent().apply {
            putExtra(ExportService.EXTRA_MODE, ExportMode.GRID.name)
            putStringArrayListExtra(
                ExportService.EXTRA_URIS,
                ArrayList(ordered.map { it.second.uri.toString() })
            )
            putStringArrayListExtra(
                ExportService.EXTRA_CAMERAS,
                ArrayList(ordered.map { it.first.key })
            )
            putExtra(ExportService.EXTRA_LAYOUT, layout.name)
            putExtra(ExportService.EXTRA_START_TIME, group.startTime.toString())
            putExtra(ExportService.EXTRA_SPEED_UNIT, settings.speedUnit.name)
            putExtra(ExportService.EXTRA_OUTPUT_NAME, "$stamp-grid.mp4")
        }
        ExportService.start(context, intent)
        onDismiss()
    }

    fun startMergeExport(camera: Camera) {
        // 같은 폴더에서 현재 그룹부터 연속된 그룹 수집 (간격 2분 이내)
        val sameFolder = allGroups
            .filter { it.folderName == group.folderName }
            .sortedBy { it.startTime }
        val startIndex = sameFolder.indexOfFirst { it.id == group.id }
        val uris = ArrayList<String>()
        if (startIndex >= 0) {
            var prev = group.startTime
            for (i in startIndex until sameFolder.size) {
                val g = sameFolder[i]
                if (i > startIndex &&
                    Duration.between(prev, g.startTime).seconds > 120
                ) break
                g.clips[camera]?.let { uris.add(it.uri.toString()) }
                prev = g.startTime
            }
        }
        if (uris.isEmpty()) {
            group.clips[camera]?.let { uris.add(it.uri.toString()) }
        }
        val intent = Intent().apply {
            putExtra(ExportService.EXTRA_MODE, ExportMode.MERGE.name)
            putStringArrayListExtra(ExportService.EXTRA_URIS, uris)
            putExtra(
                ExportService.EXTRA_OUTPUT_NAME,
                "$stamp-${camera.key}-merged.mp4"
            )
        }
        ExportService.start(context, intent)
        onDismiss()
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("내보내기") },
        text = {
            Column {
                Text(
                    "그리드 합성: 현재 레이아웃(${layout.label})으로 " +
                        "타임스탬프·속도 오버레이 포함해 저장합니다.",
                    style = MaterialTheme.typography.bodySmall
                )
                Spacer(Modifier.height(8.dp))
                Button(
                    onClick = { startGridExport() },
                    modifier = Modifier.fillMaxWidth()
                ) { Text("그리드 합성 내보내기") }
                Spacer(Modifier.height(16.dp))
                Text(
                    "채널 병합: 이 시점부터 연속 클립을 재인코딩 없이 이어 붙입니다.",
                    style = MaterialTheme.typography.bodySmall
                )
                Spacer(Modifier.height(8.dp))
                group.clips.keys.sortedBy { it.ordinal }.forEach { camera ->
                    TextButton(
                        onClick = { startMergeExport(camera) },
                        modifier = Modifier.fillMaxWidth()
                    ) { Text("${camera.label} 채널 병합") }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text("닫기") }
        }
    )
}

@Composable
private fun ExportProgressDialog() {
    val progress by ExportState.progress.collectAsState()
    if (progress.running) {
        AlertDialog(
            onDismissRequest = { /* 완료까지 닫기 불가 */ },
            title = { Text("내보내는 중") },
            text = {
                Column {
                    LinearProgressIndicator(
                        progress = { progress.percent / 100f },
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(8.dp))
                    Text("${progress.percent}%")
                }
            },
            confirmButton = {}
        )
    } else if (progress.error != null) {
        AlertDialog(
            onDismissRequest = { ExportState.reset() },
            title = { Text("내보내기 실패") },
            text = { Text(progress.error!!) },
            confirmButton = {
                TextButton(onClick = { ExportState.reset() }) { Text("확인") }
            }
        )
    } else if (progress.finishedUri != null) {
        AlertDialog(
            onDismissRequest = { ExportState.reset() },
            title = { Text("내보내기 완료") },
            text = { Text(progress.message) },
            confirmButton = {
                TextButton(onClick = { ExportState.reset() }) { Text("확인") }
            }
        )
    }
}

private fun formatMs(ms: Long): String {
    val totalSec = (ms / 1000).coerceAtLeast(0)
    return "%d:%02d".format(totalSec / 60, totalSec % 60)
}
