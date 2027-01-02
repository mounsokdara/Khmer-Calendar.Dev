package com.mounsokdara.khmercalendar

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.NotificationManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

open class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingCode = 0
    private var channel: MethodChannel? = null

    private val worker = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        NotifyKit.ensureChannels(this)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setFlags" -> {
                    val bg = call.argument<Boolean>("background") ?: false
                    val auto = call.argument<Boolean>("autoLaunch") ?: false
                    getSharedPreferences(BootReceiver.PREFS, Context.MODE_PRIVATE)
                        .edit().putBoolean("background", bg).putBoolean("autoLaunch", auto).apply()
                    result.success(true)
                }
                "checkStatus" -> result.success(statusMap())
                "isHapticFeedbackEnabled" -> result.success(isHapticFeedbackEnabled())
                "hasVibrator" -> result.success(vibratorService()?.hasVibrator() == true)
                "vibrate" -> {
                    vibrate(call.argument<Int>("duration") ?: 8, call.argument<Int>("amplitude") ?: 40)
                    result.success(true)
                }
                "isIgnoringBattery" -> result.success(isIgnoringBattery())
                "requestBatteryExemption" -> requestBatteryExemption(result)
                "requestExactAlarm" -> requestExactAlarm(result)
                "openAutoStart" -> openAutoStart(result)
                "openAppSettings" -> startOrFail(result, REQ_SETTINGS, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(Uri.parse("package:$packageName")))
                "openLocationSettings" -> startOrFail(result, REQ_LOCATION, Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                "updateWidget" -> {
                    val args = call.arguments
                    worker.execute {
                        try {
                            saveWidget(args)
                            TodayWidgetProvider.refreshAll(this)
                            MonthWidgetProvider.refreshAll(this)
                            WeatherWidgetProvider.refreshAll(this)
                        } catch (_: Throwable) {
                        }
                        runOnUiThread {
                            try { result.success(true) } catch (_: Throwable) {}
                        }
                    }
                }
                "getTodayConfig" -> {
                    val id = call.argument<Int>("id") ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    result.success(TodayConfig.load(this, id).toString())
                }
                "saveTodayConfig" -> {
                    val id = call.argument<Int>("id") ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    val json = call.argument<String>("json") ?: "{}"
                    worker.execute {
                        try {
                            if (id != AppWidgetManager.INVALID_APPWIDGET_ID) {
                                TodayConfig.save(this, id, json)
                                TodayWidgetProvider.refreshOne(this, id)
                            }
                        } catch (_: Throwable) {
                        }
                        runOnUiThread {
                            try { result.success(true) } catch (_: Throwable) {}
                            if (this is TodayConfigActivity && id != AppWidgetManager.INVALID_APPWIDGET_ID) {
                                setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
                                finish()
                            }
                        }
                    }
                }
                "pinWidget" -> {
                    val config = call.argument<String>("config")
                    val ed = WidgetStore.prefs(this).edit()
                    if (config != null) ed.putString(TodayConfig.pendingKey, config) else ed.remove(TodayConfig.pendingKey)
                    ed.commit()
                    result.success(pinWidget(call.argument<String>("kind")))
                }
                "setWidgetMonth" -> {
                    val id = call.argument<Int>("id") ?: AppWidgetManager.INVALID_APPWIDGET_ID
                    val year = call.argument<Int>("year") ?: 0
                    val month = call.argument<Int>("month") ?: 0
                    if (year > 0 && month in 1..12) MonthWidgetProvider.setShown(this, id, year, month)
                    result.success(true)
                }
                "getWidgetYears" -> {
                    val mgr = AppWidgetManager.getInstance(this)
                    val ids = mgr.getAppWidgetIds(ComponentName(this, MonthWidgetProvider::class.java))
                    val years = ids.map { MonthWidgetProvider.shownOf(this, it).first }.distinct().sorted()
                    result.success(years)
                }
                "phoneCalendars" -> phoneWork(result) { PhoneCalendar.calendars(this) }
                "phoneEvents" -> {
                    val from = call.argument<Number>("from")?.toLong() ?: 0L
                    val today = call.argument<Number>("today")?.toLong() ?: 0L
                    val to = call.argument<Number>("to")?.toLong() ?: 0L
                    val hidden = call.argument<List<String>>("hidden") ?: emptyList()
                    phoneWork(result) { PhoneCalendar.events(this, from, today, to, hidden) }
                }
                "phoneHolidayCount" -> phoneWork(result) { PhoneCalendar.holidayCount(this) }
                "phoneAddHolidays" -> {
                    val name = call.argument<String>("name") ?: "Khmer Calendar"
                    val items = call.argument<List<Map<*, *>>>("items") ?: emptyList()
                    phoneWork(result) { PhoneCalendar.addHolidays(this, name, items) }
                }
                "phoneRemoveHolidays" -> phoneWork(result) { PhoneCalendar.removeHolidays(this) }
                "phoneSave" -> {
                    val data = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                    phoneWork(result) { PhoneCalendar.saveEvent(this, data) }
                }
                "phoneInsert" -> result.success(
                    openPhone(
                        PhoneCalendar.insertIntent(
                            call.argument<String>("title") ?: "",
                            call.argument<String>("notes") ?: "",
                            call.argument<Number>("begin")?.toLong() ?: 0L,
                            call.argument<Number>("end")?.toLong() ?: 0L,
                            call.argument<Boolean>("allDay") ?: true,
                            call.argument<String>("rule") ?: "",
                        ),
                    ),
                )
                "phoneOpen" -> result.success(
                    openPhone(
                        PhoneCalendar.openIntent(
                            call.argument<Number>("id")?.toLong() ?: 0L,
                            call.argument<Number>("begin")?.toLong() ?: 0L,
                            call.argument<Number>("end")?.toLong() ?: 0L,
                        ),
                    ),
                )
                "getLaunch" -> result.success(launchMap(intent))
                "installInfo" -> result.success(installInfo())
                "installApk" -> result.success(installApk(call.argument<String>("path")))
                else -> result.notImplemented()
            }
        }
    }

    private fun phoneWork(result: MethodChannel.Result, job: () -> Any?) {
        worker.execute {
            val outcome = runCatching { job() }
            runOnUiThread {
                try {
                    outcome.fold({ result.success(it) }, { result.error("phoneCalendar", it.message, null) })
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun openPhone(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (_: Throwable) {
        false
    }

    @Suppress("DEPRECATION")
    private fun versionCodeOf(pi: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) pi.longVersionCode else pi.versionCode.toLong()

    private fun updatesDir(): File = File(cacheDir, "updates")

    private fun installInfo(): HashMap<String, Any>? = try {
        val pi = packageManager.getPackageInfo(packageName, 0)
        hashMapOf(
            "versionCode" to versionCodeOf(pi),
            "installedAt" to pi.lastUpdateTime,
            "updatesDir" to updatesDir().path,
        )
    } catch (_: Throwable) {
        null
    }

    private fun installApk(path: String?): String {
        if (path == null) return "failed"
        return try {
            val dir = updatesDir().canonicalFile
            val file = File(path).canonicalFile
            if (!file.path.startsWith(dir.path + File.separator) || !file.isFile) return "failed"
            if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).setData(Uri.parse("package:$packageName")))
                return "permission"
            }
            val uri = FileProvider.getUriForFile(this, "$packageName.updates", file)
            startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            )
            "started"
        } catch (_: Throwable) {
            "failed"
        }
    }

    private fun isHapticFeedbackEnabled(): Boolean = try {
        Settings.System.getInt(contentResolver, Settings.System.HAPTIC_FEEDBACK_ENABLED, 0) != 0
    } catch (_: Settings.SettingNotFoundException) {
        false
    }

    private fun vibratorService(): Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
        getSystemService(VibratorManager::class.java)?.defaultVibrator
    } else {
        @Suppress("DEPRECATION")
        getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
    }

    private fun vibrate(duration: Int, amplitude: Int) {
        try {
            val v = vibratorService()
            if (v == null || !v.hasVibrator()) return
            if (Build.VERSION.SDK_INT >= 26) {
                val amp = if (v.hasAmplitudeControl()) amplitude.coerceIn(1, 255) else VibrationEffect.DEFAULT_AMPLITUDE
                v.vibrate(VibrationEffect.createOneShot(duration.toLong(), amp))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(duration.toLong())
            }
        } catch (_: Throwable) {
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        channel?.invokeMethod("open", launchMap(intent))
    }

    private fun launchMap(src: Intent?): HashMap<String, String> {
        val tab = src?.getStringExtra("tab") ?: ""
        val date = src?.getStringExtra("date") ?: ""
        return hashMapOf("tab" to tab, "date" to date)
    }

    private fun saveWidget(args: Any?) {
        val map = args as? Map<*, *> ?: return
        val ed = getSharedPreferences(WidgetStore.PREFS, Context.MODE_PRIVATE).edit()
        fun putStr(key: String) { (map[key] as? String)?.let { ed.putString(key, it) } }
        listOf("iso", "day", "weekday", "lunar", "holiday", "title", "days", "marks", "names", "lang", "wx_city", "wx_city_en", "wx_temp", "wx_high", "wx_low", "wx_label", "wx_label_en", "wx_list", "sil_days", "today_items", "public_hols", "religious_hols", "notify_items", "gregorian", "hkind", "month_info", "wp_light", "wp_dark", "wp_mode").forEach { putStr(it) }
        (map["weekStartsOn"] as? Number)?.let { ed.putInt("weekStartsOn", it.toInt()) }
        (map["wx_index"] as? Number)?.let { ed.putInt("wx_index", it.toInt()) }
        (map["notifyOn"] as? Boolean)?.let { ed.putBoolean("notifyOn", it) }
        (map["notifyDaily"] as? Boolean)?.let { ed.putBoolean("notifyDaily", it) }
        (map["notifySil"] as? Boolean)?.let { ed.putBoolean("notifySil", it) }
        (map["notifyPublic"] as? Boolean)?.let { ed.putBoolean("notifyPublic", it) }
        (map["notifyOthers"] as? Boolean)?.let { ed.putBoolean("notifyOthers", it) }
        (map["notifyReligious"] as? Boolean)?.let { ed.putBoolean("notifyReligious", it) }
        (map["notifyTasks"] as? Boolean)?.let { ed.putBoolean("notifyTasks", it) }
        ed.commit()
        val touchesNotify = map.containsKey("notify_items") || map.containsKey("notifyOn")
        if (touchesNotify) NotifyKit.sync(this)
    }

    override fun onStop() {
        super.onStop()
        LauncherName.apply(this)
    }

    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    private fun pinWidget(kind: String?): Boolean {
        if (Build.VERSION.SDK_INT < 26) return openWidgetPicker(kind)
        val mgr = getSystemService(AppWidgetManager::class.java) ?: return openWidgetPicker(kind)
        val cls = when (kind) {
            "month" -> MonthWidgetProvider::class.java
            "weather" -> WeatherWidgetProvider::class.java
            else -> TodayWidgetProvider::class.java
        }
        val cn = ComponentName(this, cls)
        if (mgr.isRequestPinAppWidgetSupported) {
            return try {
                val mutable = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                val success = PendingIntent.getBroadcast(
                    this,
                    (kind.hashCode() and 0xffff) + 0x10000,
                    Intent(this, cls).setAction("com.mounsokdara.khmercalendar.WIDGET_PINNED")
                        .putExtra("kind", kind ?: "today"),
                    PendingIntent.FLAG_UPDATE_CURRENT or mutable
                )
                mgr.requestPinAppWidget(cn, null, success)
                true
            } catch (_: Exception) {
                openWidgetPicker(kind)
            }
        }
        return openWidgetPicker(kind)
    }

    private fun openWidgetPicker(kind: String?): Boolean {
        return try {
            val intent = Intent(AppWidgetManager.ACTION_APPWIDGET_PICK).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
                putExtra("appWidgetProvider", ComponentName(
                    this@MainActivity,
                    when (kind) {
                        "month" -> MonthWidgetProvider::class.java
                        "weather" -> WeatherWidgetProvider::class.java
                        else -> TodayWidgetProvider::class.java
                    }
                ))
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).setFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION") super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pendingCode) return
        val r = pending ?: return
        pending = null
        pendingCode = 0
        when (requestCode) { REQ_BATTERY -> r.success(isIgnoringBattery()); REQ_EXACT -> r.success(canExactAlarms()); REQ_AUTOSTART -> r.success(true); else -> r.success(true) }
    }

    private fun statusMap(): HashMap<String, Boolean> = hashMapOf("notify" to notificationsEnabled(), "battery" to isIgnoringBattery(), "exactAlarm" to canExactAlarms(), "oemAutoStart" to hasOemAutoStartScreen())

    private fun notificationsEnabled(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 && ContextCompat.checkSelfPermission(this, android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        if (Build.VERSION.SDK_INT >= 24) return getSystemService(NotificationManager::class.java)?.areNotificationsEnabled() ?: false
        return true
    }
    private fun isIgnoringBattery(): Boolean { if (Build.VERSION.SDK_INT < 23) return true; return getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(packageName) ?: true }
    private fun canExactAlarms(): Boolean { if (Build.VERSION.SDK_INT < 31) return true; return getSystemService(AlarmManager::class.java)?.canScheduleExactAlarms() ?: false }
    private fun hasOemAutoStartScreen(): Boolean {
        val maker = Build.MANUFACTURER.lowercase(); val brand = Build.BRAND.lowercase()
        return listOf("xiaomi", "redmi", "poco", "blackshark", "huawei", "honor", "oppo", "realme", "vivo", "iqoo", "oneplus", "letv", "asus", "transsion", "tecno", "infinix", "itel", "meizu", "lenovo", "zte", "nubia", "samsung").any { maker.contains(it) || brand.contains(it) }
    }
    private fun requestBatteryExemption(result: MethodChannel.Result) { if (isIgnoringBattery()) { result.success(true); return }; startOrFail(result, REQ_BATTERY, Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).setData(Uri.parse("package:$packageName"))) }
    private fun requestExactAlarm(result: MethodChannel.Result) { if (canExactAlarms() || Build.VERSION.SDK_INT < 31) { result.success(true); return }; startOrFail(result, REQ_EXACT, Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).setData(Uri.parse("package:$packageName"))) }
    private fun openAutoStart(result: MethodChannel.Result) {
        val tries = listOf(
            ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity"), ComponentName("com.miui.securitycenter", "com.miui.powercenter.PowerSettings"),
            ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"), ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.optimize.process.ProtectActivity"), ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.appcontrol.activity.StartupAppControlActivity"), ComponentName("com.hihonor.systemmanager", "com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity"), ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity"), ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity"), ComponentName("com.coloros.oppoguardelf", "com.coloros.powermanager.fuelgaue.PowerUsageModelActivity"), ComponentName("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity"), ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity"), ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager"), ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity"), ComponentName("com.samsung.android.lool", "com.samsung.android.sm.battery.ui.BatteryActivity"), ComponentName("com.samsung.android.sm", "com.samsung.android.sm.ui.battery.BatteryActivity"), ComponentName("com.oneplus.security", "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity"), ComponentName("com.letv.android.letvsafe", "com.letv.android.letvsafe.AutobootManageActivity"), ComponentName("com.asus.mobilemanager", "com.asus.mobilemanager.autostart.AutoStartActivity"), ComponentName("com.transsion.phonemanager", "com.transsion.phonemanager.startup.StartupAppListActivity"), ComponentName("com.transsion.phonemaster", "com.cyin.himgr.autostart.AutoStartActivity"), ComponentName("com.evenwell.powersaving.g3", "com.evenwell.powersaving.g3.exception.PowerSaverExceptionActivity")
        )
        for (c in tries) { val intent = Intent().setComponent(c); if (intent.resolveActivity(packageManager) == null) continue; if (tryStart(result, REQ_AUTOSTART, intent)) return }
        startOrFail(result, REQ_AUTOSTART, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).setData(Uri.parse("package:$packageName")))
    }
    private fun startOrFail(result: MethodChannel.Result, code: Int, intent: Intent) { if (!tryStart(result, code, intent)) result.success(false) }
    private fun tryStart(result: MethodChannel.Result, code: Int, intent: Intent): Boolean = try { pending?.success(false); pending = result; pendingCode = code; @Suppress("DEPRECATION") startActivityForResult(intent, code); true } catch (_: Exception) { pending = null; pendingCode = 0; false }

    companion object { const val CHANNEL = "khmer.permissions"; private const val REQ_BATTERY = 7101; private const val REQ_EXACT = 7103; private const val REQ_AUTOSTART = 7104; private const val REQ_SETTINGS = 7105; private const val REQ_LOCATION = 7106 }
}
