package com.mounsokdara.khmercalendar

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle

/**
 * Shown by the launcher when a Today widget is added (and again from the widget's
 * "Reconfigure" option on Android 12+). Hosts the Flutter config screen at /widget-config.
 * The result stays CANCELED until the screen saves, so backing out adds nothing.
 */
class TodayConfigActivity : MainActivity() {
    private fun widgetId(): Int =
        intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId()))
    }

    override fun getInitialRoute(): String = "/widget-config?id=${widgetId()}"
}
