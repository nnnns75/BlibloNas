package app.bliblonas.core

data class ParsedName(
    val title: String,
    val year: Int?,
    val season: Int?,
    val episode: Int?,
    val isAnime: Boolean,
)

/** Devine titre, année, saison et épisode à partir d'un chemin. */
object FilenameParser {
    private const val NOISE = "2160p|1080p|720p|576p|480p|4k|uhd|bluray|blu-ray|bd-?(?:25|50|66|100)|bdrip|brrip|webrip|web-dl|webdl|web|hdtv|dvdrip|hdrip|remux|x264|x265|h264|h265|hevc|avc|10bit|hdr|dv|aac|ac3|eac3|dts|truehd|atmos|multi|multisub|french|truefrench|vostfr|vff|vfq|vf2|vf|proper|repack|extended|remastered"

    private fun rx(pattern: String) = Regex(pattern, RegexOption.IGNORE_CASE)

    fun parse(path: String, category: Category = Category.AUTO): ParsedName {
        val animeFolder = category == Category.ANIME
        val parts = path.split('/').filter { it.isNotEmpty() }.toMutableList()
        var name = parts.removeLastOrNull() ?: path
        if (Library.isDisc(path)) {
            // Un Blu-ray en dossier porte le nom du dossier qui le contient, pas « BDMV ».
            name = parts.removeLastOrNull() ?: name
            if (name.uppercase() == "BDMV") name = parts.removeLastOrNull() ?: name
            if (rx("""^(disc|disque|cd|bd) ?\d+$""").containsMatchIn(name)) name = parts.removeLastOrNull() ?: name
        } else {
            val dot = name.lastIndexOf('.')
            if (dot >= 0 && name.length - dot <= 5) name = name.substring(0, dot)
        }
        val fansub = name.startsWith("[")
        val year = rx("""[(\[]((?:19|20)\d\d)[)\]]""").find(name)?.groupValues?.get(1)?.toInt()
        val text = name.replace(Regex("""\[[^\]]*]|\([^)]*\)"""), " ").replace(Regex("""[._\s]+"""), " ")

        var season: Int? = null
        var episode: Int? = null
        var cut: Int? = null
        fun take(pattern: String, apply: (List<String>) -> Unit) {
            if (category == Category.MOVIES || episode != null) return
            val match = rx(pattern).find(text) ?: return
            apply(match.groupValues.drop(1))
            cut = match.range.first
        }
        take("""\bS(\d{1,2}) ?E(\d{1,4})""") { season = it[0].toInt(); episode = it[1].toInt() }
        take("""\b(\d{1,2})x(\d{2,3})\b""") { season = it[0].toInt(); episode = it[1].toInt() }
        take("""\bS(\d{1,2}) *- *(\d{1,4})\b""") { season = it[0].toInt(); episode = it[1].toInt() }
        take("""\b(?:episode|épisode|ep) ?(\d{1,4})\b""") { episode = it[0].toInt() }
        take(""" - (\d{1,4})(?:v\d)?\b""") { episode = it[0].toInt() }

        val folderSeason = parts.lastOrNull()?.let { rx("""^(?:saison|season|s) ?0*(\d{1,2})$""").find(it) }
            ?.groupValues?.get(1)?.toInt()
        if (folderSeason != null || animeFolder || category == Category.SERIES) {
            // Dans un dossier de saison, de séries ou de mangas, un numéro nu désigne l'épisode.
            take("""^ *(\d{1,4})\b""") { episode = it[0].toInt() }
            if (animeFolder || category == Category.SERIES) take(""" (\d{1,4}) *$""") { episode = it[0].toInt() }
        }
        if (episode != null && season == null) season = folderSeason

        var title = cut?.let { text.substring(0, it) } ?: text
        var movieYear = year
        rx("""(?<=\S )($NOISE)\b.*$""").find(title)?.let { title = title.removeRange(it.range) }
        if (movieYear == null) {
            Regex("""(?<=\S )(19|20)\d\d\b *$""").find(title)?.let {
                movieYear = it.value.trim().toInt()
                title = title.removeRange(it.range)
            }
        }
        title = clean(title)

        if (episode != null) {
            val folders = parts.toMutableList()
            if (folderSeason != null) folders.removeAt(folders.lastIndex)
            val folder = folders.lastOrNull()
            // Le dossier de la série fait foi quand le nom du fichier ne donne pas de titre.
            if (folder != null && (title.isEmpty() || folderSeason != null)) {
                title = clean(folder.replace(Regex("[._]+"), " "))
            }
        }
        if (title.isEmpty()) title = name
        return ParsedName(title, movieYear, season, episode, animeFolder || fansub)
    }

    private fun clean(s: String) = s.replace(Regex("""\s+"""), " ").trim(' ', '-', '–')
}
