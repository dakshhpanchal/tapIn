package com.tapin.app.habits

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import com.tapin.app.MainActivity
import com.tapin.app.R
import java.time.LocalDateTime
import java.time.ZoneId

/** Reminders with their answers, as in Loop Habit Tracker. */
object HabitReminders {
    private const val CHANNEL_ID = "habit_reminders"
    private const val NOTIFICATION_ID = 4301
    private const val TAG_PREFIX = "habit:"
    private const val EXTRA_DAY = "com.tapin.app.habit_day"

    /** Sets the next alarm of every habit that has a reminder. */
    fun scheduleAll(context: Context) {
        val snapshot = HabitStore.snapshot(context)
        val habits = snapshot?.habits?.filter { it.reminder != null } ?: emptyList()
        val ids = habits.map { it.id }.toSet()
        for (gone in HabitStore.scheduled(context) - ids) {
            alarms(context).cancel(alarm(context, gone))
            HabitStore.snooze(context, gone, null)
        }
        for (habit in habits) schedule(context, habit)
        HabitStore.setScheduled(context, ids)
        scheduleMidnight(context, snapshot)
    }

    private fun schedule(context: Context, habit: HabitData) {
        val (hour, minute, _) = habit.reminder ?: return
        val now = LocalDateTime.now()
        var next = now.withHour(hour).withMinute(minute).withSecond(0).withNano(0)
        if (!next.isAfter(now)) next = next.plusDays(1)
        var at = millis(next)
        val snoozed = HabitStore.snoozedTo(context, habit.id)
        if (snoozed > System.currentTimeMillis()) at = minOf(at, snoozed)
        set(context, at, alarm(context, habit.id))
    }

    private fun millis(t: LocalDateTime) =
        t.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    private fun set(context: Context, at: Long, what: PendingIntent) {
        val alarms = alarms(context)
        if (Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, what)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, what)
        }
    }

    /** Widgets change with the day. */
    private fun scheduleMidnight(context: Context, snapshot: HabitStore.Snapshot?) {
        val intent = broadcast(context, HabitReceiver.MIDNIGHT, null)
        if (snapshot == null || !HabitWidgets.anyPlaced(context)) {
            alarms(context).cancel(intent)
            return
        }
        val now = LocalDateTime.now()
        var next = now.toLocalDate().atTime(if (snapshot.extend) 3 else 0, 0, 5)
        if (!next.isAfter(now)) next = next.plusDays(1)
        alarms(context).set(AlarmManager.RTC, millis(next), intent)
    }

    private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)

    private fun alarm(context: Context, id: String) = broadcast(context, HabitReceiver.REMIND, id)

    fun broadcast(context: Context, action: String, habit: String?, day: Long? = null): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, HabitReceiver::class.java).apply {
                this.action = action
                // Tells one habit's intent from another's.
                data = Uri.Builder().scheme("tapin").authority("habit").appendPath(habit ?: "")
                    .appendPath(day?.toString() ?: "").build()
                putExtra(HabitReceiver.HABIT, habit)
                if (day != null) putExtra(HabitReceiver.DAY, day)
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /** The intent that opens [habit] in the app. Told apart by its action: Flutter takes data for a route. */
    fun openIntent(context: Context, habit: String, enter: Boolean): Intent =
        Intent(context, MainActivity::class.java).apply {
            action = "com.tapin.app.HABIT.$enter.$habit"
            putExtra(MainActivity.EXTRA_HABIT, habit)
            putExtra(MainActivity.EXTRA_HABIT_ENTER, enter)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
        }

    fun open(context: Context, habit: String, enter: Boolean): PendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            openIntent(context, habit, enter),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    /** The alarm of [id] went off. */
    fun remind(context: Context, id: String) {
        HabitStore.snooze(context, id, null)
        val snapshot = HabitStore.snapshot(context) ?: return
        val habit = snapshot.habit(id) ?: return
        schedule(context, habit)
        val today = snapshot.today()
        if (!habit.remindsOn(today) || habit.completedOn(today)) return
        show(context, snapshot, habit, today)
    }

    fun show(context: Context, snapshot: HabitStore.Snapshot, habit: HabitData, day: Long) {
        val nm = manager(context)
        if (!nm.areNotificationsEnabled()) return
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                context.getString(R.string.habit_reminders),
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
        fun action(icon: Int, label: Int, intent: PendingIntent) = Notification.Action.Builder(
            Icon.createWithResource(context, icon),
            context.getString(label),
            intent,
        ).build()

        val builder = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_habit)
            .setColor(HabitColors.light[habit.color.coerceIn(0, 19)])
            .setContentTitle(habit.name)
            .setContentText(habit.question.ifBlank { context.getString(R.string.habit_default_question) })
            .setCategory(Notification.CATEGORY_REMINDER)
            // What one is trying to keep up is for nobody else to read.
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(open(context, habit.id, false))
            .setAutoCancel(!snapshot.sticky)
            .setOngoing(snapshot.sticky)
            .setShowWhen(true)
            .addExtras(Bundle().apply { putLong(EXTRA_DAY, day) })
        if (snapshot.sticky) {
            // Android 14 lets even an ongoing one be swiped away.
            builder.setDeleteIntent(broadcast(context, HabitReceiver.DISMISSED, habit.id, day))
        }
        if (habit.numerical) {
            builder.addAction(action(R.drawable.ic_stat_habit, R.string.habit_enter, open(context, habit.id, true)))
        } else {
            builder.addAction(
                action(R.drawable.ic_stat_habit, R.string.habit_yes, broadcast(context, HabitReceiver.YES, habit.id, day)),
            )
            builder.addAction(
                action(R.drawable.ic_stat_habit, R.string.habit_no, broadcast(context, HabitReceiver.NO, habit.id, day)),
            )
        }
        builder.addAction(
            action(R.drawable.ic_stat_habit, R.string.habit_later, broadcast(context, HabitReceiver.LATER, habit.id, day)),
        )
        nm.notify(TAG_PREFIX + habit.id, NOTIFICATION_ID, builder.build())
    }

    fun later(context: Context, id: String) {
        val snapshot = HabitStore.snapshot(context) ?: return
        val habit = snapshot.habit(id) ?: return
        HabitStore.snooze(context, id, System.currentTimeMillis() + snapshot.laterMinutes * 60_000L)
        cancel(context, id)
        schedule(context, habit)
    }

    fun cancel(context: Context, id: String) = manager(context).cancel(TAG_PREFIX + id, NOTIFICATION_ID)

    /** Takes away the reminders that were answered, in the app or anywhere else. */
    fun cancelAnswered(context: Context) {
        val snapshot = HabitStore.snapshot(context)
        for (shown in manager(context).activeNotifications) {
            val tag = shown.tag ?: continue
            if (!tag.startsWith(TAG_PREFIX)) continue
            val habit = snapshot?.habit(tag.removePrefix(TAG_PREFIX))
            val day = shown.notification.extras.getLong(EXTRA_DAY)
            if (habit?.reminder == null || habit.on(day) != HabitData.UNKNOWN) {
                manager(context).cancel(tag, shown.id)
            }
        }
    }

    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)
}

