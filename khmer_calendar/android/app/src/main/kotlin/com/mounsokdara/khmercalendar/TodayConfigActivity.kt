package com.mounsokdara.khmercalendar

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle

class TodayConfigActivity : MainActivity() {
    private fun widgetId(): Int =
        intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId()))
    }

    override fun getInitialRoute(): String = "/widget-config?id=${widgetId()}"
}
