package app.bliblonas.tv

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.tv.material3.*
import app.bliblonas.core.*
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

private val margin = 48.dp

@Composable
private fun Line(text: String, detail: String = "", modifier: Modifier = Modifier, onLong: (() -> Unit)? = null, onClick: () -> Unit) {
    Surface(onClick = onClick, onLongClick = onLong, modifier = modifier.fillMaxWidth(),
        colors = ClickableSurfaceDefaults.colors(containerColor = Soft, contentColor = Color.White)) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 10.dp)) {
            Text(text, maxLines = 2)
            if (detail.isNotEmpty()) Text(detail, style = MaterialTheme.typography.labelSmall)
        }
    }
}

@Composable
private fun Page(
    state: androidx.compose.foundation.lazy.LazyListState = androidx.compose.foundation.lazy.rememberLazyListState(),
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit,
) {
    LazyColumn(Modifier.fillMaxSize(), state = state, contentPadding = PaddingValues(horizontal = margin, vertical = 24.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp), content = content)
}

@Composable
fun SourcesScreen(model: AppModel) {
    Page {
        model.sources.forEach { source ->
            item { Title(source.name) }
            items(source.folders) { folder ->
                Line("📁 ${folder.path}", folder.category.label) { model.push(Screen.Browse(source.id, folder.path)) }
            }
            item { Choice("Modifier « ${source.name} »") { model.push(Screen.EditSource(source.id)) } }
        }
        item { Choice("Ajouter un NAS") { model.push(Screen.EditSource(null)) } }
    }
}

