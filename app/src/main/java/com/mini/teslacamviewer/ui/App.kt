package com.mini.teslacamviewer.ui

import android.content.Intent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import com.mini.teslacamviewer.data.ClipGroup
import com.mini.teslacamviewer.data.ClipScanner
import com.mini.teslacamviewer.data.Settings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private val DarkColors = darkColorScheme(
    primary = Color(0xFFE82127),
    background = Color(0xFF101014),
    surface = Color(0xFF1B1B22),
    onBackground = Color(0xFFF2F2F5),
    onSurface = Color(0xFFF2F2F5)
)

private val LightColors = lightColorScheme(
    primary = Color(0xFFE82127)
)

sealed interface Screen {
    data object ClipList : Screen
    data class Player(val groupId: String) : Screen
    data object Settings : Screen
}

@Composable
fun AppRoot() {
    val context = LocalContext.current
    val settings = remember { Settings(context) }
    var darkTheme by remember { mutableStateOf(settings.darkTheme) }
    var screen by remember { mutableStateOf<Screen>(Screen.ClipList) }
    var groups by remember { mutableStateOf<List<ClipGroup>>(emptyList()) }
    var scanning by remember { mutableStateOf(false) }
    var folderName by remember { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()

    fun scan(uri: android.net.Uri) {
        scanning = true
        scope.launch {
            val result = withContext(Dispatchers.IO) {
                runCatching { ClipScanner.scan(context, uri) }.getOrDefault(emptyList())
            }
            groups = result
            scanning = false
        }
    }

    val folderPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocumentTree()
    ) { uri ->
        if (uri != null) {
            val flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
            runCatching {
                context.contentResolver.takePersistableUriPermission(uri, flags)
            }
            settings.folderUri = uri
            folderName = uri.lastPathSegment
            scan(uri)
        }
    }

    // 앱 시작 시 이전 폴더 자동 스캔
    LaunchedEffect(Unit) {
        settings.folderUri?.let { uri ->
            folderName = uri.lastPathSegment
            scan(uri)
        }
    }

    MaterialTheme(colorScheme = if (darkTheme) DarkColors else LightColors) {
        Surface(
            modifier = Modifier.fillMaxSize(),
            color = MaterialTheme.colorScheme.background
        ) {
            Box(Modifier.fillMaxSize()) {
                when (val s = screen) {
                    is Screen.ClipList -> ClipListScreen(
                        groups = groups,
                        scanning = scanning,
                        hasFolder = settings.folderUri != null,
                        folderName = folderName,
                        onPickFolder = { folderPicker.launch(null) },
                        onRefresh = { settings.folderUri?.let { scan(it) } },
                        onOpenSettings = { screen = Screen.Settings },
                        onOpenGroup = { group -> screen = Screen.Player(group.id) }
                    )
                    is Screen.Player -> {
                        val group = groups.firstOrNull { it.id == s.groupId }
                        if (group != null) {
                            PlayerScreen(
                                group = group,
                                allGroups = groups,
                                settings = settings,
                                onBack = { screen = Screen.ClipList }
                            )
                        } else {
                            LaunchedEffect(Unit) { screen = Screen.ClipList }
                        }
                    }
                    is Screen.Settings -> SettingsScreen(
                        settings = settings,
                        onDarkThemeChanged = { darkTheme = it },
                        onBack = { screen = Screen.ClipList }
                    )
                }
            }
        }
    }
}
