package app.nexus.student.system

import android.app.*
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.*
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import androidx.work.*
import app.nexus.student.BuildConfig
import app.nexus.student.MainActivity
import app.nexus.student.R
import app.nexus.student.core.Core
import app.nexus.student.core.J
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.concurrent.TimeUnit

/** What goes on without a screen: the exchange now and then, reminders at their time, the widget. Android decides when; nothing here keeps the phone awake. */
object Background {
    /** After any change: the widget and the reminders say what is true now. Asked for often, done once. */
    fun changed(c: Context) {
        val w = WorkManager.getInstance(c)
        w.enqueueUniqueWork("tidy", ExistingWorkPolicy.REPLACE, OneTimeWorkRequestBuilder<Tidy>().setInitialDelay(1, TimeUnit.SECONDS).build())
        w.enqueueUniquePeriodicWork("exchange", ExistingPeriodicWorkPolicy.KEEP, PeriodicWorkRequestBuilder<Exchange>(1, TimeUnit.HOURS).setConstraints(Constraints(requiredNetworkType = NetworkType.CONNECTED, requiresBatteryNotLow = true)).build())
    }
    fun open(c: Context, ref: String? = null, what: String? = null): PendingIntent = PendingIntent.getActivity(c, (ref ?: what ?: "").hashCode(), Intent(c, MainActivity::class.java).setAction("open/$ref/$what").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP).apply { ref?.let { putExtra("ref", it) }; what?.let { putExtra("open", it) } }, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
}
class Tidy(c: Context, p: WorkerParameters) : CoroutineWorker(c, p) { override suspend fun doWork(): Result { withContext(Dispatchers.IO) { runCatching { Reminders.plan(applicationContext) }; runCatching { TodayWidget.draw(applicationContext) } }; return Result.success() } }
class Exchange(c: Context, p: WorkerParameters) : CoroutineWorker(c, p) {
    override suspend fun doWork(): Result = withContext(Dispatchers.IO) { runCatching { val s = Core.now(applicationContext, "state").obj("school"); if (s?.flag("due") == true && s.flag("signedIn")) Core.now(applicationContext, "school.read", "background" to true) }; runCatching { if (Core.now(applicationContext, "sharing").flag("on")) Core.now(applicationContext, "sharing.now"); Reminders.plan(applicationContext); TodayWidget.draw(applicationContext) }; Result.success() }      // what failed is said in the app, and tried again next time
}

object Reminders {
    private fun intent(c: Context, id: String) = Intent(c, Remind::class.java).setAction("remind/$id")
    /** Replaces what was planned. The core says what and when; the texts are kept beside the alarm. */
    fun plan(c: Context) {
        val alarms = c.getSystemService(AlarmManager::class.java); val kept = c.getSharedPreferences("reminders", Context.MODE_PRIVATE)
        for (id in kept.getStringSet("ids", emptySet())!!) PendingIntent.getBroadcast(c, 0, intent(c, id), PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let { alarms.cancel(it); it.cancel() }
        val all = if (c.getSystemService(NotificationManager::class.java).areNotificationsEnabled()) Core.now(c, "reminders").list("reminders") else emptyList()
        for (r in all) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, (r.num("at") * 1000).toLong(), PendingIntent.getBroadcast(c, 0, intent(c, r.text("id")).putExtra("title", r.text("title")).putExtra("body", r.text("body")).putExtra("ref", r.maybe("ref")).putExtra("kind", r.text("kind")).putExtra("silent", r.flag("silent")), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        kept.edit().putStringSet("ids", all.map { it.text("id") }.toSet()).apply()
    }
    fun show(c: Context, i: Intent) {
        val m = c.getSystemService(NotificationManager::class.java); val silent = i.getBooleanExtra("silent", false); val ch = if (silent) "quiet" else "reminders"
        m.createNotificationChannel(NotificationChannel("reminders", "Reminders", NotificationManager.IMPORTANCE_DEFAULT)); m.createNotificationChannel(NotificationChannel("quiet", "Quiet reminders", NotificationManager.IMPORTANCE_LOW))
        val ref = i.getStringExtra("ref"); val b = Notification.Builder(c, ch).setSmallIcon(R.drawable.note).setContentTitle(i.getStringExtra("title")).setContentText(i.getStringExtra("body")).setAutoCancel(true).setContentIntent(Background.open(c, ref, i.getStringExtra("open"))).setVisibility(Notification.VISIBILITY_PRIVATE)
        if (ref != null) b.addAction(Notification.Action.Builder(null, "Done", PendingIntent.getBroadcast(c, 0, Intent(c, Remind::class.java).setAction("done/$ref").putExtra("done", ref).putExtra("tag", i.action), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)).build())
        if (i.getStringExtra("kind") != "focus") for ((what, name) in listOf("hour" to "In an hour", "tomorrow" to "Tomorrow")) b.addAction(Notification.Action.Builder(null, name, PendingIntent.getBroadcast(c, 0, Intent(c, Remind::class.java).setAction("snooze/$what/${i.action}").putExtras(i).putExtra("snooze", what).putExtra("tag", i.action), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)).build())
        m.notify(i.action, 1, b.build())
    }
    /** The same reminder once more, in an hour or tomorrow morning. It is this device's own and survives the others being planned anew, not a restart. */
    fun later(c: Context, i: Intent) {
        val z = java.time.ZonedDateTime.now(); val at = if (i.getStringExtra("snooze") == "hour") z.plusHours(1) else z.plusDays(1).withHour(8).withMinute(0).withSecond(0); val again = Intent(c, Remind::class.java).setAction("later/${i.getStringExtra("tag")}"); for (k in listOf("title", "body", "ref", "kind")) again.putExtra(k, i.getStringExtra(k)); again.putExtra("silent", i.getBooleanExtra("silent", false))
        c.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at.toInstant().toEpochMilli(), PendingIntent.getBroadcast(c, 0, again, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
    }
}
/** The one alert of the focus timer. Its hour is known from the start, so nothing has to run until then. */
object FocusAlarm {
    fun set(c: Context, t: J?) {
        val alarms = c.getSystemService(AlarmManager::class.java); val i = Intent(c, Remind::class.java).setAction("focus-end"); val p = PendingIntent.getBroadcast(c, 0, i.putExtra("title", t?.text("alertTitle")).putExtra("body", t?.text("alertText")).putExtra("kind", "focus").putExtra("open", "focus"), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        alarms.cancel(p); if (t == null || t.flag("paused") || t.flag("over")) return; c.getSystemService(NotificationManager::class.java).cancel("focus-end", 1); alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, (t.num("end") * 1000).toLong(), p)
    }
}
/** An alarm went off, or Done was pressed in a reminder or the widget. */
class Remind : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        if (i.hasExtra("snooze")) { i.getStringExtra("tag")?.let { c.getSystemService(NotificationManager::class.java).cancel(it, 1) }; Reminders.later(c, i); return }
        val ref = i.getStringExtra("done")
        if (ref == null) { Reminders.show(c, i); return }
        i.getStringExtra("tag")?.let { c.getSystemService(NotificationManager::class.java).cancel(it, 1) }
        val wait = goAsync(); Thread { try { Core.now(c, "done", "ref" to ref, "done" to true); TodayWidget.draw(c); Reminders.plan(c) } catch (_: Exception) { } finally { wait.finish() } }.start()
    }
}
/** After a restart or an update Android has forgotten the alarms. */
class Again : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) { if (i.action == Intent.ACTION_BOOT_COMPLETED || i.action == Intent.ACTION_MY_PACKAGE_REPLACED || i.action == Intent.ACTION_TIMEZONE_CHANGED) Background.changed(c) } }

