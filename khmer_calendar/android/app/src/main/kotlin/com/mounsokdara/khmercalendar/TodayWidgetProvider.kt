package com.mounsokdara.khmercalendar

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone

class TodayWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) appWidgetManager.updateAppWidget(id, build(context, id))
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: android.os.Bundle?,
    ) {
        appWidgetManager.updateAppWidget(appWidgetId, build(context, appWidgetId))
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        for (id in appWidgetIds) TodayConfig.clear(context, id)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        if (action == "com.mounsokdara.khmercalendar.WIDGET_PINNED") {
            val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            val config = WidgetStore.prefs(context).getString(TodayConfig.pendingKey, null)
            if (id != AppWidgetManager.INVALID_APPWIDGET_ID && config != null) {
                TodayConfig.save(context, id, config)
                WidgetStore.prefs(context).edit().remove(TodayConfig.pendingKey).apply()
                refreshOne(context, id)
            }
            return
        }
        if (action == Intent.ACTION_DATE_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_BOOT_COMPLETED ||
            action == AppWidgetManager.ACTION_APPWIDGET_UPDATE
        ) {
            refreshAll(context)
        }
    }

    private class Sec(val views: RemoteViews, val cost: Int)

    companion object {
        const val PREFS = "khmer_home_widget"
        private val WEEKDAYS_KM = arrayOf("អាទិត្យ", "ចន្ទ", "អង្គារ", "ពុធ", "ព្រហស្បតិ៍", "សុក្រ", "សៅរ៍")
        private val WEEKDAYS_EN = arrayOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")

        fun refreshAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, TodayWidgetProvider::class.java))
            for (id in ids) mgr.updateAppWidget(id, build(context, id))
        }

        fun refreshOne(context: Context, id: Int) {
            AppWidgetManager.getInstance(context).updateAppWidget(id, build(context, id))
        }

        private fun build(context: Context, id: Int): RemoteViews {
            val cfg = TodayConfig.load(context, id)
            val look = cfg.getJSONObject("look")
            val en = WidgetStore.lang(context) == "en"
            val scale = when (look.optInt("size", 1)) {
                0 -> 0.85f
                2 -> 1.2f
                else -> 1f
            }
            val align = when (look.optString("align", "start")) {
                "center" -> Gravity.CENTER_HORIZONTAL
                "end" -> Gravity.END
                else -> Gravity.START
            }
            val pal = WidgetTheme.load(context)
            val views = RemoteViews(context.packageName, R.layout.khmer_today_widget)

            views.setInt(R.id.widget_bg, "setImageAlpha", look.optInt("opacity", 100).coerceIn(10, 100) * 255 / 100)
            WidgetTheme.tint(context, views, pal, R.id.widget_bg) { it.surface }

            val showTitle = look.optBoolean("title", true)
            if (showTitle) {
                views.setViewVisibility(R.id.widget_title, View.VISIBLE)
                views.setTextViewText(R.id.widget_title, WidgetStore.prefs(context).getString("title", null) ?: "ប្រតិទិនខ្មែរ")
                style(views, R.id.widget_title, 12f * scale)
                alignBox(views, R.id.widget_title_row, align)
                WidgetTheme.text(context, views, pal, R.id.widget_title) { it.onVariant }
            } else {
                views.setViewVisibility(R.id.widget_title, View.GONE)
            }

            views.removeAllViews(R.id.widget_content)
            var budget = heightBudget(context, id, showTitle, scale)
            var added = 0
            val next = upcoming(context, cfg.getJSONObject("countdown"), en)
            val skip = shownElsewhere(context, cfg, next)
            val order = cfg.getJSONArray("order")
            for (i in 0 until order.length()) {
                val name = order.getString(i)
                val section = cfg.optJSONObject(name) ?: continue
                if (!section.optBoolean("on", false)) continue
                val room = if (added == 0) Int.MAX_VALUE / 2 else budget
                val sec = when (name) {
                    "clock" -> clockSection(context, pal, section, scale, align)
                    "weather" -> weatherSection(context, pal, section, scale, align, en)
                    "date" -> dateSection(context, pal, section, scale, align, en)
                    "countdown" -> countdownSection(context, pal, next, scale, align, en)
                    "events" -> eventsSection(context, pal, section, scale, align, en, room, skip)
                    else -> null
                } ?: continue
                if (added > 0 && sec.cost > budget) continue
                views.addView(R.id.widget_content, sec.views)
                budget -= sec.cost
                added++
            }

            val tap = look.optString("tap", "today")
            views.setOnClickPendingIntent(R.id.widget_root, WidgetStore.launch(context, if (tap == "calendar" || tap == "events") tap else "today"))
            return views
        }

        private fun style(views: RemoteViews, id: Int, sp: Float) {
            views.setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_SP, sp)
        }

        private fun alignBox(views: RemoteViews, id: Int, gravity: Int) {
            views.setInt(id, "setGravity", gravity)
        }

        private fun heightBudget(context: Context, id: Int, showTitle: Boolean, scale: Float): Int {
            val h = AppWidgetManager.getInstance(context).getAppWidgetOptions(id)
                .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
            if (h <= 0) return Int.MAX_VALUE / 2
            return h - 28 - (if (showTitle) (18 * scale).toInt() else 0)
        }

        private fun todayFields(context: Context): (String) -> String {
            val p = WidgetStore.prefs(context)
            val iso = WidgetStore.todayIso()
            val day = WidgetStore.dayPayload(context, iso)
            val topFresh = p.getString("iso", "") == iso
            return { key ->
                val v = day?.optString(key, "") ?: ""
                if (v.isNotEmpty()) v else if (topFresh) (p.getString(key, "") ?: "") else ""
            }
        }

        private class Next(val kind: String, val date: String, val title: String)

        private val leadingWeekday = Regex("^(ថ្ងៃ(អាទិត្យ|ចន្ទ|អង្គារ|ពុធ|ព្រហស្បតិ៍|សុក្រ|សៅរ៍)|Sunday|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday),?\\s+")

        private fun withoutWeekday(text: String) = text.replaceFirst(leadingWeekday, "")

        private fun upcoming(context: Context, s: JSONObject, en: Boolean): List<Next> {
            if (!s.optBoolean("on", false)) return emptyList()
            val out = ArrayList<Next>()
            val today = WidgetStore.todayIso()
            if (s.optBoolean("holiday", true)) {
                try {
                    val list = JSONArray(WidgetStore.prefs(context).getString("public_hols", "[]"))
                    for (i in 0 until list.length()) {
                        val item = list.getJSONObject(i)
                        val date = item.optString("d")
                        if (date <= today) continue
                        out.add(Next("public", date, item.optString(if (en) "en" else "km")))
                        break
                    }
                } catch (_: Exception) {
                }
            }
            if (s.optBoolean("sil", true)) {
                val date = WidgetStore.silIsoList(context).filter { it > today }.minOrNull()
                if (date != null) out.add(Next("sil", date, if (en) "Sil day" else "ថ្ងៃសីល"))
            }
            return out
        }

        private fun shownElsewhere(context: Context, cfg: JSONObject, next: List<Next>): Set<String> {
            val out = HashSet<String>()
            val date = cfg.getJSONObject("date")
            if (date.optBoolean("on", false) && date.optBoolean("holiday", true)) {
                out.add(WidgetStore.todayIso() + "|" + todayFields(context)("holiday"))
            }
            for (n in next) out.add(if (n.kind == "sil") "${n.date}|sil" else "${n.date}|${n.title}")
            return out
        }

        private fun daysUntil(iso: String): Int {
            val parts = iso.split("-").mapNotNull { it.toIntOrNull() }
            if (parts.size != 3) return 0
            val utc = TimeZone.getTimeZone("UTC")
            val now = Calendar.getInstance()
            val from = Calendar.getInstance(utc).apply {
                clear()
                set(now.get(Calendar.YEAR), now.get(Calendar.MONTH), now.get(Calendar.DAY_OF_MONTH))
            }
            val to = Calendar.getInstance(utc).apply {
                clear()
                set(parts[0], parts[1] - 1, parts[2])
            }
            return ((to.timeInMillis - from.timeInMillis) / 86400000L).toInt()
        }

        private fun countdownSection(context: Context, pal: WidgetTheme.Palette, next: List<Next>, scale: Float, align: Int, en: Boolean): Sec? {
            if (next.isEmpty()) return null
            val v = RemoteViews(context.packageName, R.layout.today_sec_events)
            v.setViewVisibility(R.id.se_empty, View.GONE)
            alignBox(v, R.id.se_root, align)
            for (n in next) {
                val item = RemoteViews(context.packageName, R.layout.today_event_item)
                val days = daysUntil(n.date)
                item.setTextViewText(R.id.ei_title, n.title)
                item.setTextViewText(R.id.ei_time, if (en) "in $days d" else "${WidgetTheme.khmerNum(days)} ថ្ងៃទៀត")
                item.setTextViewTextSize(R.id.ei_title, TypedValue.COMPLEX_UNIT_SP, 12f * scale)
                item.setTextViewTextSize(R.id.ei_time, TypedValue.COMPLEX_UNIT_SP, 11f * scale)
                WidgetTheme.text(context, item, pal, R.id.ei_dot) { if (n.kind == "public") it.publicDay else it.onVariant }
                WidgetTheme.text(context, item, pal, R.id.ei_title) { it.onSurface }
                WidgetTheme.text(context, item, pal, R.id.ei_time) { it.onVariant }
                v.addView(R.id.se_list, item)
            }
            return Sec(v, next.size * (18 * scale).toInt() + 8)
        }

        private fun clockSection(context: Context, pal: WidgetTheme.Palette, s: JSONObject, scale: Float, align: Int): Sec {
            val v = RemoteViews(context.packageName, R.layout.today_sec_clock)
            val secs = if (s.optBoolean("seconds", true)) ":ss" else ""
            val fmt = when (s.optString("format", "12a")) {
                "24" -> "HH:mm$secs"
                "12" -> "h:mm$secs"
                else -> "h:mm$secs a"
            }
            val clockScale = scale * when (s.optInt("size", 1)) {
                0 -> 0.75f
                2 -> 1.3f
                else -> 1f
            }
            v.setCharSequence(R.id.sc_time, "setFormat12Hour", fmt)
            v.setCharSequence(R.id.sc_time, "setFormat24Hour", fmt)
            style(v, R.id.sc_time, 34f * clockScale)
            alignBox(v, R.id.sc_root, align)
            WidgetTheme.text(context, v, pal, R.id.sc_time) { it.primary }
            return Sec(v, (46 * clockScale).toInt())
        }

        private fun weatherSection(context: Context, pal: WidgetTheme.Palette, s: JSONObject, scale: Float, align: Int, en: Boolean): Sec {
            val v = RemoteViews(context.packageName, R.layout.today_sec_weather)
            val p = WidgetStore.prefs(context)
            var row: JSONObject? = null
            try {
                val list = JSONArray(p.getString("wx_list", "[]"))
                val want = s.optString("city", "")
                if (want.isNotEmpty()) {
                    for (i in 0 until list.length()) {
                        val r = list.getJSONObject(i)
                        if (r.optString("id") == want) row = r
                    }
                }
                if (row == null && list.length() > 0) {
                    row = list.getJSONObject(p.getInt("wx_index", 0).coerceIn(0, list.length() - 1))
                }
            } catch (_: Exception) {
            }
            val temp = row?.optString("temp", "") ?: ""
            if (row == null || temp.isEmpty()) {
                v.setImageViewResource(R.id.sw_icon, R.drawable.ic_wx_cloudy)
                v.setTextViewText(R.id.sw_temp, "--°")
                v.setTextViewText(R.id.sw_label, if (en) "Open the app to load weather" else "បើកកម្មវិធីដើម្បីផ្ទុកអាកាសធាតុ")
            } else {
                val r = row!!
                val code = r.optString("code", "2").toIntOrNull() ?: 2
                v.setImageViewResource(
                    R.id.sw_icon,
                    when {
                        code <= 1 -> R.drawable.ic_wx_clear
                        code <= 3 -> R.drawable.ic_wx_cloudy
                        code <= 48 -> R.drawable.ic_wx_fog
                        code <= 86 -> R.drawable.ic_wx_rain
                        else -> R.drawable.ic_wx_storm
                    },
                )
                val high = r.optString("high", "")
                val low = r.optString("low", "")
                val hl = if (s.optBoolean("highLow", true) && high.isNotEmpty() && low.isNotEmpty()) "   $high°/$low°" else ""
                v.setTextViewText(R.id.sw_temp, "$temp°$hl")
                val city = if (en) r.optString("nameEn", "") else r.optString("name", "")
                val cond = if (!s.optBoolean("label", true)) "" else if (en) r.optString("labelEn", "") else r.optString("label", "")
                v.setTextViewText(R.id.sw_label, listOf(city, cond).filter { it.isNotEmpty() }.joinToString(" · "))
            }
            alignBox(v, R.id.sw_root, align or Gravity.CENTER_VERTICAL)
            style(v, R.id.sw_temp, 20f * scale)
            style(v, R.id.sw_label, 12f * scale)
            WidgetTheme.text(context, v, pal, R.id.sw_temp) { it.onSurface }
            WidgetTheme.text(context, v, pal, R.id.sw_label) { it.onVariant }
            return Sec(v, (40 * scale).toInt())
        }

        private fun dateSection(context: Context, pal: WidgetTheme.Palette, s: JSONObject, scale: Float, align: Int, en: Boolean): Sec {
            val v = RemoteViews(context.packageName, R.layout.today_sec_date)
            val f = todayFields(context)
            val cal = Calendar.getInstance()
            val wIndex = cal.get(Calendar.DAY_OF_WEEK) - 1
            var cost = 0
            alignBox(v, R.id.sd_root, align)

            fun line(id: Int, text: String, sp: Float, lineCost: Int, color: (WidgetTheme.Tones) -> Int) {
                if (text.isEmpty()) {
                    v.setViewVisibility(id, View.GONE)
                    return
                }
                v.setViewVisibility(id, View.VISIBLE)
                v.setTextViewText(id, text)
                style(v, id, sp * scale)
                WidgetTheme.text(context, v, pal, id, color)
                cost += (lineCost * scale).toInt()
            }

            v.setViewVisibility(R.id.sd_day, View.GONE)
            v.setViewVisibility(R.id.sd_be, View.GONE)
            val bigWeekday = s.optBoolean("bigWeekday", true)
            val weekday = f("weekday").ifEmpty { (if (en) WEEKDAYS_EN else WEEKDAYS_KM)[wIndex] }
            line(R.id.sd_weekday, if (bigWeekday) weekday else "", 24f, 32) { it.primary }

            var ce = ""
            if (s.optBoolean("ce", true)) {
                val era = if (en) "CE" else "គ.ស"
                ce = f("gregorian")
                if (ce.isEmpty()) {
                    val months = if (en) WidgetStore.MONTHS_EN else WidgetStore.MONTHS_KM
                    val d = cal.get(Calendar.DAY_OF_MONTH)
                    val y = cal.get(Calendar.YEAR)
                    ce = if (en) "$d ${months[cal.get(Calendar.MONTH)]} $y" else "${WidgetTheme.khmerNum(d)} ${months[cal.get(Calendar.MONTH)]} ${WidgetTheme.khmerNum(y)}"
                }
                if (!ce.contains(era) && !ce.contains("CE")) ce = "$ce $era"
            }
            if (bigWeekday) ce = withoutWeekday(ce)
            line(R.id.sd_ce, ce, 12f, 18) { it.onSurface }

            var era = if (s.optBoolean("era", true)) f("lunar") else ""
            if (bigWeekday) era = withoutWeekday(era)
            line(R.id.sd_lunar, era, 12f, 36) { it.onVariant }
            val publicDay = f("hkind") == "public"
            line(R.id.sd_holiday, if (s.optBoolean("holiday", true)) f("holiday") else "", 12f, 22) { if (publicDay) it.publicDay else it.holiday }
            return Sec(v, cost + 4)
        }

        private fun eventsSection(context: Context, pal: WidgetTheme.Palette, s: JSONObject, scale: Float, align: Int, en: Boolean, room: Int, skip: Set<String>): Sec? {
            val v = RemoteViews(context.packageName, R.layout.today_sec_events)
            val allowed = HashSet<String>()
            if (s.optBoolean("holiday", true)) allowed.add("public")
            if (s.optBoolean("others", true)) allowed.add("other")
            if (s.optBoolean("sil", true)) allowed.add("sil")
            if (s.optBoolean("task", true)) allowed.add("task")
            if (allowed.isEmpty()) return null

            val today = WidgetStore.todayIso()
            val last = Calendar.getInstance().apply { add(Calendar.DAY_OF_MONTH, s.optInt("days", 7).coerceIn(1, 60) - 1) }
            val lastIso = "%04d-%02d-%02d".format(last.get(Calendar.YEAR), last.get(Calendar.MONTH) + 1, last.get(Calendar.DAY_OF_MONTH))

            val rows = ArrayList<JSONObject>()
            try {
                val arr = JSONArray(WidgetStore.prefs(context).getString("today_items", "[]"))
                val seen = HashSet<String>()
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    val d = o.optString("d")
                    if (d < today || d > lastIso) continue
                    if (o.optString("k") !in allowed) continue
                    if (d + "|" + o.optString("t") in skip) continue
                    if (o.optString("k") == "sil" && "$d|sil" in skip) continue
                    if (!seen.add(d + "|" + o.optString("k") + "|" + o.optString("t"))) continue
                    rows.add(o)
                }
            } catch (_: Exception) {
            }
            rows.sortWith(compareBy({ it.optString("d") }, { it.optString("tm").ifEmpty { "00:00" } }))

            val itemCost = (18 * scale).toInt()
            val maxItems = s.optInt("max", 3).coerceIn(1, 8)
            val fit = if (room >= Int.MAX_VALUE / 4) maxItems else ((room - 8) / itemCost).coerceAtLeast(1)
            val shown = rows.take(minOf(maxItems, fit))

            if (shown.isEmpty()) {
                if (!s.optBoolean("empty", true)) return null
                v.setViewVisibility(R.id.se_empty, View.VISIBLE)
                v.setTextViewText(R.id.se_empty, if (en) "No events" else "គ្មានព្រឹត្តិការណ៍")
                style(v, R.id.se_empty, 12f * scale)
                alignBox(v, R.id.se_root, align)
                WidgetTheme.text(context, v, pal, R.id.se_empty) { it.onVariant }
                return Sec(v, (24 * scale).toInt())
            }

            val months = if (en) WidgetStore.MONTHS_EN else WidgetStore.MONTHS_KM
            val showTime = s.optBoolean("time", true)
            for (o in shown) {
                val item = RemoteViews(context.packageName, R.layout.today_event_item)
                val kind = o.optString("k")
                item.setTextViewText(R.id.ei_title, o.optString("t"))
                val parts = ArrayList<String>()
                val d = o.optString("d")
                if (d != today && d.length >= 10) {
                    val m = d.substring(5, 7).toIntOrNull() ?: 1
                    val dd = d.substring(8, 10).toIntOrNull() ?: 1
                    val short = months[(m - 1).coerceIn(0, 11)].take(if (en) 3 else 20)
                    parts.add(if (en) "$dd $short" else "${WidgetTheme.khmerNum(dd)} $short")
                }
                if (showTime && o.optString("tm").isNotEmpty()) parts.add(o.optString("tm"))
                item.setTextViewText(R.id.ei_time, parts.joinToString(" "))
                item.setViewVisibility(R.id.ei_time, if (parts.isEmpty()) View.GONE else View.VISIBLE)
                item.setTextViewTextSize(R.id.ei_title, TypedValue.COMPLEX_UNIT_SP, 12f * scale)
                item.setTextViewTextSize(R.id.ei_time, TypedValue.COMPLEX_UNIT_SP, 11f * scale)
                val dot: (WidgetTheme.Tones) -> Int = when (kind) {
                    "public" -> ({ t: WidgetTheme.Tones -> t.publicDay })
                    "other" -> ({ t: WidgetTheme.Tones -> t.holiday })
                    "sil" -> ({ t: WidgetTheme.Tones -> t.onVariant })
                    else -> ({ t: WidgetTheme.Tones -> t.primary })
                }
                WidgetTheme.text(context, item, pal, R.id.ei_dot, dot)
                WidgetTheme.text(context, item, pal, R.id.ei_title) { it.onSurface }
                WidgetTheme.text(context, item, pal, R.id.ei_time) { it.onVariant }
                v.addView(R.id.se_list, item)
            }
            return Sec(v, shown.size * itemCost + 8)
        }
    }
}
