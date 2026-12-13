package com.mounsokdara.khmercalendar

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

object DailyDigestNotify {
    fun schedule(context: Context) {
        if (!NotifyKit.dailyOn(context)) {
            cancel(context)
            return
        }
        NotifyKit.ensureChannels(context)
        NotifyKit.setExact(
            context,
            NotifyKit.nextMorning(),
            NotifyKit.broadcastPi(context, DailyNotifyReceiver::class.java, NotifyKit.DAILY_REQ),
        )
    }

    fun cancel(context: Context) {
        NotifyKit.cancelAlarm(
            context,
            NotifyKit.broadcastPi(context, DailyNotifyReceiver::class.java, NotifyKit.DAILY_REQ),
        )
        NotifyKit.cancelNote(context, NotifyKit.DAILY_ID)
    }
}

class DailyNotifyReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!NotifyKit.dailyOn(context)) {
            DailyDigestNotify.cancel(context)
        } else {
            // The notification itself comes from DayShots; this alarm refreshes the widgets.
            DailyDigestNotify.schedule(context)
        }
        TodayWidgetProvider.refreshAll(context)
        MonthWidgetProvider.refreshAll(context)
        WeatherWidgetProvider.refreshAll(context)
    }
}
