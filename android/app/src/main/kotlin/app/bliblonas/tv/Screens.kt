package app.bliblonas.tv

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.tv.material3.*
import app.bliblonas.core.*
import coil.compose.AsyncImage

private val margin = 48.dp

private fun AppModel.allWatched(item: MediaItem) = item.entries.all { watch.isWatched(it.id) }
private fun AppModel.hide(item: MediaItem) =
    hide(item.entries.map { it.file.path })

/** Vignette d'un titre : appui long pour marquer vu ou masquer. */
@Composable
fun ItemCard(model: AppModel, item: MediaItem, modifier: Modifier = Modifier) {
    var menu by remember { mutableStateOf(false) }
    PosterCard(
        item.displayTitle, item.displayYear?.toString().orEmpty(), item.metadata?.poster, modifier,
        watched = model.allWatched(item), onLong = { menu = true },
    ) { model.push(Screen.Detail(item.id)) }
    if (menu) {
        Menu(item.displayTitle, listOf(
            "Marquer vu" to { model.setWatched(item.entries.map { it.id }, true) },
            "Marquer non vu" to { model.setWatched(item.entries.map { it.id }, false) },
            "Masquer" to { model.hide(item) },
        )) { menu = false }
    }
}

@Composable
private fun SagaCard(model: AppModel, saga: Saga) {
    PosterCard(saga.name, "${saga.movies.size} films", saga.movies.first().metadata?.poster,
        watched = saga.movies.all { model.allWatched(it) }) { model.push(Screen.Saga(saga.name)) }
}

@Composable
private fun Shelf(title: String, content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit) {
    Column {
        Text(title, Modifier.padding(horizontal = margin), style = MaterialTheme.typography.titleMedium, color = Color.White)
        LazyRow(contentPadding = PaddingValues(horizontal = margin, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(16.dp), content = content)
    }
}

@Composable
private fun Row(model: AppModel, title: String, list: List<MediaItem>) {
    if (list.isNotEmpty()) Shelf(title) { items(list.take(30), key = { it.id }) { ItemCard(model, it) } }
}

@Composable
fun HomeScreen(model: AppModel) {
    if (model.sources.isEmpty()) {
        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Title("Bienvenue dans BlibloNas")
            Spacer(Modifier.height(12.dp))
            Hint("Ajoutez un dossier de votre NAS pour créer votre bibliothèque.")
            Spacer(Modifier.height(24.dp))
            Choice("Ajouter mon NAS", selected = true) { model.push(Screen.EditSource(null)) }
        }
        return
    }
    val items = model.items
    // Un des titres les plus récents, différent chaque jour.
    val recent = items.filter { it.metadata?.backdrop != null }.sortedByDescending { it.addedAt }.take(8)
    val featured = recent.getOrNull((System.currentTimeMillis() / 86_400_000).toInt() % maxOf(recent.size, 1))
    val sagas = Library.sagas(items)
    val grouped = sagas.flatMap { s -> s.movies.map { it.id } }.toSet()
    val genres = items.flatMap { it.metadata?.genres.orEmpty() }.groupingBy { it }.eachCount()
        .filter { it.value >= 4 }.entries.sortedByDescending { it.value }.take(6).map { it.key }

    LazyColumn(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (featured != null) item {
            Box(Modifier.fillMaxWidth().height(280.dp)) {
                AsyncImage(featured.metadata?.backdrop, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color.Transparent, Color(0x66000000), Color.Black))))
                Column(Modifier.align(Alignment.BottomStart).padding(horizontal = margin, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(featured.displayTitle, style = MaterialTheme.typography.displaySmall, color = Color.White, maxLines = 1)
                    Hint(featured.metadata?.genres.orEmpty().take(3).joinToString(" • "))
                    androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        featured.upNext(model.watch)?.let { next -> Choice("▶ Lecture", selected = true) { model.play(featured.id, next) } }
                        Choice("Plus d’infos") { model.push(Screen.Detail(featured.id)) }
                    }
                }
            }
        }
        if (model.status.isNotEmpty()) item { Box(Modifier.padding(horizontal = margin)) { Hint(model.status) } }
        val resume = model.continueWatching
        if (resume.isNotEmpty()) item {
            Shelf("Reprendre") {
                items(resume, key = { it.second.id }) { (item, entry) ->
                    PosterCard(item.displayTitle, if (entry.episode == null) "" else episodeLabel(item, entry),
                        item.metadata?.backdrop ?: item.metadata?.poster, wide = true,
                        progress = model.watch.progress(entry.id)) { model.play(item.id, entry) }
                }
            }
        }
        item { Row(model, "Ajouts récents", items.sortedByDescending { it.addedAt }) }
        item { Row(model, "Ma liste", items.filter { model.isFavorite(it.id) }) }
        item { Row(model, "Films", items.filter { it.kind == MediaKind.MOVIE && it.id !in grouped }) }
        if (sagas.isNotEmpty()) item { Shelf("Sagas") { items(sagas, key = { it.name }) { SagaCard(model, it) } } }
        item { Row(model, "Séries TV", items.filter { it.kind == MediaKind.SERIES }) }
        item { Row(model, "Mangas", items.filter { it.kind == MediaKind.ANIME }) }
        items(genres) { genre -> Row(model, genre, items.filter { genre in it.metadata?.genres.orEmpty() }) }
        item {
            Box(Modifier.padding(horizontal = margin, vertical = 12.dp)) {
                Choice(if (model.scanning) "Analyse en cours…" else "Actualiser la bibliothèque") { model.scan() }
            }
        }
    }
}

