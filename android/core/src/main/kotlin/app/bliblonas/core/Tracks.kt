package app.bliblonas.core

import kotlinx.serialization.Serializable

data class Track(val index: Int, val name: String)

@Serializable
enum class Language(val label: String, val code: String, private val aliases: Set<String>) {
    ORIGINAL("Piste d'origine", "", emptySet()),
    FRENCH("Français", "fr", setOf("french", "français", "francais", "fr", "fre", "fra", "vf", "vff", "vfq", "vostfr")),
    ENGLISH("Anglais", "en", setOf("english", "anglais", "en", "eng")),
    JAPANESE("Japonais", "ja", setOf("japanese", "japonais", "ja", "jpn", "jap", "日本語")),
    SPANISH("Espagnol", "es", setOf("spanish", "español", "espagnol", "es", "spa")),
    GERMAN("Allemand", "de", setOf("german", "deutsch", "allemand", "de", "ger", "deu")),
    ITALIAN("Italien", "it", setOf("italian", "italiano", "italien", "it", "ita")),
    KOREAN("Coréen", "ko", setOf("korean", "coréen", "ko", "kor"));

    fun matches(name: String): Boolean {
        val lower = name.lowercase()
        // Nom de fichier du type « film.de ».
        if (code.isNotEmpty() && lower.endsWith(".$code")) return true
        // Ces codes sont aussi des mots courants.
        val words = lower.split(Regex("""[^\p{L}]+""")).toSet()
        return aliases.any { it !in setOf("de", "en", "es", "it") && it in words }
    }
}

@Serializable
enum class SubtitleMode(val label: String) { ALWAYS("Toujours"), FORCED_ONLY("Forcés seulement"), OFF("Aucun") }

object TrackChooser {
    /** `null` : ne rien changer. */
    fun audio(tracks: List<Track>, language: Language): Int? =
        tracks.firstOrNull { it.index >= 0 && language.matches(it.name) }?.index

    /** `-1` désactive les sous-titres, `null` ne change rien. */
    fun subtitle(tracks: List<Track>, language: Language, mode: SubtitleMode): Int? {
        if (mode == SubtitleMode.OFF) return -1
        val matching = tracks.filter { it.index >= 0 && language.matches(it.name) }
        val (forced, full) = matching.partition { "forc" in it.name.lowercase() }
        if (mode == SubtitleMode.FORCED_ONLY) return forced.firstOrNull()?.index ?: -1
        return (full.firstOrNull() ?: matching.firstOrNull())?.index
    }
}

object Playback {
    /** VLC signale de la même façon la fin d'une vidéo et une coupure réseau. */
    fun isRealEnd(position: Double, duration: Double) =
        duration <= 0 || position >= duration - 90 || position / duration >= 0.92
}
