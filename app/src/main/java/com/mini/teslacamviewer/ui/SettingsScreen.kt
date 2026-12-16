package com.mini.teslacamviewer.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.mini.teslacamviewer.data.GridLayout
import com.mini.teslacamviewer.data.Settings
import com.mini.teslacamviewer.data.SpeedUnit

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    settings: Settings,
    onDarkThemeChanged: (Boolean) -> Unit,
    onBack: () -> Unit
) {
    var speedUnit by remember { mutableStateOf(settings.speedUnit) }
    var darkTheme by remember { mutableStateOf(settings.darkTheme) }
    var layout by remember { mutableStateOf(settings.defaultLayout) }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("설정") },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(
                            Icons.AutoMirrored.Filled.ArrowBack,
                            contentDescription = "뒤로"
                        )
                    }
                }
            )
        }
    ) { padding ->
        Column(
            Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(16.dp)
        ) {
            Text("속도 단위", style = MaterialTheme.typography.titleMedium)
            SpeedUnit.entries.forEach { unit ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable {
                            speedUnit = unit
                            settings.speedUnit = unit
                        }
                        .padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    RadioButton(
                        selected = speedUnit == unit,
                        onClick = {
                            speedUnit = unit
                            settings.speedUnit = unit
                        }
                    )
                    Text(unit.label)
                }
            }

            Spacer(Modifier.height(16.dp))
            HorizontalDivider()
            Spacer(Modifier.height(16.dp))

            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    "다크 테마",
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f)
                )
                Switch(
                    checked = darkTheme,
                    onCheckedChange = {
                        darkTheme = it
                        settings.darkTheme = it
                        onDarkThemeChanged(it)
                    }
                )
            }

            Spacer(Modifier.height(16.dp))
            HorizontalDivider()
            Spacer(Modifier.height(16.dp))

            Text("기본 그리드 레이아웃", style = MaterialTheme.typography.titleMedium)
            GridLayout.entries.forEach { item ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable {
                            layout = item
                            settings.defaultLayout = item
                        }
                        .padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    RadioButton(
                        selected = layout == item,
                        onClick = {
                            layout = item
                            settings.defaultLayout = item
                        }
                    )
                    Text(item.label)
                }
            }

            Spacer(Modifier.height(24.dp))
            Text(
                "TeslaCam Viewer 1.0\n테슬라 대시캠 영상을 기기에서 직접 재생합니다. " +
                    "SEI 텔레메트리는 최근 펌웨어 클립에서만 표시됩니다.",
                style = MaterialTheme.typography.bodySmall
            )
        }
    }
}
