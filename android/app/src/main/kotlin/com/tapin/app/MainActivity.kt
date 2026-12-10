package com.tapin.app

import android.app.LocaleManager
import android.app.UiModeManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.LocaleList
import com.tapin.app.habits.HabitReminders
import com.tapin.app.habits.HabitStore
import com.tapin.app.habits.HabitWidgets
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

// FlutterFragmentActivity (rather than FlutterActivity) is required by the
// health plugin: Health Connect permission requests go through
// registerForActivityResult, which needs a ComponentActivity host.
class MainActivity : FlutterFragmentActivity() {
    private val localeChannelName = "com.opennutritracker/locale"
    private val healthRationaleChannelName = "com.opennutritracker/health_rationale"
    private val healthConnectChannelName = "com.opennutritracker/health_connect"
    private val workoutLiveChannelName = "com.tapin.app/workout_live"

    /**
     * Scope for the Health Connect reads, which are suspend functions.
     *
     * Main dispatcher because a MethodChannel result has to be posted from the
     * platform thread; the client's own reads move themselves off it. A
     * SupervisorJob so one failed import cannot cancel the scope and leave
     * every later read dead, and cancelled in [onDestroy] so a read in flight
     * when the activity goes away does not answer into a dead channel.
     */
    private val healthConnectScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /**
     * Whether Health Connect started us to ask what the app wants health data
     * for, and Dart has not picked it up yet.
     *
     * A flag that Dart pulls, rather than a call pushed at Dart, because the
     * intent is known in onCreate while the Flutter engine and the widget tree
     * that has to react to it are not ready until later. Pushing would mean
     * racing engine startup for the one launch that most needs to work.
     */
    private var healthRationalePending = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Straight into the app: no reveal after the launch screen.
        if (Build.VERSION.SDK_INT >= 31) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // A cold start: the launching intent is the one held by the activity.
        // Or-ing rather than assigning so an intent that arrived through
        // onNewIntent while the engine was being rebuilt is not dropped.
        healthRationalePending = healthRationalePending || isHealthRationaleIntent(intent)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, healthRationaleChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Reading clears the flag: the request is a one-shot event,
                    // and leaving it set would reopen the screen on every
                    // resume for the rest of the session.
                    "consumePendingRequest" -> {
                        result.success(healthRationalePending)
                        healthRationalePending = false
                    }
                    else -> result.notImplemented()
                }
            }

        // The notification for the workout in progress: a Live Update on
        // Android 16+, an ordinary ongoing notification before that.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, workoutLiveChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "show" -> {
                        WorkoutLiveUpdate.show(
                            context = applicationContext,
                            title = call.argument<String>("title") ?: "",
                            text = call.argument<String>("text") ?: "",
                            startedAtMillis = call.argument<Number>("startedAtMillis")?.toLong()
                                ?: System.currentTimeMillis(),
                            doneSets = call.argument<Number>("doneSets")?.toInt() ?: 0,
                            totalSets = call.argument<Number>("totalSets")?.toInt() ?: 0,
                            segments = call.argument<List<Number>>("segments")
                                ?.map { it.toInt() } ?: emptyList(),
                            channelName = call.argument<String>("channelName") ?: "Workout",
                            channelDescription = call.argument<String>("channelDescription") ?: "",
                        )
                        result.success(null)
                    }
                    "cancel" -> {
                        WorkoutLiveUpdate.cancel(applicationContext)
                        result.success(null)
                    }
                    "areNotificationsEnabled" ->
                        result.success(WorkoutLiveUpdate.areNotificationsEnabled(applicationContext))
                    "canPromote" -> result.success(WorkoutLiveUpdate.canPromote(applicationContext))
                    else -> result.notImplemented()
                }
            }

        // Habits: what reminders and widgets work from, and what was tapped there.
        noteHabit(intent)
        val habits = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HABITS_CHANNEL)
        HabitStore.channel = habits
        habits.setMethodCallHandler { call, result ->
            when (call.method) {
                "push" -> {
                    HabitStore.pushLater(
                        applicationContext,
                        call.argument<String>("snapshot") ?: "{}",
                        call.argument<Number>("ack")?.toLong() ?: 0,
                    ) {
                        HabitReminders.scheduleAll(applicationContext)
                        HabitReminders.cancelAnswered(applicationContext)
                        HabitWidgets.updateAll(applicationContext)
                    }
                    result.success(null)
                }
                "take" -> {
                    val profile = call.arguments as? String ?: ""
                    HabitStore.worker.execute {
                        val taps = HabitStore.take(applicationContext, profile)
                        runOnUiThread { result.success(taps) }
                    }
                }
                "splash" -> {
                    // Kept by the system for the next time it opens the app.
                    if (Build.VERSION.SDK_INT >= 31) {
                        getSystemService(UiModeManager::class.java).setApplicationNightMode(
                            when (call.arguments as? String) {
                                "light" -> UiModeManager.MODE_NIGHT_NO
                                "dark" -> UiModeManager.MODE_NIGHT_YES
                                else -> UiModeManager.MODE_NIGHT_AUTO
                            },
                        )
                    }
                    result.success(null)
                }
                "drawn" -> {
                    reportFullyDrawn()
                    result.success(null)
                }
                "consumeOpen" -> {
                    result.success(
                        HabitStore.pendingOpen?.let { mapOf("habit" to it.first, "enter" to it.second) },
                    )
                    HabitStore.pendingOpen = null
                }
                else -> result.notImplemented()
            }
        }

        // Finished workouts, read straight from Health Connect rather than
        // through the health plugin. See [HealthConnectWorkoutReader] for why:
        // in short, the plugin's workout read also reads distance and steps,
        // and Play's Health Connect permissions policy refused those two
        // permissions for this app.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, healthConnectChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "readExerciseSessions" -> {
                        val from = call.argument<Number>("fromMillis")?.toLong()
                        val to = call.argument<Number>("toMillis")?.toLong()
                        if (from == null || to == null) {
                            result.error(
                                "invalid_arguments",
                                "readExerciseSessions needs fromMillis and toMillis",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        healthConnectScope.launch {
                            try {
                                result.success(
                                    HealthConnectWorkoutReader.readExerciseSessions(
                                        applicationContext,
                                        from,
                                        to,
                                    ),
                                )
                            } catch (e: CancellationException) {
                                // The activity went away mid-read and
                                // [onDestroy] cancelled the scope. Cancellation
                                // is control flow, not a failure: rethrow it so
                                // the coroutine actually ends, rather than
                                // catching it below and answering a channel
                                // whose engine is gone.
                                throw e
                            } catch (e: SecurityException) {
                                // A revoked grant. Distinguished from the rest
                                // so Dart can tell the user to re-grant instead
                                // of reporting a generic failure.
                                result.error("permission_denied", e.message, null)
                            } catch (e: Exception) {
                                // Health Connect uninstalled or updating, a
                                // client that will not initialise, an IO fault.
                                result.error("health_connect_unavailable", e.message, null)
                            }
                        }
                    }
                    "readStepsByDay" -> {
                        val from = call.argument<String>("fromDate")
                        val to = call.argument<String>("toDate")
                        val offset = call.argument<Number>("dayStartMinutes")?.toLong() ?: 0L
                        if (from == null || to == null) {
                            result.error(
                                "invalid_arguments",
                                "readStepsByDay needs fromDate and toDate",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        healthConnectScope.launch {
                            try {
                                result.success(
                                    HealthConnectWorkoutReader.readStepsByDay(
                                        applicationContext,
                                        from,
                                        to,
                                        offset,
                                    ),
                                )
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: SecurityException) {
                                result.error("permission_denied", e.message, null)
                            } catch (e: Exception) {
                                result.error("health_connect_unavailable", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // Keeps the app's own language picker and Android's per-app language
        // picker (Settings -> Apps -> OpenNutriTracker -> Language) telling
        // the same story. Without this the OS picker is visible but inert for
        // anyone who has ever chosen a language in the app, because Flutter
        // reads its locale from our saved config rather than from the system.
        //
        // The framework LocaleManager is used rather than AppCompatDelegate:
        // FlutterFragmentActivity extends FragmentActivity, not
        // AppCompatActivity, so AppCompatDelegate.setApplicationLocales would
        // silently do nothing. Below API 33 there is no OS picker to stay in
        // step with, so both calls answer harmlessly and the in-app picker
        // remains the only way to change language.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, localeChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getApplicationLocale" -> result.success(applicationLocaleTag())
                    "setApplicationLocale" -> {
                        setApplicationLocaleTag(call.argument<String?>("tag"))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * The activity is `launchMode="singleTop"`, so Health Connect reaching a
     * process that is already running delivers the intent here instead of
     * starting a new activity. Reading only the launching intent would work
     * exactly once per process and then quietly stop.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        noteHabit(intent)
        if (isHealthRationaleIntent(intent)) {
            healthRationalePending = true
        }
    }

    /** Keeps which habit a reminder or widget asked for, until Dart takes it. */
    private fun noteHabit(intent: Intent?) {
        val habit = intent?.getStringExtra(EXTRA_HABIT) ?: return
        val enter = intent.getBooleanExtra(EXTRA_HABIT_ENTER, false)
        // Once: not again when the activity is made anew, or from Recents.
        intent.removeExtra(EXTRA_HABIT)
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        HabitStore.pendingOpen = habit to enter
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        HabitStore.channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        healthConnectScope.cancel()
        super.onDestroy()
    }

    /**
     * Both actions declared for this activity in the manifest mean the same
     * thing to a user: explain the health import. ACTION_SHOW_PERMISSIONS_RATIONALE
     * comes from the grant dialog, VIEW_PERMISSION_USAGE from Health Connect's
     * own settings for an app that already holds permissions.
     *
     * Matched as literals rather than through the Health Connect client's
     * constants, so this file stays independent of the plugin's dependencies
     * and can be read against the manifest side by side.
     */
    private fun isHealthRationaleIntent(intent: Intent?): Boolean =
        when (intent?.action) {
            ACTION_SHOW_PERMISSIONS_RATIONALE, ACTION_VIEW_PERMISSION_USAGE -> true
            else -> false
        }

    /**
     * The language the user picked in Android's settings, or null when they
     * have not overridden it and the app should follow the system.
     */
    private fun applicationLocaleTag(): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return null
        val locales = getSystemService(LocaleManager::class.java)?.applicationLocales
        if (locales == null || locales.isEmpty) return null
        return locales[0]?.toLanguageTag()
    }

    /**
     * Records [tag] as the app's language with the OS. A null tag clears the
     * override, which is what "System default" in our own picker means.
     */
    private fun setApplicationLocaleTag(tag: String?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val localeManager = getSystemService(LocaleManager::class.java) ?: return
        localeManager.applicationLocales =
            if (tag.isNullOrEmpty()) LocaleList.getEmptyLocaleList()
            else LocaleList.forLanguageTags(tag)
    }

    companion object {
        const val EXTRA_HABIT = "com.tapin.app.habit"
        const val EXTRA_HABIT_ENTER = "com.tapin.app.habit_enter"
        private const val HABITS_CHANNEL = "com.tapin.app/habits"
        private const val ACTION_SHOW_PERMISSIONS_RATIONALE = "androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"
        private const val ACTION_VIEW_PERMISSION_USAGE = "android.intent.action.VIEW_PERMISSION_USAGE"
    }
}
