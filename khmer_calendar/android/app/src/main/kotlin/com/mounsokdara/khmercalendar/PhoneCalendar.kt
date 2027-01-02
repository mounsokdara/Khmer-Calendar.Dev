package com.mounsokdara.khmercalendar

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Instances
import java.util.TimeZone

object PhoneCalendar {
    private const val accountName = "Khmer Calendar"
    private const val holidayCalendar = "khmer_calendar_holidays"
    private const val maxRows = 4000
    private const val dayMillis = 86_400_000L

    fun calendars(context: Context): List<Map<String, Any>> {
        val columns = arrayOf(
            Calendars._ID,
            Calendars.CALENDAR_DISPLAY_NAME,
            Calendars.ACCOUNT_NAME,
            Calendars.CALENDAR_COLOR,
            Calendars.CALENDAR_ACCESS_LEVEL,
            Calendars.ACCOUNT_TYPE,
        )
        val own = ownCalendarId(context)
        val out = ArrayList<Map<String, Any>>()
        context.contentResolver.query(
            Calendars.CONTENT_URI,
            columns,
            "${Calendars.VISIBLE} = 1",
            null,
            Calendars.CALENDAR_DISPLAY_NAME,
        )?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                if (id == own) continue
                out.add(
                    hashMapOf(
                        "id" to id.toString(),
                        "name" to (c.getString(1) ?: ""),
                        "account" to (c.getString(2) ?: ""),
                        "color" to c.getInt(3),
                        "writable" to (c.getInt(4) >= Calendars.CAL_ACCESS_CONTRIBUTOR),
                        "local" to (c.getString(5) == CalendarContract.ACCOUNT_TYPE_LOCAL),
                    ),
                )
            }
        }
        return out
    }

    fun events(context: Context, from: Long, today: Long, to: Long, hidden: List<String>): List<Map<String, Any>> {
        val skip = HashSet(hidden)
        ownCalendarId(context)?.let { skip.add(it.toString()) }
        val out = ArrayList<Map<String, Any>>()
        readInstances(context, today, to, skip, null, "${Instances.BEGIN} ASC", out)
        readInstances(context, from, today, skip, today, "${Instances.BEGIN} DESC", out)
        return out
    }

    private fun readInstances(
        context: Context,
        from: Long,
        to: Long,
        skip: Set<String>,
        before: Long?,
        order: String,
        out: MutableList<Map<String, Any>>,
    ) {
        val uri = Instances.CONTENT_URI.buildUpon()
        ContentUris.appendId(uri, from)
        ContentUris.appendId(uri, to)
        val columns = arrayOf(
            Instances.EVENT_ID,
            Instances.TITLE,
            Instances.BEGIN,
            Instances.END,
            Instances.ALL_DAY,
            Instances.CALENDAR_ID,
            Instances.START_DAY,
            Instances.END_DAY,
            Instances.START_MINUTE,
            Instances.END_MINUTE,
        )
        var where = "${Instances.VISIBLE} = 1 AND " +
            "(${Instances.SELF_ATTENDEE_STATUS} IS NULL OR ${Instances.SELF_ATTENDEE_STATUS} != ${CalendarContract.Attendees.ATTENDEE_STATUS_DECLINED})"
        if (before != null) where += " AND ${Instances.BEGIN} < $before"
        context.contentResolver.query(uri.build(), columns, where, null, order)?.use { c ->
            while (out.size < maxRows && c.moveToNext()) {
                if (c.getLong(5).toString() in skip) continue
                val allDay = c.getInt(4) != 0
                val startDay = c.getInt(6)
                var endDay = c.getInt(7)
                var endMinute = c.getInt(9)
                if (!allDay && endMinute == 0 && endDay > startDay) {
                    endDay -= 1
                    endMinute = 1440
                }
                out.add(
                    hashMapOf(
                        "id" to c.getLong(0),
                        "title" to (c.getString(1) ?: ""),
                        "begin" to c.getLong(2),
                        "end" to c.getLong(3),
                        "allDay" to allDay,
                        "startDay" to startDay,
                        "endDay" to endDay,
                        "startMinute" to c.getInt(8),
                        "endMinute" to endMinute,
                    ),
                )
            }
        }
    }

    fun holidayCount(context: Context): Int {
        val id = ownCalendarId(context) ?: return 0
        context.contentResolver.query(
            Events.CONTENT_URI,
            arrayOf(Events._ID),
            "${Events.CALENDAR_ID} = ? AND ${Events.DELETED} = 0",
            arrayOf(id.toString()),
            null,
        )?.use { return it.count }
        return 0
    }

    fun addHolidays(context: Context, title: String, items: List<Map<*, *>>): Int {
        removeHolidays(context)
        val id = createCalendar(context, title) ?: return 0
        val rows = items.mapNotNull { item ->
            val day = item["day"] as? Number ?: return@mapNotNull null
            val name = item["title"] as? String ?: return@mapNotNull null
            val start = day.toLong() * dayMillis
            ContentValues().apply {
                put(Events.CALENDAR_ID, id)
                put(Events.TITLE, name)
                put(Events.DTSTART, start)
                put(Events.DTEND, start + dayMillis)
                put(Events.ALL_DAY, 1)
                put(Events.EVENT_TIMEZONE, "UTC")
                put(Events.AVAILABILITY, Events.AVAILABILITY_FREE)
                put(Events.HAS_ALARM, 0)
            }
        }
        return context.contentResolver.bulkInsert(asOwner(Events.CONTENT_URI), rows.toTypedArray())
    }

    fun removeHolidays(context: Context): Boolean {
        val id = ownCalendarId(context) ?: return true
        val uri = asOwner(ContentUris.withAppendedId(Calendars.CONTENT_URI, id))
        return context.contentResolver.delete(uri, null, null) > 0
    }

    fun saveEvent(context: Context, data: Map<*, *>): Boolean {
        val calendarId = (data["calendar"] as? String)?.toLongOrNull() ?: return false
        val title = data["title"] as? String ?: return false
        val begin = (data["begin"] as? Number)?.toLong() ?: return false
        val end = (data["end"] as? Number)?.toLong() ?: return false
        val allDay = data["allDay"] == true
        val rule = data["rule"] as? String ?: ""
        val color = (data["color"] as? Number)?.toInt() ?: 0
        val minutes = (data["reminders"] as? List<*>)?.mapNotNull { (it as? Number)?.toInt() } ?: emptyList()
        val values = ContentValues().apply {
            put(Events.CALENDAR_ID, calendarId)
            put(Events.TITLE, title)
            put(Events.DESCRIPTION, data["notes"] as? String ?: "")
            put(Events.EVENT_LOCATION, data["location"] as? String ?: "")
            put(Events.DTSTART, begin)
            put(Events.ALL_DAY, if (allDay) 1 else 0)
            put(Events.EVENT_TIMEZONE, if (allDay) "UTC" else TimeZone.getDefault().id)
            put(
                Events.STATUS,
                when (data["status"]) {
                    "tentative" -> Events.STATUS_TENTATIVE
                    "cancelled" -> Events.STATUS_CANCELED
                    else -> Events.STATUS_CONFIRMED
                },
            )
            if (rule.isEmpty()) {
                put(Events.DTEND, end)
            } else {
                put(Events.RRULE, rule)
                put(Events.DURATION, if (allDay) "P${(end - begin) / dayMillis}D" else "P${(end - begin) / 1000}S")
            }
            if (color != 0 && isLocal(context, calendarId)) put(Events.EVENT_COLOR, color)
            put(Events.HAS_ALARM, if (minutes.isEmpty()) 0 else 1)
        }
        val uri = context.contentResolver.insert(Events.CONTENT_URI, values) ?: return false
        val eventId = ContentUris.parseId(uri)
        for (minute in minutes) {
            context.contentResolver.insert(
                CalendarContract.Reminders.CONTENT_URI,
                ContentValues().apply {
                    put(CalendarContract.Reminders.EVENT_ID, eventId)
                    put(CalendarContract.Reminders.MINUTES, minute)
                    put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
                },
            )
        }
        return true
    }

    private fun isLocal(context: Context, calendarId: Long): Boolean {
        context.contentResolver.query(
            ContentUris.withAppendedId(Calendars.CONTENT_URI, calendarId),
            arrayOf(Calendars.ACCOUNT_TYPE),
            null,
            null,
            null,
        )?.use { c -> if (c.moveToFirst()) return c.getString(0) == CalendarContract.ACCOUNT_TYPE_LOCAL }
        return false
    }

    fun insertIntent(title: String, notes: String, begin: Long, end: Long, allDay: Boolean, rule: String): Intent =
        Intent(Intent.ACTION_INSERT)
            .setData(Events.CONTENT_URI)
            .putExtra(Events.TITLE, title)
            .putExtra(Events.DESCRIPTION, notes)
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin)
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)
            .putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, allDay)
            .apply { if (rule.isNotEmpty()) putExtra(Events.RRULE, rule) }

    fun openIntent(id: Long, begin: Long, end: Long): Intent =
        Intent(Intent.ACTION_VIEW)
            .setData(ContentUris.withAppendedId(Events.CONTENT_URI, id))
            .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin)
            .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)

    private fun ownCalendarId(context: Context): Long? {
        context.contentResolver.query(
            Calendars.CONTENT_URI,
            arrayOf(Calendars._ID),
            "${Calendars.ACCOUNT_TYPE} = ? AND ${Calendars.NAME} = ?",
            arrayOf(CalendarContract.ACCOUNT_TYPE_LOCAL, holidayCalendar),
            null,
        )?.use { c -> if (c.moveToFirst()) return c.getLong(0) }
        return null
    }

    private fun asOwner(base: Uri): Uri = base.buildUpon()
        .appendQueryParameter(CalendarContract.CALLER_IS_SYNCADAPTER, "true")
        .appendQueryParameter(Calendars.ACCOUNT_NAME, accountName)
        .appendQueryParameter(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
        .build()

    private fun createCalendar(context: Context, title: String): Long? {
        val values = ContentValues().apply {
            put(Calendars.ACCOUNT_NAME, accountName)
            put(Calendars.ACCOUNT_TYPE, CalendarContract.ACCOUNT_TYPE_LOCAL)
            put(Calendars.NAME, holidayCalendar)
            put(Calendars.CALENDAR_DISPLAY_NAME, title)
            put(Calendars.CALENDAR_COLOR, 0xFFD32F2F.toInt())
            put(Calendars.CALENDAR_ACCESS_LEVEL, Calendars.CAL_ACCESS_OWNER)
            put(Calendars.OWNER_ACCOUNT, accountName)
            put(Calendars.VISIBLE, 1)
            put(Calendars.SYNC_EVENTS, 1)
            put(Calendars.CALENDAR_TIME_ZONE, TimeZone.getDefault().id)
        }
        val uri = context.contentResolver.insert(asOwner(Calendars.CONTENT_URI), values) ?: return null
        return ContentUris.parseId(uri)
    }
}