@Composable
private fun Grid(content: androidx.compose.foundation.lazy.grid.LazyGridScope.() -> Unit) {
    LazyVerticalGrid(GridCells.Adaptive(130.dp), Modifier.fillMaxSize(),
        contentPadding = PaddingValues(horizontal = margin, vertical = 16.dp),
        horizontalArrangement = Arrangement.spacedBy(18.dp), verticalArrangement = Arrangement.spacedBy(18.dp), content = content)
}

private val filters = listOf("Films", "Sagas", "Séries TV", "Mangas", "Ma liste")
private val sorts = listOf("Titre", "Date d’ajout", "Année")

@Composable
fun LibraryScreen(model: AppModel) {
    var filter by remember { mutableStateOf(0) }
    var sort by remember { mutableStateOf(0) }
    val sagas = Library.sagas(model.items)
    val grouped = sagas.flatMap { s -> s.movies.map { it.id } }.toSet()
    var list = model.items.filter {
        when (filter) {
            0 -> it.kind == MediaKind.MOVIE && it.id !in grouped
            2 -> it.kind == MediaKind.SERIES
            3 -> it.kind == MediaKind.ANIME
            4 -> model.isFavorite(it.id)
            else -> false
        }
    }
    if (sort == 1) list = list.sortedByDescending { it.addedAt }
    if (sort == 2) list = list.sortedByDescending { it.displayYear ?: 0 }
    Column(Modifier.fillMaxSize()) {
        androidx.compose.foundation.layout.Row(Modifier.padding(horizontal = margin), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            filters.forEachIndexed { i, name -> Choice(name, selected = filter == i) { filter = i } }
            Spacer(Modifier.weight(1f))
            Choice("Tri : ${sorts[sort]}") { sort = (sort + 1) % sorts.size }
        }
        if (list.isEmpty() && (filter != 1 || sagas.isEmpty())) Box(Modifier.padding(margin)) { Hint("Rien ici pour l’instant.") }
        Grid {
            if (filter == 1) items(sagas, key = { it.name }) { SagaCard(model, it) }
            else items(list, key = { it.id }) { ItemCard(model, it) }
        }
    }
}

@Composable
fun SagaScreen(model: AppModel, name: String) {
    val saga = Library.sagas(model.items).firstOrNull { it.name == name }
    Column(Modifier.fillMaxSize().padding(top = 32.dp)) {
        Box(Modifier.padding(horizontal = margin)) { Title(name) }
        Grid {
            val movies = saga?.movies.orEmpty()
            items(movies, key = { it.id }) { ItemCard(model, it, if (it.id == movies.first().id) Modifier.initialFocus() else Modifier) }
        }
    }
}

@Composable
fun SearchScreen(model: AppModel) {
    var query by remember { mutableStateOf("") }
    val wanted = Library.normalize(query)
    val found = model.items.filter {
        wanted.isEmpty() || wanted in Library.normalize("${it.displayTitle} ${it.title} ${it.metadata?.cast.orEmpty().joinToString(" ")}")
    }
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.padding(horizontal = margin)) { Field("Titre ou acteur", query, { query = it }) }
        Grid { items(found, key = { it.id }) { ItemCard(model, it) } }
    }
}