/** Alarms, the answers on a reminder, and taps on a check mark widget. */
class HabitReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val pending = goAsync()
        HabitStore.worker.execute {
            try {
                handle(app, intent)
            } finally {
                pending?.finish()
            }
        }
    }

    internal fun handle(app: Context, intent: Intent) {
        val id = intent.getStringExtra(HABIT)
        val day = intent.getLongExtra(DAY, Long.MIN_VALUE)
        when (intent.action) {
            REMIND -> if (id != null) HabitReminders.remind(app, id)
            YES, NO -> if (id != null && day != Long.MIN_VALUE) {
                HabitStore.setValue(app, id, day, if (intent.action == YES) HabitData.YES else HabitData.NO)
                HabitReminders.cancel(app, id)
                HabitWidgets.updateAll(app)
            }
            LATER -> if (id != null) HabitReminders.later(app, id)
            TOGGLE -> if (id != null) toggle(app, id)
            DISMISSED -> {
                val snapshot = HabitStore.snapshot(app) ?: return
                val habit = snapshot.habit(id) ?: return
                if (snapshot.sticky && habit.on(day) == HabitData.UNKNOWN) {
                    HabitReminders.show(app, snapshot, habit, day)
                }
            }
            else -> {
                // Midnight, a restart, an update, or a changed clock.
                HabitReminders.scheduleAll(app)
                HabitWidgets.updateAll(app)
            }
        }
    }

    companion object {
        const val HABIT = "habit"
        const val DAY = "day"
        const val REMIND = "com.tapin.app.habit.REMIND"
        const val YES = "com.tapin.app.habit.YES"
        const val NO = "com.tapin.app.habit.NO"
        const val LATER = "com.tapin.app.habit.LATER"
        const val TOGGLE = "com.tapin.app.habit.TOGGLE"
        const val DISMISSED = "com.tapin.app.habit.DISMISSED"
        const val MIDNIGHT = "com.tapin.app.habit.MIDNIGHT"

        fun toggle(context: Context, id: String) {
            val snapshot = HabitStore.snapshot(context) ?: return
            val habit = snapshot.habit(id) ?: return
            val day = snapshot.today()
            val next = HabitData.nextToggle(
                habit.entries[day] ?: HabitData.UNKNOWN,
                snapshot.skip,
                snapshot.question,
            )
            HabitStore.setValue(context, id, day, next)
            HabitReminders.cancel(context, id)
            HabitWidgets.updateAll(context)
        }
    }
}
