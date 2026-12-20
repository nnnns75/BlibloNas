package app.bliblonas.tv

import android.app.Application
import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKeys
import app.bliblonas.core.*
import java.io.File
import kotlinx.coroutines.*
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.MapSerializer
import kotlinx.serialization.builtins.serializer

@Serializable
data class Prefs(
    val audio: Language = Language.FRENCH,
    val subtitles: Language = Language.FRENCH,
    val mode: SubtitleMode = SubtitleMode.FORCED_ONLY,
    val animeAudio: Language = Language.JAPANESE,
    val animeSubtitles: Language = Language.FRENCH,
    val animeMode: SubtitleMode = SubtitleMode.ALWAYS,
    val subtitleSize: Int = 16,
    val subtitleColor: Int = 16_777_215,
    val subtitleBackground: Boolean = false,
    val autoNext: Boolean = true,
    val skipBack: Int = 15,
    val skipForward: Int = 30,
)

/** Choix fait pendant la lecture, repris pour le reste de la série. */
@Serializable
data class TrackMemory(val audio: String? = null, val subtitle: String? = null)

@Serializable
private data class Cache(val files: List<VideoFile> = emptyList(), val items: List<MediaItem> = emptyList())

data class PlayRequest(val itemId: String?, val entry: Entry, val fromStart: Boolean = false)

sealed interface Screen {
    data object Main : Screen
    data class Detail(val itemId: String) : Screen
    data class Match(val itemId: String) : Screen
    data class Saga(val name: String) : Screen
    data class Browse(val sourceId: String, val folder: String) : Screen
    data class EditSource(val sourceId: String?) : Screen
    data class PickFolder(val category: Category, val folder: String) : Screen
    data object Hidden : Screen
    data class EditProfile(val profile: Profile) : Screen
    data class Player(val request: PlayRequest) : Screen
}

class AppModel(application: Application) : AndroidViewModel(application) {
    private val store = application.getSharedPreferences("bliblonas", Context.MODE_PRIVATE)
    private val secrets by lazy {
        EncryptedSharedPreferences.create(
            "secrets", MasterKeys.getOrCreate(MasterKeys.AES256_GCM_SPEC), application,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
        )
    }
    private val cacheFile = File(application.filesDir, "library.json")

    private fun <T> load(key: String, serializer: KSerializer<T>): T? =
        store.getString(key, null)?.let { runCatching { json.decodeFromString(serializer, it) }.getOrNull() }

    private fun <T> save(key: String, serializer: KSerializer<T>, value: T) {
        store.edit().putString(key, json.encodeToString(serializer, value)).apply()
    }

    private val sourceList = ListSerializer(Source.serializer())
    private val marks = MapSerializer(String.serializer(), Mark.serializer())
    private val people = MapSerializer(String.serializer(), Profile.serializer())
    private val memories = MapSerializer(String.serializer(), TrackMemory.serializer())
    private val metadata = MapSerializer(String.serializer(), Metadata.serializer())

    val stack = mutableStateListOf<Screen>(Screen.Main)
    var tab by mutableStateOf(0)

    var sources by mutableStateOf(load("sources", sourceList).orEmpty())
        private set
    var items by mutableStateOf(emptyList<MediaItem>())
        private set
    private var files = emptyList<VideoFile>()
    private var manual = load("manual", metadata).orEmpty()
    var hidden by mutableStateOf(load("hidden", marks).orEmpty())
        private set
    var profiles by mutableStateOf(load("profiles", people).orEmpty())
        private set
    var profileId by mutableStateOf(store.getString("profileId", Profile.MAIN_ID)!!)
        private set
    var choosingProfile by mutableStateOf(true)

    var watch by mutableStateOf(WatchStore())
        private set
    var favorites by mutableStateOf(emptyMap<String, Mark>())
        private set
    var prefs by mutableStateOf(Prefs())
        private set
    private var memory = emptyMap<String, TrackMemory>()

