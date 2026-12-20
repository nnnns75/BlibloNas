package app.bliblonas.core

import kotlinx.serialization.Serializable

@Serializable
enum class Category(val label: String) {
    MOVIES("Films"), SERIES("Séries"), ANIME("Mangas"), AUTO("Automatique");

    companion object {
        val choices = listOf(MOVIES, SERIES, ANIME)
    }
}

/** Dossier à analyser : chemin complet, partage compris. */
@Serializable
data class Folder(val path: String, val category: Category)

/** Un NAS ajouté par l'utilisateur. Le mot de passe est rangé à part, chiffré. */
@Serializable
data class Source(
    val id: String,
    val name: String,
    val host: String,
    val port: Int? = null,
    val user: String = "",
    val folders: List<Folder> = emptyList(),
) {
    /** Adresse saisie ou collée, débarrassée du protocole, de l'utilisateur, du partage et du port. */
    private val pieces: List<String>
        get() {
            var address = host.trim()
            val scheme = address.indexOf("://")
            if (scheme >= 0) address = address.substring(scheme + 3)
            return address.replace('\\', '/').split('/').filter { it.isNotEmpty() }
        }

    private val authority: String get() = pieces.firstOrNull().orEmpty().substringAfterLast('@')

    val server: String
        get() = authority.split(':').let { if (it.size == 2 && it[1].toIntOrNull() != null) it[0] else authority }

    val serverPort: Int
        get() = port ?: authority.split(':').takeIf { it.size == 2 }?.get(1)?.toIntOrNull() ?: 445

    /** Dossiers d'où part l'analyse, sans ceux déjà contenus dans un autre. */
    val scanRoots: List<String>
        get() {
            val roots = mutableListOf<String>()
            for (path in folders.map { trimmed(it.path) }.sortedBy { it.length }) {
                if (roots.none { path == it || path.startsWith("$it/") }) roots += path
            }
            return roots.sorted()
        }

    /** Le dossier le plus précis l'emporte. */
    fun category(file: String): Category = folders
        .filter { file.startsWith(trimmed(it.path) + "/") }
        .maxByOrNull { trimmed(it.path).length }?.category ?: Category.AUTO

    /** Partage qui reçoit le fichier de synchronisation : le même que sur les appareils Apple. */
    val syncShare: String? get() = scanRoots.firstOrNull()?.substringBefore('/')?.takeIf { it.isNotEmpty() }

    companion object {
        fun trimmed(path: String) = path.replace('\\', '/').split('/').filter { it.isNotEmpty() }.joinToString("/")
    }
}
