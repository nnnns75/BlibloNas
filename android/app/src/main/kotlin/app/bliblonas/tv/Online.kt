package app.bliblonas.tv

import app.bliblonas.core.*
import java.net.HttpURLConnection
import java.net.URL
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Affiches et résumés : TMDB, puis AniList pour les animés. */
object Online {
    suspend fun bytes(request: Request): ByteArray = withContext(Dispatchers.IO) {
        val connection = URL(request.url).openConnection() as HttpURLConnection
        connection.connectTimeout = 15000
        connection.readTimeout = 20000
        request.headers.forEach { (name, value) -> connection.setRequestProperty(name, value) }
        request.body?.let { body ->
            connection.requestMethod = "POST"
            connection.doOutput = true
            connection.outputStream.use { it.write(body.toByteArray()) }
        }
        try {
            check(connection.responseCode in 200..299) { "réponse ${connection.responseCode}" }
            connection.inputStream.use { it.readBytes() }
        } finally {
            connection.disconnect()
        }
    }

    private suspend fun text(request: Request) = bytes(request).decodeToString()

    suspend fun enrich(item: MediaItem, key: String): MediaItem {
        var found = item.metadata
        if (found == null) {
            if (key.isNotEmpty()) {
                found = runCatching {
                    TMDB.best(text(TMDB.search(item.title, !item.isEpisodic, item.year, key)), item.title, item.year)
                }.getOrNull()
            }
            if (found == null && item.kind == MediaKind.ANIME) {
                found = runCatching { AniList.candidates(text(AniList.search(item.title))).firstOrNull() }.getOrNull()
            }
        }
        return details(item.copy(metadata = found), key)
    }

    /** Genres, distribution, saisons et titres d'épisodes. */
    suspend fun details(item: MediaItem, key: String): MediaItem {
        var result = item
        val metadata = result.metadata ?: return result
        val id = metadata.tmdbId
        if (key.isEmpty() || id == null) return result
        if (metadata.genres == null) {
            runCatching { TMDB.details(text(TMDB.details(id, !result.isEpisodic, key)), metadata) }.getOrNull()?.let {
                result = result.copy(metadata = it.metadata, seasons = it.seasons.ifEmpty { result.seasons }).classify()
            }
        }
        if (!result.isEpisodic) return result
        for (season in result.entries.map { result.numbering(it).first }.toSet()) {
            if (result.episodeTitles.keys.any { it.startsWith("$season-") }) continue
            runCatching { TMDB.episodeTitles(text(TMDB.season(id, season, key))) }.getOrNull()?.let { titles ->
                result = result.copy(episodeTitles = result.episodeTitles + titles.mapKeys { "$season-${it.key}" })
            }
        }
        return result
    }

    suspend fun candidates(title: String, item: MediaItem, key: String): List<Metadata> {
        var found = emptyList<Metadata>()
        if (key.isNotEmpty()) {
            found = runCatching { TMDB.candidates(text(TMDB.search(title, !item.isEpisodic, null, key))) }.getOrDefault(emptyList())
        }
        if (item.kind == MediaKind.ANIME) {
            found = found + runCatching { AniList.candidates(text(AniList.search(title))) }.getOrDefault(emptyList())
        }
        return found
    }
}

fun episodeLabel(item: MediaItem, entry: Entry): String {
    if (entry.episode == null) return item.displayTitle
    val (season, episode) = item.numbering(entry)
    val title = item.episodeTitles["$season-$episode"].orEmpty()
    return "S$season · É$episode" + if (title.isEmpty()) "" else " · $title"
}