    var status by mutableStateOf("")
        private set
    var scanning by mutableStateOf(false)
        private set
    var syncStatus by mutableStateOf("")
        private set
    var syncEnabled by mutableStateOf(store.getBoolean("syncEnabled", true))
        private set
    /** Vidéo entamée en attente du choix « reprendre » ou « depuis le début ». */
    var resumeChoice by mutableStateOf<PlayRequest?>(null)

    var tmdbKey by mutableStateOf("")
        private set
    var subtitlesKey by mutableStateOf("")
        private set
    val effectiveTmdbKey get() = tmdbKey.ifEmpty { BuildConfig.TMDB_KEY }
    val effectiveSubtitlesKey get() = subtitlesKey.ifEmpty { BuildConfig.OPENSUBTITLES_KEY }

    init {
        if (visibleProfiles.none { it.id == profileId }) profileId = Profile.MAIN_ID
        loadProfile()
        tmdbKey = secrets.getString("tmdb", "").orEmpty()
        subtitlesKey = secrets.getString("opensubtitles", "").orEmpty()
        runCatching { json.decodeFromString(Cache.serializer(), cacheFile.readText()) }.getOrNull()?.let {
            files = it.files
            items = it.items
        }
        if (files.isEmpty() && sources.isNotEmpty()) scan()
    }

    fun push(screen: Screen) = stack.add(screen)
    fun pop() { if (stack.size > 1) stack.removeAt(stack.lastIndex) }

    fun setKeys(tmdb: String, subtitles: String) {
        tmdbKey = tmdb
        subtitlesKey = subtitles
        secrets.edit().putString("tmdb", tmdb).putString("opensubtitles", subtitles).apply()
    }

    // Profils

    val visibleProfiles get() = Profile.visible(profiles)
    val profile get() = visibleProfiles.firstOrNull { it.id == profileId } ?: Profile.main

    private fun mine(name: String) = Profile.key(name, profileId)

    private fun loadProfile() {
        watch = load(mine("watch"), WatchStore.serializer()) ?: WatchStore()
        favorites = load(mine("favorites"), marks).orEmpty()
        prefs = load(mine("prefs"), Prefs.serializer()) ?: Prefs()
        memory = load(mine("memory"), memories).orEmpty()
    }

    private fun switchTo(id: String) {
        profileId = id
        store.edit().putString("profileId", id).apply()
        loadProfile()
    }

    fun choose(id: String) {
        if (id != profileId) switchTo(id)
        choosingProfile = false
        tab = 0
        scheduleSync(0)
    }

    fun saveProfile(profile: Profile) {
        profiles = profiles + (profile.id to profile.copy(name = profile.name.trim(), updated = now()))
        save("profiles", people, profiles)
        scheduleSync()
    }

    fun deleteProfile(id: String) {
        val gone = profiles[id] ?: return
        if (id == Profile.MAIN_ID) return
        profiles = profiles + (id to gone.copy(deleted = true, updated = now()))
        save("profiles", people, profiles)
        forget(id)
        scheduleSync()
    }

    private fun forget(id: String) {
        val editor = store.edit()
        for (name in listOf("watch", "favorites", "prefs", "memory")) editor.remove(Profile.key(name, id))
        editor.apply()
        if (profileId == id) {
            switchTo(Profile.MAIN_ID)
            choosingProfile = true
        }
    }

    // Progression, favoris, préférences

    fun updateWatch(changed: WatchStore, sync: Boolean = true) {
        watch = changed
        save(mine("watch"), WatchStore.serializer(), changed)
        if (sync) scheduleSync()
    }

    fun setWatched(ids: List<String>, watched: Boolean) = updateWatch(watch.setWatched(ids, watched))

    fun isFavorite(id: String) = favorites[id]?.on == true

    fun toggleFavorite(id: String) {
        favorites = favorites + (id to Mark(!isFavorite(id), now()))
        save(mine("favorites"), marks, favorites)
        scheduleSync()
    }

    fun updatePrefs(changed: Prefs) {
        prefs = changed
        save(mine("prefs"), Prefs.serializer(), changed)
    }