/** Today on the home screen, in the theme that is on. */
class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) = Background.changed(c)
    companion object {
        private fun color(s: String) = try { Color.parseColor(s) } catch (_: Exception) { Color.GRAY }
        fun draw(c: Context) {
            val m = AppWidgetManager.getInstance(c); val ids = m.getAppWidgetIds(ComponentName(c, TodayWidget::class.java)); if (ids.isEmpty()) return
            val s = Core.now(c, "state"); val l = s.obj("look")!!; val t = Core.now(c, "today"); val ink = color(l.text("ink")); val quiet = color(l.text("quiet"))
            val v = RemoteViews(c.packageName, R.layout.widget); v.setInt(R.id.ground, "setColorFilter", color(l.text("panel")))
            v.setTextViewText(R.id.title, t.text("title")); v.setTextColor(R.id.title, ink); v.setOnClickPendingIntent(R.id.title, Background.open(c)); v.setInt(R.id.add, "setColorFilter", color(l.text("accent"))); v.setOnClickPendingIntent(R.id.add, Background.open(c, what = "add"))
            val stop = t.obj("line")?.list("stops")?.firstOrNull { !it.flag("past") }
            v.setViewVisibility(R.id.stop, if (stop == null) View.GONE else View.VISIBLE); if (stop != null) { v.setTextViewText(R.id.stop, (if (stop.flag("now")) "Until ${stop.text("until")} · " else "${stop.text("time")} · ") + stop.text("title")); v.setTextColor(R.id.stop, color(l.text("accent"))) }
            val rows = t.list("lists").flatMap { it.list("items") }.distinctBy { it.text("ref") }.filter { !it.flag("done") }.take(12)
            val b = RemoteViews.RemoteCollectionItems.Builder().setHasStableIds(true)
            for (w in rows) b.addItem(w.text("ref").hashCode().toLong(), RemoteViews(c.packageName, R.layout.widget_row).apply {
                setTextViewText(R.id.name, w.text("title")); setTextColor(R.id.name, ink); setTextViewText(R.id.due, w.text("due")); setTextColor(R.id.due, if (w.flag("late")) color(l.text("danger")) else quiet); setInt(R.id.dot, "setColorFilter", if (w.has("color")) color(w.text("color")) else quiet)
                setOnClickFillInIntent(R.id.row, Intent().putExtra("ref", w.text("ref")).setAction("open/${w.text("ref")}"))
            })
            v.setRemoteAdapter(R.id.list, b.build()); v.setTextColor(R.id.none, quiet); v.setTextViewText(R.id.none, t.text("nothing").ifEmpty { "Nothing due" }); v.setEmptyView(R.id.list, R.id.none)
            v.setPendingIntentTemplate(R.id.list, PendingIntent.getActivity(c, 7, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP), PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            m.updateAppWidget(ids, v)
        }
    }
}

/** The icon on the home screen. Each is a name for the same door (activity-alias), and one is open at a time. */
object AppIcons {
    data class One(val id: String, val label: String, val ground: Int, val mark: Int)
    val all = listOf(One("IconNexus", "Nexus", 0xff5a4ad0.toInt(), R.drawable.mark), One("IconMidnight", "Midnight", 0xff0f1016.toInt(), R.drawable.mark), One("IconPaper", "Paper", 0xfff4f1e8.toInt(), R.drawable.mark_ink), One("IconSunrise", "Sunrise", 0xffe8693a.toInt(), R.drawable.mark_white))
    fun wear(c: Context, i: One) { for (x in all) c.packageManager.setComponentEnabledSetting(ComponentName(c.packageName, "app.nexus.student.${x.id}"), if (x == i) android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED else android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, android.content.pm.PackageManager.DONT_KILL_APP) }
}
