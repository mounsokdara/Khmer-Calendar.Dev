package com.mounsokdara.khmercalendar

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

object LauncherName {
    fun apply(context: Context) {
        try {
            val pm = context.packageManager
            fun alias(name: String) = ComponentName(context.packageName, "com.mounsokdara.khmercalendar.$name")
            val wantEnglish = WidgetStore.lang(context) == "en"
            val isEnglish = pm.getComponentEnabledSetting(alias("LauncherEn")) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            if (wantEnglish == isEnglish) return
            val on = alias(if (wantEnglish) "LauncherEn" else "LauncherKm")
            val off = alias(if (wantEnglish) "LauncherKm" else "LauncherEn")
            pm.setComponentEnabledSetting(on, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            pm.setComponentEnabledSetting(off, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        } catch (_: Exception) {
        }
    }
}
