package com.mini.teslacamviewer

import android.app.Application
import org.osmdroid.config.Configuration

class TeslaCamApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Configuration.getInstance().userAgentValue = packageName
    }
}
