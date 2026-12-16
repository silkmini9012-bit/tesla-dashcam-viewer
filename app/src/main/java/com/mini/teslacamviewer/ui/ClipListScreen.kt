package com.mini.teslacamviewer.ui

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.FolderOpen
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.mini.teslacamviewer.data.ClipGroup
import com.mini.teslacamviewer.data.ClipScanner
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.concurrent.ConcurrentHashMap

private val thumbnailCache = ConcurrentHashMap<String, Bitmap>()

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun ClipListScreen(
    groups: List<ClipGroup>,
    scanning: Boolean,
    hasFolder: Boolean,
    folderName: String?,
    onPickFolder: () -> Unit,
    onRefresh: () -> Unit,
    onOpenSettings: () -> Unit,
    onOpenGroup: (ClipGroup) -> Unit
) {
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("TeslaCam Viewer") },
                actions = {
                    if (hasFolder) {
                        IconButton(onClick = onRefresh) {
                            Icon(Icons.Filled.Refresh, contentDescription = "새로고침")
                        }
                    }
                    IconButton(onClick = onPickFolder) {
                        Icon(Icons.Filled.FolderOpen, contentDescription = "폴더 선택")
                    }
                    IconButton(onClick = onOpenSettings) {
                        Icon(Icons.Filled.Settings, contentDescription = "설정")
                    }
                }
            )
        }
    ) { padding ->
        Box(
            Modifier
                .fillMaxSize()
                .padding(padding)
        ) {
            when {
                scanning -> {
                    Column(
                        Modifier.align(Alignment.Center),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        CircularProgressIndicator()
                        Spacer(Modifier.height(12.dp))
                        Text("클립 스캔 중…")
                    }
                }
                !hasFolder -> {
                    Column(
                        Modifier
                            .align(Alignment.Center)
                            .padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Icon(
                            Icons.Filled.Videocam, contentDescription = null,
                            modifier = Modifier.size(64.dp)
                        )
                        Spacer(Modifier.height(16.dp))
                        Text(
                            "테슬라 USB의 TeslaCam 폴더를 선택하세요",
                            style = MaterialTheme.typography.titleMedium
                        )
                        Spacer(Modifier.height(8.dp))
                        Text(
                            "RecentClips / SavedClips / SentryClips를 자동으로 찾습니다",
                            style = MaterialTheme.typography.bodyMedium
                        )
                        Spacer(Modifier.height(20.dp))
                        Button(onClick = onPickFolder) { Text("폴더 선택") }
                    }
                }
                groups.isEmpty() -> {
                    Column(
                        Modifier
                            .align(Alignment.Center)
                            .padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            "클립을 찾지 못했습니다",
                            style = MaterialTheme.typography.titleMedium
                        )
                        Spacer(Modifier.height(8.dp))
                        Text(
                            "선택한 폴더: ${folderName ?: "-"}",
                            style = MaterialTheme.typography.bodySmall
                        )
                        Spacer(Modifier.height(20.dp))
                        Button(onClick = onPickFolder) { Text("다른 폴더 선택") }
                    }
                }
                else -> {
                    val byDate = groups.groupBy {
                        it.startTime.format(ClipScanner.DATE_FORMAT)
                    }
                    LazyColumn(Modifier.fillMaxSize()) {
                        byDate.forEach { (date, dayGroups) ->
                            stickyHeader {
                                Text(
                                    date,
                                    style = MaterialTheme.typography.titleSmall,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .background(MaterialTheme.colorScheme.background)
                                        .padding(horizontal = 16.dp, vertical = 8.dp)
                                )
                            }
                            items(dayGroups, key = { it.id }) { group ->
                                ClipGroupRow(group) { onOpenGroup(group) }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ClipGroupRow(group: ClipGroup, onClick: () -> Unit) {
    Card(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 4.dp)
            .clickable { onClick() }
    ) {
        Row(
            Modifier.padding(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Thumbnail(group.frontOrFirst?.uri)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    group.startTime.format(ClipScanner.TIME_FORMAT),
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    "${group.folderName} · ${group.clips.size}채널",
                    style = MaterialTheme.typography.bodySmall
                )
                group.event?.let { event ->
                    Spacer(Modifier.height(4.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            event.badgeLabel,
                            style = MaterialTheme.typography.labelSmall,
                            color = Color.White,
                            modifier = Modifier
                                .clip(RoundedCornerShape(4.dp))
                                .background(Color(0xFFE82127))
                                .padding(horizontal = 6.dp, vertical = 2.dp)
                        )
                        event.city?.let {
                            Spacer(Modifier.width(6.dp))
                            Text(it, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Thumbnail(uri: Uri?) {
    val context = LocalContext.current
    var bitmap by remember(uri) {
        mutableStateOf(uri?.let { thumbnailCache[it.toString()] })
    }
    LaunchedEffect(uri) {
        if (uri != null && bitmap == null) {
            bitmap = withContext(Dispatchers.IO) {
                runCatching {
                    val retriever = MediaMetadataRetriever()
                    try {
                        retriever.setDataSource(context, uri)
                        retriever.getFrameAtTime(
                            500_000L,
                            MediaMetadataRetriever.OPTION_CLOSEST_SYNC
                        )?.also { thumbnailCache[uri.toString()] = it }
                    } finally {
                        retriever.release()
                    }
                }.getOrNull()
            }
        }
    }
    Box(
        Modifier
            .size(width = 112.dp, height = 63.dp)
            .clip(RoundedCornerShape(6.dp))
            .background(Color.DarkGray),
        contentAlignment = Alignment.Center
    ) {
        val bmp = bitmap
        if (bmp != null) {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
        } else {
            Icon(Icons.Filled.Videocam, contentDescription = null, tint = Color.Gray)
        }
    }
}
