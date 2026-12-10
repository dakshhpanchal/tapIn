package com.tapin.app.habits

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Log
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import java.time.LocalDateTime
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * The copy of the habits that reminders and widgets work from, and the taps
 * made there that the app has not taken in yet. One file, encrypted with a key
 * that is itself kept encrypted by the Android keystore. (The keystore's chip is
 * too slow for the file itself, which is rewritten on every tick.)
 */
object HabitStore {
    private const val TAG = "HabitStore"
    private const val KEY = "tapin_habits"

    class Snapshot(
        val profile: String,
        val skip: Boolean,
        val question: Boolean,
        val extend: Boolean,
        val sticky: Boolean,
        val laterMinutes: Int,
        val firstWeekday: Int,
        val scoreBucket: HabitData.Bucket,
        val habits: List<HabitData>,
    ) {
        fun today(): Long = dayAt(LocalDateTime.now())
        fun dayAt(time: LocalDateTime): Long =
            time.minusHours(if (extend) 3 else 0).toLocalDate().toEpochDay()

        fun habit(id: String?) = habits.firstOrNull { it.id == id }
    }

    /** The running app's channel, to tell it of a tap. */
    var channel: MethodChannel? = null

    /** What a tap asked the app to show: habit id, and whether to enter a value. */
    var pendingOpen: Pair<String, Boolean>? = null

    private var state: JSONObject? = null
    private var parsed: Snapshot? = null

    /** Everything that takes time: never the thread the app draws on. */
    val worker: ExecutorService = Executors.newSingleThreadExecutor()
    private val waiting = AtomicInteger()

    /**
     * [push], and then [after], off the main thread. Of several waiting, the
     * last does for all of them: each is the whole state.
     */
    fun pushLater(context: Context, snapshot: String, ack: Long, after: () -> Unit) {
        waiting.incrementAndGet()
        worker.execute {
            if (waiting.decrementAndGet() == 0) {
                push(context, snapshot, ack)
                after()
            }
        }
    }

