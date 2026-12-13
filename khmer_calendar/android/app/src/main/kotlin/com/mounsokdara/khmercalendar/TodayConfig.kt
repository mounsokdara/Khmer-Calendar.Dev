package com.mounsokdara.khmercalendar

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Per-widget settings of the Today widget, stored as one JSON string per appWidgetId.
 * Missing keys always fall back to [defaultsJson], so old widgets and half-saved configs keep working.
 * The Flutter config screen (lib/screens/widget_config.dart) keeps an identical defaults map.
 */
object TodayConfig {
    private const val defaultsJson = """{
      "order":["date","clock","weather","events"],
      "clock":{"on":false,"h24":false,"seconds":false,"ampm":true},
      "weather":{"on":false,"city":"","highLow":true,"label":true},
      "date":{"on":true,"weekday":true,"lunar":true,"be":false,"ce":true,"holiday":true,"bigDay":true},
      "events":{"on":false,"holiday":true,"others":true,"sil":true,"task":true,"max":3,"days":7,"time":true,"empty":true},
      "look":{"opacity":100,"size":1,"align":"start","title":true,"tap":"today"}
    }"""

    const val pendingKey = "pin_today_config"

    private fun key(id: Int) = "cfg_today_$id"

    fun load(context: Context, id: Int): JSONObject {
        val base = JSONObject(defaultsJson)
        val raw = WidgetStore.prefs(context).getString(key(id), null) ?: return base
        return try {
            val saved = JSONObject(raw)
            val names = base.keys().asSequence().toList()
            for (k in names) {
                val sv = saved.opt(k) ?: continue
                val bv = base.get(k)
                if (bv is JSONObject && sv is JSONObject) {
                    for (ik in bv.keys().asSequence().toList()) {
                        if (sv.has(ik)) bv.put(ik, sv.get(ik))
                    }
                } else if (bv is JSONArray && sv is JSONArray) {
                    base.put(k, fixOrder(sv, bv))
                }
            }
            base
        } catch (_: Exception) {
            base
        }
    }

    /** Keeps the saved order, drops unknown names and appends any component the saved list lacks. */
    private fun fixOrder(saved: JSONArray, default: JSONArray): JSONArray {
        val known = (0 until default.length()).map { default.getString(it) }
        val out = ArrayList<String>()
        for (i in 0 until saved.length()) {
            val n = saved.optString(i)
            if (n in known && n !in out) out.add(n)
        }
        for (n in known) if (n !in out) out.add(n)
        return JSONArray(out)
    }

    fun save(context: Context, id: Int, json: String) {
        WidgetStore.prefs(context).edit().putString(key(id), json).commit()
    }

    fun clear(context: Context, id: Int) {
        WidgetStore.prefs(context).edit().remove(key(id)).apply()
    }
}
