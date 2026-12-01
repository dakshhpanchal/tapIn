package com.tapin.app.habits

import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import android.widget.TextView
import com.tapin.app.R
import kotlin.math.max
import kotlin.math.min

/**
 * The home-screen widgets of Loop Habit Tracker: one habit each, or a stack of
 * several to flick through.
 */
object HabitWidgets {
    private val providers = mapOf(
        WidgetKind.CHECKMARK to CheckmarkWidget::class.java,
        WidgetKind.HISTORY to HistoryWidget::class.java,
        WidgetKind.SCORE to ScoreWidget::class.java,
        WidgetKind.STREAKS to StreaksWidget::class.java,
        WidgetKind.FREQUENCY to FrequencyWidget::class.java,
        WidgetKind.TARGET to TargetWidget::class.java,
    )

    private fun prefs(context: Context) =
        context.getSharedPreferences("habit_widgets", Context.MODE_PRIVATE)

    fun chosen(context: Context, id: Int): List<String> =
        prefs(context).getString("$id", null)?.split('\n')?.filter { it.isNotEmpty() } ?: emptyList()

    fun choose(context: Context, id: Int, habits: List<String>) =
        prefs(context).edit().putString("$id", habits.joinToString("\n")).apply()

    fun forget(context: Context, ids: IntArray) =
        prefs(context).edit().apply { ids.forEach { remove("$it") } }.apply()

    private fun ids(context: Context, kind: WidgetKind): IntArray =
        AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, providers.getValue(kind)))

    fun anyPlaced(context: Context) = WidgetKind.entries.any { ids(context, it).isNotEmpty() }

    fun kindOf(context: Context, id: Int): WidgetKind? {
        val name = AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider?.className
        return providers.entries.firstOrNull { it.value.name == name }?.key
    }

    fun updateAll(context: Context) {
        for (kind in WidgetKind.entries) for (id in ids(context, kind)) update(context, id, kind)
    }

    /** The widget's size in pixels, upright and lying down. */
    fun size(context: Context, id: Int): Pair<Int, Int> {
        val o = AppWidgetManager.getInstance(context).getAppWidgetOptions(id)
        val upright = context.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        val w = o.getInt(
            if (upright) AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH,
        ).takeIf { it > 0 } ?: 160
        val h = o.getInt(
            if (upright) AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT,
        ).takeIf { it > 0 } ?: 160
        val dp = context.resources.displayMetrics.density
        // A bitmap too big for the launcher is not shown at all.
        return min(1200, max(40, (w * dp).toInt())) to min(1200, max(40, (h * dp).toInt()))
    }

    fun update(context: Context, id: Int, kind: WidgetKind) {
        val manager = AppWidgetManager.getInstance(context)
        val snapshot = HabitStore.snapshot(context)
        val habits = chosen(context, id).mapNotNull { snapshot?.habit(it) }
        val views = when {
            snapshot == null || habits.isEmpty() -> empty(context)
            habits.size == 1 -> single(context, snapshot, habits.single(), id, kind)
            else -> stack(context, id, kind)
        }
        manager.updateAppWidget(id, views)
        if (habits.size > 1) manager.notifyAppWidgetViewDataChanged(id, R.id.habit_stack)
    }

    private fun empty(context: Context): RemoteViews =
        RemoteViews(context.packageName, R.layout.habit_widget_empty).apply {
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (open != null) {
                setOnClickPendingIntent(
                    R.id.habit_empty,
                    PendingIntent.getActivity(context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE),
                )
            }
        }

    fun picture(
        context: Context,
        snapshot: HabitStore.Snapshot,
        habit: HabitData,
        id: Int,
        kind: WidgetKind,
    ): RemoteViews {
        val (w, h) = size(context, id)
        val dp = context.resources.displayMetrics.density
        fun draw(dark: Boolean): Bitmap = HabitDrawing(snapshot, habit, w, h, dp, dark).draw(kind)
        return RemoteViews(context.packageName, R.layout.habit_widget).apply {
            if (Build.VERSION.SDK_INT >= 31) {
                setIcon(
                    R.id.habit_picture,
                    "setImageIcon",
                    Icon.createWithBitmap(draw(false)),
                    Icon.createWithBitmap(draw(true)),
                )
            } else {
                val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
                setImageViewBitmap(R.id.habit_picture, draw(night == Configuration.UI_MODE_NIGHT_YES))
            }
            setContentDescription(R.id.habit_picture, habit.name)
        }
    }

    private fun single(
        context: Context,
        snapshot: HabitStore.Snapshot,
        habit: HabitData,
        id: Int,
        kind: WidgetKind,
    ) = picture(context, snapshot, habit, id, kind).apply {
        setOnClickPendingIntent(
            R.id.habit_picture,
            when {
                kind != WidgetKind.CHECKMARK -> HabitReminders.open(context, habit.id, false)
                habit.numerical -> HabitReminders.open(context, habit.id, true)
                else -> HabitReminders.broadcast(context, HabitReceiver.TOGGLE, habit.id)
            },
        )
    }

    private fun stack(context: Context, id: Int, kind: WidgetKind): RemoteViews =
        RemoteViews(context.packageName, R.layout.habit_widget_stack).apply {
            val service = Intent(context, HabitStackService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                data = Uri.parse("tapin://stack/$id/${kind.name}")
            }
            @Suppress("DEPRECATION")
            setRemoteAdapter(R.id.habit_stack, service)
            // Each habit fills in which one it is, so this one is mutable.
            setPendingIntentTemplate(
                R.id.habit_stack,
                PendingIntent.getActivity(
                    context,
                    id,
                    Intent(context, HabitTapActivity::class.java).putExtra(HabitTapActivity.KIND, kind.name),
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0),
                ),
            )
        }
}