    private fun file(context: Context) = File(context.noBackupFilesDir, "habits2.bin")

    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(KEY, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
            init(
                KeyGenParameterSpec.Builder(
                    KEY,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                ).setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256)
                    .build(),
            )
            generateKey()
        }
    }

    private var dataKey: SecretKey? = null

    private fun seal(key: SecretKey, plain: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.ENCRYPT_MODE, key)
            iv + doFinal(plain)
        }

    private fun open(key: SecretKey, sealed: ByteArray): ByteArray =
        Cipher.getInstance("AES/GCM/NoPadding").run {
            init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, sealed, 0, 12))
            doFinal(sealed, 12, sealed.size - 12)
        }

    /** The key of the file, which the keystore opens once for each run of the app. */
    private fun fileKey(context: Context): SecretKey {
        dataKey?.let { return it }
        val keyFile = File(context.noBackupFilesDir, "habits.key")
        val raw = try {
            open(key(), keyFile.readBytes())
        } catch (e: Exception) {
            // The first time, or a key that can no longer be opened.
            ByteArray(32).also {
                SecureRandom().nextBytes(it)
                replace(keyFile, seal(key(), it))
            }
        }
        return SecretKeySpec(raw, "AES").also { dataKey = it }
    }

    private fun replace(target: File, bytes: ByteArray) {
        val next = File(target.path + ".new")
        next.writeBytes(bytes)
        if (!next.renameTo(target)) Log.w(TAG, "Could not replace ${target.name}")
    }

    private fun load(context: Context): JSONObject {
        state?.let { return it }
        val loaded = try {
            val bytes = file(context).takeIf { it.exists() }?.readBytes()
            if (bytes == null) JSONObject() else JSONObject(String(open(fileKey(context), bytes)))
        } catch (e: Exception) {
            // The app writes it anew when it next runs.
            Log.w(TAG, "Could not read the habits copy: ${e.javaClass.simpleName}")
            JSONObject()
        }
        state = loaded
        return loaded
    }

    private fun save(context: Context) {
        parsed = null
        try {
            replace(file(context), seal(fileKey(context), load(context).toString().toByteArray()))
        } catch (e: Exception) {
            Log.w(TAG, "Could not write the habits copy: ${e.javaClass.simpleName}")
        }
    }

    @Synchronized
    fun push(context: Context, snapshot: String, ack: Long) {
        val s = load(context)
        val next = JSONObject(snapshot)
        val profile = next.optString("profile")
        val kept = JSONArray()
        for (tap in taps(s)) {
            val mine = tap.optString("profile") == profile
            if (!mine || tap.getLong("seq") > ack) kept.put(tap)
        }
        s.put("queue", kept)
        s.put("snapshot", next)
        save(context)
    }

    private fun taps(s: JSONObject): List<JSONObject> {
        val queue = s.optJSONArray("queue") ?: return emptyList()
        return (0 until queue.length()).map { queue.getJSONObject(it) }
    }

    /** The taps waiting for [profile], as JSON. They stay until acknowledged. */
    @Synchronized
    fun take(context: Context, profile: String): String =
        JSONArray(taps(load(context)).filter { it.optString("profile") == profile }).toString()

    @Synchronized
    fun setValue(context: Context, habit: String, day: Long, value: Int) {
        val s = load(context)
        val profile = s.optJSONObject("snapshot")?.optString("profile") ?: return
        // From the clock, so it goes on rising even if the file is lost.
        val seq = maxOf(System.currentTimeMillis(), s.optLong("seq") + 1)
        val queue = s.optJSONArray("queue") ?: JSONArray()
        queue.put(
            JSONObject().put("seq", seq).put("profile", profile)
                .put("habit", habit).put("day", day).put("value", value),
        )
        s.put("seq", seq)
        s.put("queue", queue)
        save(context)
        Handler(Looper.getMainLooper()).post { channel?.invokeMethod("changed", null) }
    }

    @Synchronized
    fun snapshot(context: Context): Snapshot? {
        parsed?.let { return it }
        val s = load(context)
        val j = s.optJSONObject("snapshot") ?: return null
        return try {
            parse(j, taps(s)).also { parsed = it }
        } catch (e: Exception) {
            Log.w(TAG, "Could not understand the habits copy: ${e.javaClass.simpleName}")
            null
        }
    }

    private fun parse(j: JSONObject, taps: List<JSONObject>): Snapshot {
        val profile = j.optString("profile")
        val array = j.getJSONArray("habits")
        val habits = (0 until array.length()).map { i ->
            val h = array.getJSONObject(i)
            val id = h.getString("id")
            val entries = HashMap<Long, Int>()
            val e = h.getJSONObject("entries")
            for (k in e.keys()) entries[k.toLong()] = e.getInt(k)
            for (tap in taps) {
                if (tap.optString("profile") != profile || tap.getString("habit") != id) continue
                val value = tap.getInt("value")
                if (value == HabitData.UNKNOWN) entries.remove(tap.getLong("day"))
                else entries[tap.getLong("day")] = value
            }
            HabitData(
                id = id,
                name = h.getString("name"),
                question = h.optString("question"),
                color = h.optInt("color"),
                numerical = h.optBoolean("numerical"),
                numerator = h.getInt("num").coerceAtLeast(1),
                denominator = h.getInt("den").coerceAtLeast(1),
                atMost = h.optBoolean("atMost"),
                target = h.optDouble("target", 0.0),
                unit = h.optString("unit"),
                reminder = h.optJSONObject("reminder")
                    ?.let { Triple(it.getInt("h"), it.getInt("m"), it.getInt("d")) },
                entries = entries,
                past = h.optJSONArray("past")?.let { a ->
                    (0 until a.length()).map { k ->
                        val g = a.getJSONArray(k)
                        HabitData.Goal(
                            g.getLong(0),
                            g.getInt(1).coerceAtLeast(1),
                            g.getInt(2).coerceAtLeast(1),
                            g.getDouble(3),
                        )
                    }
                } ?: emptyList(),
            )
        }
        return Snapshot(
            profile = profile,
            skip = j.optBoolean("skip"),
            question = j.optBoolean("question"),
            extend = j.optBoolean("extend"),
            sticky = j.optBoolean("sticky"),
            laterMinutes = j.optInt("later", 60),
            firstWeekday = j.optInt("firstWeekday", 1),
            scoreBucket = HabitData.Bucket.entries[j.optInt("scoreBucket", 1).coerceIn(0, 4)],
            habits = habits,
        )
    }

    // Reminders' own notes: when each is snoozed to, and which are set.

    @Synchronized
    fun snoozedTo(context: Context, habit: String): Long =
        load(context).optJSONObject("snooze")?.optLong(habit) ?: 0

    @Synchronized
    fun snooze(context: Context, habit: String, until: Long?) {
        val s = load(context)
        val all = s.optJSONObject("snooze") ?: JSONObject()
        if (until == null) {
            if (!all.has(habit)) return
            all.remove(habit)
        } else {
            all.put(habit, until)
        }
        s.put("snooze", all)
        save(context)
    }

    @Synchronized
    fun scheduled(context: Context): Set<String> {
        val a = load(context).optJSONArray("scheduled") ?: return emptySet()
        return (0 until a.length()).map { a.getString(it) }.toSet()
    }

    @Synchronized
    fun setScheduled(context: Context, ids: Set<String>) {
        if (ids == scheduled(context)) return
        load(context).put("scheduled", JSONArray(ids.toList()))
        save(context)
    }
}
