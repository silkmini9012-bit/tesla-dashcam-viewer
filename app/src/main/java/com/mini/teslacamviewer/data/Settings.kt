package com.mini.teslacamviewer.data

import android.content.Context
import android.net.Uri

class Settings(context: Context) {
    private val prefs = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    var folderUri: Uri?
        get() = prefs.getString(KEY_FOLDER, null)?.let { Uri.parse(it) }
        set(value) {
            prefs.edit().putString(KEY_FOLDER, value?.toString()).apply()
        }

    var speedUnit: SpeedUnit
        get() = runCatching {
            SpeedUnit.valueOf(prefs.getString(KEY_SPEED_UNIT, SpeedUnit.KMH.name)!!)
        }.getOrDefault(SpeedUnit.KMH)
        set(value) {
            prefs.edit().putString(KEY_SPEED_UNIT, value.name).apply()
        }

    var darkTheme: Boolean
        get() = prefs.getBoolean(KEY_DARK, true)
        set(value) {
            prefs.edit().putBoolean(KEY_DARK, value).apply()
        }

    var defaultLayout: GridLayout
        get() = runCatching {
            GridLayout.valueOf(prefs.getString(KEY_LAYOUT, GridLayout.GRID_3X2.name)!!)
        }.getOrDefault(GridLayout.GRID_3X2)
        set(value) {
            prefs.edit().putString(KEY_LAYOUT, value.name).apply()
        }

    companion object {
        private const val KEY_FOLDER = "folder_uri"
        private const val KEY_SPEED_UNIT = "speed_unit"
        private const val KEY_DARK = "dark_theme"
        private const val KEY_LAYOUT = "default_layout"
    }
}
