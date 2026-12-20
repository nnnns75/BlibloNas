package app.bliblonas.core

import java.text.Normalizer
import java.util.Locale
import kotlinx.serialization.Serializable

/** `path` est le chemin complet dans le NAS, partage compris. */
@Serializable
data class VideoFile(
    val sourceId: String,
    val path: String,
    val subtitles: List<String> = emptyList(),
    val addedAt: Long = 0,
) {
    val id: String get() = "$sourceId/$path"
    val name: String get() = path.substringAfterLast('/')
}

@Serializable
data class Entry(val file: VideoFile, val season: Int? = null, val episode: Int? = null) {
    val id: String get() = file.id
}

@Serializable
data class Metadata(
    val title: String,
    val overview: String = "",
    val poster: String? = null,
    val backdrop: String? = null,
    val year: Int? = null,
    val tmdbId: Int? = null,
    val genres: List<String>? = null,
    val cast: List<String>? = null,
    val collection: String? = null,
    val japaneseAnimation: Boolean? = null,
)

@Serializable
enum class MediaKind { MOVIE, SERIES, ANIME }

@Serializable
data class SeasonInfo(val number: Int, val episodes: Int)

@Serializable
data class MediaItem(
    /** Identique à celui de l'application Apple : la liste « Ma liste » est partagée. */
    val id: String,
    val kind: MediaKind,
    val title: String,
    val year: Int? = null,
    val entries: List<Entry> = emptyList(),
    val metadata: Metadata? = null,
    val episodeTitles: Map<String, String> = emptyMap(),
    val seasons: List<SeasonInfo>? = null,
    val fixedKind: Boolean = false,
) {
    val displayTitle: String get() = metadata?.title?.takeIf { it.isNotEmpty() } ?: title
    val displayYear: Int? get() = metadata?.year ?: year
    val addedAt: Long get() = entries.maxOfOrNull { it.file.addedAt } ?: 0
    val isEpisodic: Boolean get() = entries.any { it.episode != null }

    fun numbering(entry: Entry): Pair<Int, Int> {
        val episode = entry.episode ?: 0
        entry.season?.let { return it to episode }
        return seasons?.let { Library.locate(episode, it) } ?: (1 to episode)
    }

    fun classify(): MediaItem =
        if (!fixedKind && metadata?.japaneseAnimation == true) copy(kind = MediaKind.ANIME) else this

    fun entryAfter(id: String): Entry? {
        val i = entries.indexOfFirst { it.id == id }
        if (!isEpisodic || i < 0) return null
        // Une autre copie du même épisode n'est pas l'épisode suivant.
        val current = numbering(entries[i])
        return entries.drop(i + 1).firstOrNull { numbering(it) != current }
    }

    fun upNext(watch: WatchStore): Entry? = entries.firstOrNull { !watch.isWatched(it.id) } ?: entries.firstOrNull()
}

data class Saga(val name: String, val movies: List<MediaItem>)

object Library {
    private val videoExtensions = setOf("mkv", "mp4", "m4v", "avi", "mov", "ts", "m2ts", "wmv", "mpg", "mpeg", "flv", "webm", "ogm", "iso")
    private val subtitleExtensions = setOf("srt", "ass", "ssa", "vtt", "sub")

    private fun extension(name: String) = name.substringAfterLast('.', "").lowercase()

    fun isVideo(name: String) = extension(name) in videoExtensions

    /** Dossiers techniques (corbeille et vignettes QNAP, fichiers cachés). */
    fun isJunk(name: String) = name.startsWith(".") || name.startsWith("@")

    fun subtitles(video: String, names: List<String>): List<String> {
        val stem = video.substringBeforeLast('.') + "."
        return names.filter { it.startsWith(stem) && extension(it) in subtitleExtensions }
    }

