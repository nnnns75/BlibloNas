package app.bliblonas.core

import java.net.URLEncoder
import kotlinx.serialization.json.*

/** Requête HTTP préparée ; l'application l'exécute. */
data class Request(val url: String, val headers: Map<String, String> = emptyMap(), val body: String? = null)

private fun url(base: String, query: Map<String, String>) = base + "?" +
    query.toSortedMap().entries.joinToString("&") { "${it.key}=${URLEncoder.encode(it.value, "UTF-8")}" }

private fun parse(data: String) = Json.parseToJsonElement(data).jsonObject
private fun JsonElement?.obj() = this as? JsonObject
private fun JsonElement?.list(): List<JsonElement> = (this as? JsonArray) ?: emptyList()
private fun JsonElement?.text(): String? = (this as? JsonPrimitive)?.contentOrNull
private fun JsonElement?.int(): Int? = (this as? JsonPrimitive)?.intOrNull

object TMDB {
    private const val API = "https://api.themoviedb.org/3/"

    /** Accepte la clé courte (v3) comme le jeton d'accès (v4). */
    private fun request(path: String, query: Map<String, String>, key: String): Request {
        val token = key.startsWith("eyJ")
        val all = query + ("language" to "fr-FR") + if (token) emptyMap() else mapOf("api_key" to key)
        return Request(url(API + path, all), if (token) mapOf("Authorization" to "Bearer $key") else emptyMap())
    }

    fun search(title: String, movie: Boolean, year: Int?, key: String): Request {
        val query = mutableMapOf("query" to title)
        if (year != null) query[if (movie) "year" else "first_air_date_year"] = year.toString()
        return request(if (movie) "search/movie" else "search/tv", query, key)
    }

    fun details(id: Int, movie: Boolean, key: String) =
        request("${if (movie) "movie" else "tv"}/$id", mapOf("append_to_response" to "credits"), key)

    fun season(id: Int, number: Int, key: String) = request("tv/$id/season/$number", emptyMap(), key)

    private fun image(path: String?, size: String) = path?.let { "https://image.tmdb.org/t/p/$size$it" }

    private fun metadata(r: JsonObject): Metadata {
        val date = r["release_date"].text() ?: r["first_air_date"].text() ?: ""
        return Metadata(
            r["title"].text() ?: r["name"].text() ?: "", r["overview"].text() ?: "",
            image(r["poster_path"].text(), "w500"), image(r["backdrop_path"].text(), "w1280"),
            date.take(4).toIntOrNull(), r["id"].int(),
        )
    }

    fun candidates(data: String) = parse(data)["results"].list().mapNotNull { it.obj() }.map(::metadata)

    fun best(data: String, title: String, year: Int?): Metadata? {
        val results = parse(data)["results"].list().mapNotNull { it.obj() }
        val wanted = Library.normalize(title)
        fun score(r: JsonObject): Int {
            val names = listOf("title", "name", "original_title", "original_name").mapNotNull { r[it].text() }
            val date = r["release_date"].text() ?: r["first_air_date"].text() ?: ""
            return (if (names.any { Library.normalize(it) == wanted }) 2 else 0) +
                (if (year != null && date.take(4).toIntOrNull() == year) 1 else 0)
        }
        // À score égal, le classement de TMDB (popularité) départage : maxByOrNull garde le premier.
        return results.maxByOrNull(::score)?.let(::metadata)
    }

    data class Details(val metadata: Metadata, val seasons: List<SeasonInfo>)

    /** Complète les informations d'un titre déjà trouvé. */
    fun details(data: String, base: Metadata): Details {
        val show = parse(data)
        val genres = show["genres"].list().mapNotNull { it.obj() }
        val cast = show["credits"].obj()?.get("cast").list().take(10).mapNotNull { it.obj() }.map {
            val name = it["name"].text().orEmpty()
            it["character"].text()?.takeIf(String::isNotEmpty)?.let { role -> "$name ($role)" } ?: name
        }
        val seasons = show["seasons"].list().mapNotNull { it.obj() }.mapNotNull {
            SeasonInfo(it["season_number"].int() ?: return@mapNotNull null, it["episode_count"].int() ?: 0)
        }
        return Details(
            base.copy(
                genres = genres.mapNotNull { it["name"].text() }, cast = cast,
                collection = show["belongs_to_collection"].obj()?.get("name").text(),
                japaneseAnimation = show["original_language"].text() == "ja" && genres.any { it["id"].int() == 16 },
            ),
            seasons,
        )
    }

    fun episodeTitles(data: String): Map<Int, String> = parse(data)["episodes"].list().mapNotNull { it.obj() }
        .mapNotNull { (it["episode_number"].int() ?: return@mapNotNull null) to it["name"].text().orEmpty() }.toMap()
}

object AniList {
    fun search(title: String): Request {
        val query = "query(\$s:String){Page(perPage:5){media(search:\$s,type:ANIME){title{romaji english}coverImage{extraLarge}bannerImage description(asHtml:false)startDate{year}}}}"
        val body = buildJsonObject { put("query", query); putJsonObject("variables") { put("s", title) } }.toString()
        return Request("https://graphql.anilist.co", mapOf("Content-Type" to "application/json"), body)
    }

    fun candidates(data: String): List<Metadata> =
        parse(data)["data"].obj()?.get("Page").obj()?.get("media").list().mapNotNull { it.obj() }.map { m ->
            val title = m["title"].obj()
            val overview = m["description"].text().orEmpty().replace("<br>", "\n").replace(Regex("<[^>]+>"), "")
            Metadata(
                title?.get("english").text() ?: title?.get("romaji").text() ?: "", overview,
                m["coverImage"].obj()?.get("extraLarge").text(), m["bannerImage"].text(),
                m["startDate"].obj()?.get("year").int(),
            )
        }
}

data class SubtitleResult(val fileId: Int, val release: String, val downloads: Int)

object OpenSubtitles {
    private const val API = "https://api.opensubtitles.com/api/v1/"

    private fun headers(key: String) =
        mapOf("Api-Key" to key, "User-Agent" to "BlibloNas v1.0", "Accept" to "application/json")

    fun search(title: String, season: Int?, episode: Int?, language: String, key: String): Request {
        // Le service demande des paramètres triés et en minuscules.
        val query = mutableMapOf("query" to title.lowercase(), "languages" to language)
        if (season != null) query["season_number"] = season.toString()
        if (episode != null) query["episode_number"] = episode.toString()
        return Request(url(API + "subtitles", query), headers(key))
    }

    fun download(fileId: Int, key: String) =
        Request(API + "download", headers(key) + ("Content-Type" to "application/json"), "{\"file_id\":$fileId}")

    fun results(data: String): List<SubtitleResult> = parse(data)["data"].list().mapNotNull { item ->
        val a = item.obj()?.get("attributes").obj() ?: return@mapNotNull null
        val id = a["files"].list().firstOrNull().obj()?.get("file_id").int() ?: return@mapNotNull null
        SubtitleResult(id, a["release"].text() ?: "Sous-titres", a["download_count"].int() ?: 0)
    }

    fun link(data: String): String? = parse(data)["link"].text()
}