@Composable
fun DetailScreen(model: AppModel, itemId: String) {
    val item = model.item(itemId)
    if (item == null) {
        Box(Modifier.padding(margin)) { Choice("Ce titre n’est plus dans la bibliothèque.", Modifier.initialFocus()) { model.pop() } }
        return
    }
    val next = item.upNext(model.watch)
    val allWatched = model.allWatched(item)
    var menuFor by remember { mutableStateOf<Entry?>(null) }
    Box(Modifier.fillMaxSize()) {
        AsyncImage(item.metadata?.backdrop, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(Color(0x99000000), Color(0xEB000000), Color.Black))))
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(margin), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            item {
                androidx.compose.foundation.layout.Row(horizontalArrangement = Arrangement.spacedBy(24.dp), verticalAlignment = Alignment.Bottom) {
                    Artwork(item.metadata?.poster, Modifier.width(120.dp).aspectRatio(2f / 3), "🎬")
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(item.displayTitle, style = MaterialTheme.typography.headlineLarge, color = Color.White)
                        Hint((listOfNotNull(item.displayYear?.toString()) + item.metadata?.genres.orEmpty()).joinToString(" · "))
                        if (!item.isEpisodic) Hint(item.entries.firstOrNull()?.file?.path.orEmpty())
                    }
                }
            }
            item {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    if (next != null) item {
                        Choice(if (model.watch.resumePosition(next.id) > 0) "▶ Reprendre" else "▶ Lire", Modifier.initialFocus(), selected = true) {
                            model.play(item.id, next)
                        }
                    }
                    item { Choice(if (model.isFavorite(item.id)) "✓ Ma liste" else "+ Ma liste") { model.toggleFavorite(item.id) } }
                    item { Choice(if (allWatched) "Marquer non vu" else "Marquer vu") { model.setWatched(item.entries.map { it.id }, !allWatched) } }
                    item { Choice("Masquer") { model.pop(); model.hide(item) } }
                    item { Choice("Corriger l’affiche") { model.push(Screen.Match(item.id)) } }
                }
            }
            val overview = item.metadata?.overview.orEmpty()
            if (overview.isNotEmpty()) item { Text(overview, color = Color.White, style = MaterialTheme.typography.bodyMedium) }
            if (item.isEpisodic || item.entries.size > 1) {
                items(item.entries, key = { it.id }) { entry ->
                    val label = if (item.isEpisodic) episodeLabel(item, entry) else entry.file.name
                    val progress = model.watch.progress(entry.id)
                    Surface(onClick = { model.play(item.id, entry) }, onLongClick = { menuFor = entry },
                        modifier = Modifier.fillMaxWidth(), colors = ClickableSurfaceDefaults.colors(containerColor = Soft, contentColor = Color.White)) {
                        val mark = if (model.watch.isWatched(entry.id)) "✓ " else "▶ "
                        val percent = if (progress > 0) "   ${(progress * 100).toInt()} %" else ""
                        Text(mark + label + percent, Modifier.padding(14.dp), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
            val cast = item.metadata?.cast.orEmpty()
            if (cast.isNotEmpty()) item {
                Column {
                    Text("Distribution", style = MaterialTheme.typography.titleMedium, color = Color.White)
                    Hint(cast.joinToString(" · "))
                }
            }
        }
    }
    menuFor?.let { entry ->
        val watched = model.watch.isWatched(entry.id)
        Menu(entry.file.name, listOf(
            (if (watched) "Marquer non vu" else "Marquer vu") to { model.setWatched(listOf(entry.id), !watched) },
            "Masquer" to { model.hide(listOf(entry.file.path)) },
        )) { menuFor = null }
    }
}

@Composable
fun MatchScreen(model: AppModel, itemId: String) {
    val item = model.item(itemId) ?: return
    var query by remember { mutableStateOf(item.title) }
    var request by remember { mutableStateOf(item.title) }
    var results by remember { mutableStateOf<List<Metadata>?>(null) }
    LaunchedEffect(request) {
        results = null
        results = Online.candidates(request, item, model.effectiveTmdbKey)
    }
    Column(Modifier.fillMaxSize().padding(top = 32.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(Modifier.padding(horizontal = margin)) { Title("Corriger l’affiche") }
        androidx.compose.foundation.layout.Row(Modifier.padding(horizontal = margin), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Field("Titre à chercher", query, { query = it })
            Choice("Chercher", Modifier.initialFocus()) { request = query }
        }
        if (results == null) Box(Modifier.padding(horizontal = margin)) { Hint("Recherche…") }
        if (results?.isEmpty() == true) Box(Modifier.padding(horizontal = margin)) {
            Hint(if (model.effectiveTmdbKey.isEmpty()) "Ajoutez une clé TMDB dans les réglages." else "Aucun résultat.")
        }
        Grid {
            items(results.orEmpty()) { result ->
                PosterCard(result.title, result.year?.toString().orEmpty(), result.poster) {
                    model.chooseMetadata(result, itemId)
                    model.pop()
                }
            }
        }
    }
}