class HabitStackService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 0)
        val kind = WidgetKind.valueOf(intent.data!!.lastPathSegment!!)
        return Factory(applicationContext, id, kind)
    }

    private class Factory(
        private val context: Context,
        private val id: Int,
        private val kind: WidgetKind,
    ) : RemoteViewsFactory {
        private var snapshot: HabitStore.Snapshot? = null
        private var habits: List<HabitData> = emptyList()

        override fun onCreate() = Unit
        override fun onDestroy() = Unit
        override fun onDataSetChanged() {
            snapshot = HabitStore.snapshot(context)
            habits = HabitWidgets.chosen(context, id).mapNotNull { snapshot?.habit(it) }
        }

        override fun getCount() = habits.size
        override fun getViewAt(position: Int): RemoteViews? {
            val s = snapshot ?: return null
            val habit = habits.getOrNull(position) ?: return null
            return HabitWidgets.picture(context, s, habit, id, kind).apply {
                setOnClickFillInIntent(R.id.habit_picture, Intent().putExtra(HabitReceiver.HABIT, habit.id))
            }
        }

        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = habits.getOrNull(position)?.id.hashCode().toLong()
        override fun hasStableIds() = true
    }
}

/** A tap in a stack: ticks the habit, or opens it. Shows nothing itself. */
class HabitTapActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent.getStringExtra(HabitReceiver.HABIT)
        val habit = HabitStore.snapshot(this)?.habit(id)
        if (habit != null) {
            val check = intent.getStringExtra(KIND) == WidgetKind.CHECKMARK.name
            if (check && !habit.numerical) HabitStore.worker.execute { HabitReceiver.toggle(applicationContext, habit.id) }
            else startActivity(HabitReminders.openIntent(this, habit.id, check))
        }
        finish()
    }

    companion object {
        const val KIND = "kind"
    }
}

abstract class HabitWidget(private val kind: WidgetKind) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val app = context.applicationContext
        val pending = goAsync()
        HabitStore.worker.execute {
            try {
                for (id in ids) HabitWidgets.update(app, id, kind)
                // Sets the midnight update, now that there is something to update.
                HabitReminders.scheduleAll(app)
            } finally {
                pending?.finish()
            }
        }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        val app = context.applicationContext
        HabitStore.worker.execute { HabitWidgets.update(app, id, kind) }
    }

    override fun onDeleted(context: Context, ids: IntArray) = HabitWidgets.forget(context, ids)
}

class CheckmarkWidget : HabitWidget(WidgetKind.CHECKMARK)
class HistoryWidget : HabitWidget(WidgetKind.HISTORY)
class ScoreWidget : HabitWidget(WidgetKind.SCORE)
class StreaksWidget : HabitWidget(WidgetKind.STREAKS)
class FrequencyWidget : HabitWidget(WidgetKind.FREQUENCY)
class TargetWidget : HabitWidget(WidgetKind.TARGET)

/** Asks which habit a new widget is for; several make a stack. */
class HabitWidgetSetup : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Backing out places no widget.
        setResult(RESULT_CANCELED)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val kind = HabitWidgets.kindOf(this, id)
        if (kind == null) {
            finish()
            return
        }
        val habits = (HabitStore.snapshot(this)?.habits ?: emptyList())
            .filter { kind != WidgetKind.TARGET || it.numerical }
        setContentView(R.layout.habit_widget_setup)
        val list = findViewById<ListView>(R.id.habit_list)
        val message = findViewById<TextView>(R.id.habit_message)
        val save = findViewById<Button>(R.id.habit_save)
        message.setText(
            when {
                habits.isNotEmpty() -> R.string.habit_widget_choose
                kind == WidgetKind.TARGET -> R.string.habit_widget_none_measurable
                else -> R.string.habit_widget_none
            },
        )
        list.adapter = ArrayAdapter(this, android.R.layout.simple_list_item_multiple_choice, habits.map { it.name })
        val before = HabitWidgets.chosen(this, id)
        habits.forEachIndexed { i, h -> if (h.id in before) list.setItemChecked(i, true) }
        fun refresh() {
            save.isEnabled = list.checkedItemCount > 0
        }
        list.setOnItemClickListener { _, _, _, _ -> refresh() }
        refresh()
        save.setOnClickListener {
            HabitWidgets.choose(this, id, habits.filterIndexed { i, _ -> list.isItemChecked(i) }.map { it.id })
            HabitWidgets.update(applicationContext, id, kind)
            HabitReminders.scheduleAll(applicationContext)
            setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
            finish()
        }
    }
}