    fun normalize(s: String): String = Normalizer.normalize(s, Normalizer.Form.NFD)
        .replace(Regex("""\p{Mn}+"""), "")
        .lowercase(Locale.FRENCH)
        .split(Regex("""[^\p{L}\p{M}\p{N}]+"""))
        .filter { it.isNotEmpty() }
        .joinToString(" ")

    fun isDisc(path: String): Boolean {
        val last = path.substringAfterLast('/').uppercase()
        return last == "BDMV" || last == "INDEX.BDMV"
    }

    fun streamFolder(disc: String): String {
        val parts = disc.split('/').filter { it.isNotEmpty() }.toMutableList()
        if (parts.lastOrNull()?.uppercase() == "INDEX.BDMV") parts.removeAt(parts.lastIndex)
        return (parts + "STREAM").joinToString("/")
    }

    fun isHidden(path: String, hidden: Set<String>) = hidden.any { path == it || path.startsWith("$it/") }

    fun build(files: List<VideoFile>, sources: List<Source>, previous: List<MediaItem>): List<MediaItem> {
        val old = previous.associateBy { it.id }
        val bySource = sources.associateBy { it.id }
        val items = LinkedHashMap<String, MediaItem>()
        for (file in files) {
            val category = bySource[file.sourceId]?.category(file.path) ?: Category.AUTO
            val p = FilenameParser.parse(file.path, category)
            val kind = when (category) {
                Category.MOVIES -> MediaKind.MOVIE
                Category.SERIES -> MediaKind.SERIES
                Category.ANIME -> MediaKind.ANIME
                Category.AUTO -> if (p.isAnime) MediaKind.ANIME else if (p.episode != null) MediaKind.SERIES else MediaKind.MOVIE
            }
            var key = "${kind.name.lowercase()}:${normalize(p.title)}"
            if (p.episode == null) key += ":${p.year ?: 0}"
            val item = items[key] ?: MediaItem(
                key, kind, p.title, p.year, metadata = old[key]?.metadata,
                episodeTitles = old[key]?.episodeTitles.orEmpty(), seasons = old[key]?.seasons,
            )
            items[key] = item.copy(
                entries = item.entries + Entry(file, p.season, p.episode),
                fixedKind = item.fixedKind || category != Category.AUTO,
            )
        }
        return items.values.map { item ->
            item.copy(entries = item.entries.sortedWith(compareBy({ it.season ?: 1 }, { it.episode ?: 0 }, { it.file.path })))
                .classify()
        }.sortedBy { normalize(it.title) }
    }

    /** Ajoute aux fichiers trouvés ceux des dossiers devenus illisibles pendant l'analyse. */
    fun merge(scanned: List<VideoFile>, previous: List<VideoFile>, failed: List<String>): List<VideoFile> {
        val found = scanned.mapTo(HashSet()) { it.id }
        return scanned + previous.filter { file -> file.id !in found && failed.any { file.path.startsWith("$it/") } }
    }

    /** Films qui se suivent : au moins deux titres d'une même collection, par année. */
    fun sagas(items: List<MediaItem>): List<Saga> = items
        .filter { it.kind == MediaKind.MOVIE && it.metadata?.collection != null }
        .groupBy { it.metadata!!.collection!! }
        .filter { it.value.size > 1 }
        .map { Saga(it.key, it.value.sortedBy { m -> m.displayYear ?: 0 }) }
        .sortedBy { normalize(it.name) }

    /** Convertit une numérotation continue (épisode 27) en saison et épisode. */
    fun locate(absolute: Int, seasons: List<SeasonInfo>): Pair<Int, Int>? {
        var left = absolute
        for (s in seasons.filter { it.number > 0 }.sortedBy { it.number }) {
            if (left <= s.episodes) return s.number to left
            left -= s.episodes
        }
        return null
    }

    /** Le film principal d'un disque est le plus gros clip. */
    fun mainClip(clips: List<Pair<String, Long>>): String? = clips.filter { it.second > 0 }.maxByOrNull { it.second }?.first
}
