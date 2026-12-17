package com.kuaiwang

import android.app.Application

class KuaiwangApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        UiProcessReclaimer.install(this)
    }
}
