package com.follow.clashx

import android.content.Context
import com.follow.clashx.common.GlobalState

/**
 * The completion instant of the last manual ping, per core.
 *
 * The native notification path can complete a manual ping without Flutter
 * attached. Storing the completion time here lets the app's one auto-ping
 * countdown continue from that completion when Flutter later attaches, instead
 * of firing on an old deadline or starting a second timer/service.
 */
object AutoPingManualClock {
    interface Store {
        fun put(owner: String, atMillis: Long)
        fun get(owner: String): Long?
    }

    @Volatile
    internal var store: Store? = null

    private const val PREFS_NAME = "FlutterSharedPreferences"
    private const val KEY_PREFIX = "flutter.portalAutoPingManualAt."

    private val memoryStore = object : Store {
        private val values = java.util.concurrent.ConcurrentHashMap<String, Long>()

        override fun put(owner: String, atMillis: Long) {
            values[owner] = atMillis
        }

        override fun get(owner: String): Long? = values[owner]
    }

    private fun resolve(): Store {
        store?.let { return it }
        val application = GlobalState.applicationOrNull ?: return memoryStore
        return preferencesStore(application)
    }

    private fun preferencesStore(context: Context): Store = object : Store {
        private val preferences
            get() = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        override fun put(owner: String, atMillis: Long) {
            runCatching {
                preferences.edit().putLong(KEY_PREFIX + owner, atMillis).commit()
            }
        }

        override fun get(owner: String): Long? = runCatching {
            val preferences = preferences
            if (!preferences.contains(KEY_PREFIX + owner)) null
            else preferences.getLong(KEY_PREFIX + owner, 0L)
        }.getOrNull()
    }

    fun note(owner: String, atMillis: Long = System.currentTimeMillis()) {
        if (owner.isBlank()) return
        resolve().put(owner, atMillis)
    }

    fun at(owner: String): Long? {
        if (owner.isBlank()) return null
        return resolve().get(owner)
    }
}