    fun memory(key: String) = memory[key]
    fun remember(key: String, change: (TrackMemory) -> TrackMemory) {
        memory = memory + (key to change(memory[key] ?: TrackMemory()))
        save(mine("memory"), memories, memory)
    }

    // NAS et bibliothèque

    fun password(source: Source): String = secrets.getString(source.id, "").orEmpty()
    fun source(id: String) = sources.firstOrNull { it.id == id }
    fun item(id: String?) = items.firstOrNull { it.id == id }

    fun addOrUpdate(source: Source, password: String) {
        secrets.edit().putString(source.id, password).apply()
        sources = sources.filter { it.id != source.id } + source
        save("sources", sourceList, sources)
        scan()
    }

    fun removeSource(source: Source) {
        secrets.edit().remove(source.id).apply()
        sources = sources.filter { it.id != source.id }
        save("sources", sourceList, sources)
        files = files.filter { it.sourceId != source.id }
        rebuild()
    }

    private var rescan = false

    fun scan() {
        if (scanning) {
            rescan = true
            return
        }
        scanning = true
        viewModelScope.launch {
            val errors = mutableListOf<String>()
            do {
                rescan = false
                errors.clear()
                val all = mutableListOf<VideoFile>()
                for (source in sources) {
                    val previous = files.filter { it.sourceId == source.id }
                    try {
                        val secret = password(source)
                        all += withContext(Dispatchers.IO) {
                            Nas(source, secret).use { nas ->
                                nas.videos(source, previous) { n -> viewModelScope.launch { status = "${source.name} : $n vidéos" } }
                            }
                        }
                    } catch (e: Exception) {
                        // NAS éteint : on garde ce qu'on connaissait.
                        all += previous
                        errors += "${source.name} (${e.message ?: e.javaClass.simpleName})"
                    }
                }
                files = all.filter { file -> sources.any { it.id == file.sourceId } }
                rebuild()
                enrichAll()
            } while (rescan)
            status = if (errors.isEmpty()) "" else "Injoignable : " + errors.joinToString()
            scanning = false
        }
    }

    val hiddenPaths: Set<String> get() = hidden.filterValues { it.on }.keys

    private fun rebuild() {
        val masked = hiddenPaths
        items = Library.build(files.filter { !Library.isHidden(it.path, masked) }, sources, items).map { item ->
            manual[item.id]?.let { item.copy(metadata = it).classify() } ?: item
        }
        saveCache()
    }

    private fun saveCache() {
        val text = json.encodeToString(Cache.serializer(), Cache(files, items))
        viewModelScope.launch(Dispatchers.IO) { runCatching { cacheFile.writeText(text) } }
    }

    private fun replace(item: MediaItem) {
        items = items.map { if (it.id == item.id) item else it }
    }

    private suspend fun enrichAll() {
        val ids = items.map { it.id }
        ids.forEachIndexed { n, id ->
            val item = item(id) ?: return@forEachIndexed
            status = "Affiches et informations : ${n + 1}/${ids.size}"
            val enriched = Online.enrich(item, effectiveTmdbKey)
            // Un choix manuel fait entre-temps l'emporte.
            if (manual[id] == null && enriched != item) replace(enriched)
            if (n % 20 == 19) saveCache()
        }
        saveCache()
    }

    fun chooseMetadata(chosen: Metadata, id: String) {
        val item = item(id) ?: return
        viewModelScope.launch {
            val enriched = Online.details(item.copy(metadata = chosen, episodeTitles = emptyMap(), seasons = null), effectiveTmdbKey)
            replace(enriched)
            enriched.metadata?.let {
                manual = manual + (id to it)
                save("manual", metadata, manual)
            }
            saveCache()
        }
    }

    // Masquer

    fun hide(paths: List<String>) = setHidden(paths, true)
    fun unhide(path: String) {
        setHidden(listOf(path), false)
        scan()
    }

    private fun setHidden(paths: List<String>, on: Boolean) {
        val at = now()
        hidden = hidden + paths.associate { Source.trimmed(it) to Mark(on, at) }
        save("hidden", marks, hidden)
        rebuild()
        scheduleSync()
    }