/** Contenu d'un dossier, en vignettes illustrées ou en liste. */
@Composable
fun BrowseScreen(model: AppModel, sourceId: String, folder: String) {
    val source = model.source(sourceId) ?: return
    var entries by remember { mutableStateOf<List<NasEntry>?>(null) }
    var error by remember { mutableStateOf("") }
    var grid by remember { mutableStateOf(true) }
    var menu by remember { mutableStateOf<NasEntry?>(null) }
    LaunchedEffect(Unit) {
        try {
            val password = model.password(source)
            entries = withContext(Dispatchers.IO) { Nas(source, password).use { it.list(folder) } }
        } catch (e: Exception) {
            error = "Connexion impossible : ${e.message}"
        }
    }
    val hidden = model.hiddenPaths
    val visible = entries.orEmpty().filter {
        (it.isDirectory || Library.isVideo(it.name) || Library.isDisc(it.name)) && !Library.isJunk(it.name) &&
            !Library.isHidden("$folder/${it.name}", hidden)
    }

    // Titre de la bibliothèque pour chaque fichier et chaque sous-dossier direct.
    val index = HashMap<String, Pair<MediaItem, Entry>>()
    for (item in model.items) {
        for (e in item.entries) {
            if (e.file.sourceId == sourceId && e.file.path.startsWith("$folder/")) {
                index[e.file.path.removePrefix("$folder/").substringBefore('/')] = item to e
            }
        }
    }

    fun open(entry: NasEntry) {
        val path = "$folder/${entry.name}"
        if (entry.isDirectory && !Library.isDisc(entry.name)) {
            model.push(Screen.Browse(sourceId, path))
        } else {
            val match = index[entry.name]
            if (match != null) model.play(match.first.id, match.second) else {
                val subtitles = Library.subtitles(entry.name, entries.orEmpty().map { it.name })
                model.play(null, Entry(VideoFile(sourceId, path, subtitles, System.currentTimeMillis())))
            }
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal = margin, vertical = 16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Choice(if (grid) "Voir en liste" else "Voir en affiches", Modifier.initialFocus()) { grid = !grid }
            Title(folder.substringAfterLast('/'))
        }
        if (entries == null) Box(Modifier.padding(horizontal = margin)) { Hint(error.ifEmpty { "Connexion…" }) }
        if (grid) {
            LazyVerticalGrid(GridCells.Adaptive(130.dp), contentPadding = PaddingValues(horizontal = margin, vertical = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(18.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                items(visible, key = { it.name }) { entry ->
                    val match = index[entry.name]
                    val disc = Library.isDisc(entry.name)
                    val isFolder = entry.isDirectory && !disc
                    val title = if (isFolder) entry.name else match?.let { episodeLabel(it.first, it.second) } ?: if (disc) "Blu-ray" else entry.name
                    val id = match?.second?.id ?: "$sourceId/$folder/${entry.name}"
                    PosterCard(title, if (isFolder) "" else if (disc) "Lire le Blu-ray" else entry.name, match?.first?.metadata?.poster,
                        symbol = if (isFolder) "📁" else if (disc) "💿" else "🎬",
                        progress = if (isFolder) 0.0 else model.watch.progress(id),
                        watched = !isFolder && model.watch.isWatched(id), onLong = { menu = entry }) { open(entry) }
                }
            }
        } else {
            Page {
                items(visible, key = { it.name }) { entry ->
                    val icon = if (Library.isDisc(entry.name)) "💿" else if (entry.isDirectory) "📁" else "▶"
                    Line("$icon ${entry.name}", index[entry.name]?.takeIf { !entry.isDirectory }?.first?.displayTitle.orEmpty(),
                        onLong = { menu = entry }) { open(entry) }
                }
            }
        }
    }
    menu?.let { entry ->
        val path = "$folder/${entry.name}"
        val id = index[entry.name]?.second?.id ?: "$sourceId/$path"
        val actions = mutableListOf<Pair<String, () -> Unit>>()
        if (!entry.isDirectory) {
            val watched = model.watch.isWatched(id)
            actions += (if (watched) "Marquer non vu" else "Marquer vu") to { model.setWatched(listOf(id), !watched) }
        }
        actions += "Masquer" to { model.hide(listOf(path)) }
        Menu(entry.name, actions) { menu = null }
    }
}

@Composable
fun SettingsScreen(model: AppModel) {
    val prefs = model.prefs
    var tmdb by remember { mutableStateOf(model.tmdbKey) }
    var subtitles by remember { mutableStateOf(model.subtitlesKey) }

    fun <T> next(all: List<T>, current: T) = all[(all.indexOf(current) + 1) % all.size]
    fun yes(value: Boolean) = if (value) "Oui" else "Non"
    val sizes = mapOf(20 to "Petite", 16 to "Normale", 12 to "Grande", 9 to "Très grande")
    val colorNames = mapOf(16_777_215 to "Blanc", 16_776_960 to "Jaune", 12_632_256 to "Gris")
    val languages = Language.entries.toList()
    val modes = SubtitleMode.entries.toList()
    val skips = listOf(10, 15, 30, 60)

    Page {
        item { Title("Profil") }
        item { Line(model.profile.name, "Changer de profil") { model.choosingProfile = true } }
        item { Title("Dossiers du NAS") }
        items(model.sources) { source -> Line(source.name, "${source.folders.size} dossier(s)") { model.push(Screen.EditSource(source.id)) } }
        item { Line("Ajouter un NAS") { model.push(Screen.EditSource(null)) } }
        item { Line(if (model.scanning) "Analyse en cours…" else "Actualiser la bibliothèque", model.status) { model.scan() } }
        item { Line("Éléments masqués (${model.hiddenPaths.size})", "Appui long sur un titre ou un fichier → « Masquer »") { model.push(Screen.Hidden) } }
        item { Title("Synchronisation entre appareils") }
        item { Line("Activée : ${yes(model.syncEnabled)}", "Par un fichier caché sur le NAS, partagé avec les appareils Apple") { model.setSync(!model.syncEnabled) } }
        item { Line("Synchroniser maintenant", model.syncStatus) { model.scheduleSync(0) } }
        item { Title("Langues — films et séries") }
        item { Line("Audio : ${prefs.audio.label}") { model.updatePrefs(prefs.copy(audio = next(languages, prefs.audio))) } }
        item { Line("Sous-titres : ${prefs.subtitles.label}") { model.updatePrefs(prefs.copy(subtitles = next(languages, prefs.subtitles))) } }
        item { Line("Afficher les sous-titres : ${prefs.mode.label}") { model.updatePrefs(prefs.copy(mode = next(modes, prefs.mode))) } }
        item { Title("Langues — mangas") }
        item { Line("Audio : ${prefs.animeAudio.label}") { model.updatePrefs(prefs.copy(animeAudio = next(languages, prefs.animeAudio))) } }
        item { Line("Sous-titres : ${prefs.animeSubtitles.label}") { model.updatePrefs(prefs.copy(animeSubtitles = next(languages, prefs.animeSubtitles))) } }
        item { Line("Afficher les sous-titres : ${prefs.animeMode.label}") { model.updatePrefs(prefs.copy(animeMode = next(modes, prefs.animeMode))) } }
        item { Title("Apparence des sous-titres") }
        item { Line("Taille : ${sizes[prefs.subtitleSize]}") { model.updatePrefs(prefs.copy(subtitleSize = next(sizes.keys.toList(), prefs.subtitleSize))) } }
        item { Line("Couleur : ${colorNames[prefs.subtitleColor]}") { model.updatePrefs(prefs.copy(subtitleColor = next(colorNames.keys.toList(), prefs.subtitleColor))) } }
        item { Line("Fond noir derrière le texte : ${yes(prefs.subtitleBackground)}") { model.updatePrefs(prefs.copy(subtitleBackground = !prefs.subtitleBackground)) } }
        item { Title("Lecture") }
        item { Line("Épisode suivant automatique : ${yes(prefs.autoNext)}") { model.updatePrefs(prefs.copy(autoNext = !prefs.autoNext)) } }
        item { Line("Retour rapide : ${prefs.skipBack} s") { model.updatePrefs(prefs.copy(skipBack = next(skips, prefs.skipBack))) } }
        item { Line("Avance rapide : ${prefs.skipForward} s") { model.updatePrefs(prefs.copy(skipForward = next(skips, prefs.skipForward))) } }
        item { Title("Services en ligne") }
        item { Field("Clé TMDB (affiches en français)", tmdb, { tmdb = it; model.setKeys(it, subtitles) }, secret = true) }
        item { Field("Clé OpenSubtitles", subtitles, { subtitles = it; model.setKeys(tmdb, it) }, secret = true) }
        item { Hint("Ce produit utilise l’API TMDB mais n’est ni approuvé ni certifié par TMDB.") }
    }
}

@Composable
fun HiddenScreen(model: AppModel) {
    Page {
        item { Title("Masqués") }
        if (model.hiddenPaths.isEmpty()) item { Choice("Rien n’est masqué.", Modifier.initialFocus()) { model.pop() } }
        val paths = model.hiddenPaths.sorted()
        items(paths, key = { it }) { path ->
            Line(path, "Réafficher", if (path == paths.first()) Modifier.initialFocus() else Modifier) { model.unhide(path) }
        }
    }
}

/** NAS annoncés sur le réseau local (service SMB). */
@Composable
private fun discovered(): List<Pair<String, String>> {
    val context = LocalContext.current
    val found = remember { mutableStateMapOf<String, String>() }
    DisposableEffect(Unit) {
        val manager = context.getSystemService(Context.NSD_SERVICE) as NsdManager
        val listener = object : NsdManager.DiscoveryListener {
            override fun onServiceFound(service: NsdServiceInfo) {
                @Suppress("DEPRECATION")
                manager.resolveService(service, object : NsdManager.ResolveListener {
                    override fun onResolveFailed(info: NsdServiceInfo, error: Int) {}
                    override fun onServiceResolved(info: NsdServiceInfo) {
                        info.host?.hostAddress?.let { found[info.serviceName] = it }
                    }
                })
            }
            override fun onServiceLost(service: NsdServiceInfo) { found.remove(service.serviceName) }
            override fun onDiscoveryStarted(type: String) {}
            override fun onDiscoveryStopped(type: String) {}
            override fun onStartDiscoveryFailed(type: String, error: Int) {}
            override fun onStopDiscoveryFailed(type: String, error: Int) {}
        }
        runCatching { manager.discoverServices("_smb._tcp", NsdManager.PROTOCOL_DNS_SD, listener) }
        onDispose { runCatching { manager.stopServiceDiscovery(listener) } }
    }
    return found.toList()
}

/** Saisie en cours, conservée pendant qu'on parcourt le NAS. */
object Draft {
    var key: String? = null
    var source by mutableStateOf(Source("", "", ""))
    var password by mutableStateOf("")

    fun start(model: AppModel, sourceId: String?) {
        val wanted = sourceId ?: "new:${model.sources.size}"
        if (key == wanted) return
        key = wanted
        val existing = sourceId?.let(model::source)
        source = existing ?: Source(UUID.randomUUID().toString().uppercase(), "", "")
        password = existing?.let(model::password).orEmpty()
    }
}

@Composable
fun SourceEditor(model: AppModel, sourceId: String?) {
    remember { Draft.start(model, sourceId) }
    val source = Draft.source
    val existing = sourceId?.let(model::source)
    val servers = discovered()
    // De retour du choix d'un dossier, on arrive sur « Enregistrer » sans rouvrir le clavier.
    val ready = remember { source.host.isNotBlank() && source.folders.isNotEmpty() }
    val list = androidx.compose.foundation.lazy.rememberLazyListState()
    LaunchedEffect(Unit) { if (ready) list.scrollToItem(Int.MAX_VALUE / 2) }
    Page(list) {
        item { Title(if (existing == null) "Nouveau NAS" else "Modifier") }
        item { Hint(if (servers.isEmpty()) "Recherche des NAS du réseau… sinon, saisissez l’adresse." else "Détectés sur votre réseau :") }
        items(servers) { (name, host) ->
            Line(name, host) { Draft.source = source.copy(host = host, name = source.name.ifEmpty { name }) }
        }
        item { Field("Adresse du NAS (ex. 192.168.1.10)", source.host, { Draft.source = source.copy(host = it) }, if (ready) Modifier else Modifier.initialFocus()) }
        item { Field("Utilisateur (vide = invité)", source.user, { Draft.source = source.copy(user = it) }) }
        item { Field("Mot de passe", Draft.password, { Draft.password = it }, secret = true) }
        item { Field("Nom affiché", source.name, { Draft.source = source.copy(name = it) }) }
        item { Title("Dossiers à analyser") }
        items(source.folders) { folder ->
            Line(folder.path, "${folder.category.label} · appuyer pour retirer") {
                Draft.source = source.copy(folders = source.folders - folder)
            }
        }
        items(Category.choices) { category ->
            Choice("Ajouter un dossier : ${category.label}") {
                if (source.host.isNotBlank()) model.push(Screen.PickFolder(category, ""))
            }
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Choice("Enregistrer et analyser", if (ready) Modifier.initialFocus() else Modifier, selected = true) {
                    if (source.folders.isNotEmpty()) {
                        model.addOrUpdate(source.copy(name = source.name.ifBlank { "NAS" }), Draft.password)
                        Draft.key = null
                        model.pop()
                    }
                }
                if (existing != null) Choice("Supprimer ce NAS") {
                    model.removeSource(existing)
                    Draft.key = null
                    model.pop()
                }
            }
        }
        if (source.folders.isEmpty()) item { Hint("Ajoutez au moins un dossier pour enregistrer.") }
    }
}

@Composable
fun FolderPicker(model: AppModel, category: Category, folder: String) {
    var entries by remember { mutableStateOf<List<NasEntry>?>(null) }
    var message by remember { mutableStateOf("Connexion…") }
    LaunchedEffect(Unit) {
        delay(50)
        try {
            val source = Draft.source
            val password = Draft.password
            entries = withContext(Dispatchers.IO) { Nas(source, password).use { it.list(folder) } }
            message = ""
        } catch (e: Exception) {
            message = "Connexion impossible : ${e.message}"
        }
    }
    Page {
        item { Title(folder.ifEmpty { "Partages" }) }
        if (folder.isNotEmpty()) item {
            Choice("✓ Choisir « $folder »", Modifier.initialFocus(), selected = true) {
                val source = Draft.source
                Draft.source = source.copy(folders = source.folders.filter { it.path != folder } + Folder(folder, category))
                while (model.stack.lastOrNull() is Screen.PickFolder) model.pop()
            }
        }
        if (message.isNotEmpty()) item { Choice(message, Modifier.initialFocus()) { model.pop() } }
        val folders = entries.orEmpty().filter { it.isDirectory && !Library.isJunk(it.name) }
        items(folders, key = { it.name }) { entry ->
            Line("📁 ${entry.name}", modifier = if (folder.isEmpty() && entry == folders.first()) Modifier.initialFocus() else Modifier) {
                model.push(Screen.PickFolder(category, if (folder.isEmpty()) entry.name else "$folder/${entry.name}"))
            }
        }
    }
}
