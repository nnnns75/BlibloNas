package app.bliblonas.core

import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

// Les dates sont en secondes depuis le 1er janvier 2001, comme dans l'application Apple.
const val APPLE_EPOCH_MILLIS = 978_307_200_000L
const val DISTANT_PAST = -63_114_076_800.0
fun now(): Double = (System.currentTimeMillis() - APPLE_EPOCH_MILLIS) / 1000.0

val json = Json { ignoreUnknownKeys = true; encodeDefaults = true; explicitNulls = false }

@Serializable
data class WatchEntry(val position: Double, val duration: Double, val watched: Boolean, val updated: Double)

@Serializable
data class Mark(val on: Boolean, val updated: Double)

@Serializable
data class Profile(
    val id: String,
    val name: String,
    val avatar: Int,
    val created: Double,
    val updated: Double,
    val deleted: Boolean = false,
) {
    companion object {
        const val MAXIMUM = 4
        const val MAIN_ID = "principal"
        val main = Profile(MAIN_ID, "Moi", 0, DISTANT_PAST, DISTANT_PAST)

        /** Le principal d'abord, puis par ancienneté. */
        fun visible(all: Map<String, Profile>): List<Profile> {
            val others = all.values.filter { it.id != MAIN_ID && !it.deleted }.sortedWith(compareBy({ it.created }, { it.id }))
            return (listOf(all[MAIN_ID] ?: main) + others).take(MAXIMUM)
        }

        fun key(name: String, profile: String) = if (profile == MAIN_ID) name else "$name.$profile"
    }
}

/** Progression d'un profil. Les clés sont les identifiants de fichiers « source/chemin ». */
@Serializable
data class WatchStore(val entries: Map<String, WatchEntry> = emptyMap()) {
    fun record(id: String, position: Double, duration: Double, at: Double = now()): WatchStore {
        // Durée inconnue ou tout début : on ne touche à rien.
        if (duration <= 0 || position < 30) return this
        val entry = if (position / duration >= 0.92) WatchEntry(0.0, duration, true, at)
        else WatchEntry(position, duration, entries[id]?.watched ?: false, at)
        return WatchStore(entries + (id to entry))
    }

    fun setWatched(ids: List<String>, watched: Boolean, at: Double = now()) =
        WatchStore(entries + ids.associateWith { WatchEntry(0.0, 0.0, watched, at) })

    fun restart(id: String, at: Double = now()): WatchStore {
        val entry = entries[id] ?: return this
        return WatchStore(entries + (id to entry.copy(position = 0.0, updated = at)))
    }

    fun resumePosition(id: String) = entries[id]?.position ?: 0.0
    fun isWatched(id: String) = entries[id]?.watched ?: false
    fun progress(id: String): Double = entries[id]?.takeIf { it.duration > 0 }?.let { it.position / it.duration } ?: 0.0

    /** Rien pour une vidéo ni vue ni entamée. */
    fun updated(id: String): Double? = entries[id]?.takeIf { it.watched || it.position > 0 }?.updated

    fun exported(source: Source): Map<String, WatchEntry> {
        val prefix = source.id + "/"
        return entries.filterKeys { it.startsWith(prefix) }.mapKeys { it.key.removePrefix(prefix) }
    }

    fun absorb(remote: Map<String, WatchEntry>, source: Source): WatchStore =
        WatchStore(newest(entries, remote.mapKeys { source.id + "/" + it.key }) { it.updated })
}

fun <T> newest(mine: Map<String, T>, theirs: Map<String, T>, date: (T) -> Double): Map<String, T> {
    val result = LinkedHashMap(mine)
    for ((key, value) in theirs) {
        val current = result[key]
        if (current == null || date(value) > date(current)) result[key] = value
    }
    return result
}

@Serializable
data class SyncData(
    val watch: Map<String, WatchEntry> = emptyMap(),
    val favorites: Map<String, Mark> = emptyMap(),
    val profiles: Map<String, Profile>? = null,
    val hidden: Map<String, Mark>? = null,
) {
    fun merged(other: SyncData) = SyncData(
        newest(watch, other.watch) { it.updated },
        newest(favorites, other.favorites) { it.updated },
        newest(profiles.orEmpty(), other.profiles.orEmpty()) { it.updated }.ifEmpty { null },
        newest(hidden.orEmpty(), other.hidden.orEmpty()) { it.updated }.ifEmpty { null },
    )

    companion object {
        fun fileName(profile: String = Profile.MAIN_ID) =
            if (profile == Profile.MAIN_ID) ".bliblonas-sync.json" else ".bliblonas-sync-$profile.json"
    }
}