    // Lecture

    fun play(itemId: String?, entry: Entry) {
        val request = PlayRequest(itemId, entry)
        if (watch.resumePosition(entry.id) > 0) resumeChoice = request else push(Screen.Player(request))
    }

    /** Films et épisodes commencés, et épisode suivant des séries en cours. */
    val continueWatching: List<Pair<MediaItem, Entry>>
        get() = items.mapNotNull { item ->
            val (entry, date) = item.entries.mapNotNull { e -> watch.updated(e.id)?.let { e to it } }
                .maxByOrNull { it.second } ?: return@mapNotNull null
            if (watch.resumePosition(entry.id) > 0) return@mapNotNull Triple(item, entry, date)
            val next = item.entryAfter(entry.id)
            if (!watch.isWatched(entry.id) || next == null || watch.isWatched(next.id)) null else Triple(item, next, date)
        }.sortedByDescending { it.third }.map { it.first to it.second }

    // Synchronisation entre appareils

    private var syncJob: Job? = null
    private val syncLock = Mutex()

    fun setSync(enabled: Boolean) {
        syncEnabled = enabled
        store.edit().putBoolean("syncEnabled", enabled).apply()
        scheduleSync()
    }

    /** Regroupe les changements rapprochés en un seul envoi. */
    fun scheduleSync(delayMillis: Long = 2000) {
        syncJob?.cancel()
        syncJob = viewModelScope.launch {
            delay(delayMillis)
            // L'envoi lui-même n'est pas interrompu par un changement suivant.
            viewModelScope.launch { syncNow() }
        }
    }

    suspend fun syncNow() = syncLock.withLock {
        if (!syncEnabled) return@withLock
        val errors = mutableListOf<String>()
        var done = false
        for (source in sources) {
            val share = source.syncShare ?: continue
            val active = profileId
            try {
                val secret = password(source)
                val main = if (active == Profile.MAIN_ID) local(source) else SyncData()
                val shared = main.copy(profiles = profiles.ifEmpty { null }, hidden = hidden.ifEmpty { null })
                val answer = withContext(Dispatchers.IO) { Nas(source, secret).use { it.sync(share, SyncData.fileName(), shared) } }
                applyShared(answer)
                if (active != profileId) continue
                if (active == Profile.MAIN_ID) apply(answer, source) else {
                    val mine = local(source)
                    val merged = withContext(Dispatchers.IO) { Nas(source, secret).use { it.sync(share, SyncData.fileName(active), mine) } }
                    if (active == profileId) apply(merged, source)
                }
                done = true
            } catch (e: Exception) {
                errors += "${source.name} : ${e.message ?: e.javaClass.simpleName}"
            }
        }
        syncStatus = if (errors.isNotEmpty()) errors.joinToString("\n") else if (done) "Synchronisé" else ""
    }

    private fun local(source: Source) = SyncData(watch = watch.exported(source), favorites = favorites)

    private fun applyShared(data: SyncData) {
        val mergedProfiles = newest(profiles, data.profiles.orEmpty()) { it.updated }
        if (mergedProfiles != profiles) {
            val removed = mergedProfiles.values.filter { it.deleted && profiles[it.id]?.deleted == false }.map { it.id }
            profiles = mergedProfiles
            save("profiles", people, profiles)
            removed.forEach(::forget)
        }
        val mergedHidden = newest(hidden, data.hidden.orEmpty()) { it.updated }
        if (mergedHidden != hidden) {
            hidden = mergedHidden
            save("hidden", marks, hidden)
            rebuild()
        }
    }

    private fun apply(data: SyncData, source: Source) {
        // Fusion avec l'état actuel : rien de ce qui a changé pendant l'échange n'est perdu.
        val merged = watch.absorb(data.watch, source)
        if (merged != watch) updateWatch(merged, sync = false)
        val chosen = newest(favorites, data.favorites) { it.updated }
        if (chosen != favorites) {
            favorites = chosen
            save(mine("favorites"), marks, favorites)
        }
    }
}
