package app.bliblonas.tv

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.tv.material3.*
import app.bliblonas.core.Category

private val tabs = listOf("Accueil", "Bibliothèque", "Dossiers", "Recherche", "Réglages")

@Composable
fun App(model: AppModel) {
    MaterialTheme(colorScheme = darkColorScheme(primary = Accent, surface = Color.Black, onSurface = Color.White)) {
        Box(Modifier.fillMaxSize().background(Color.Black)) {
            if (model.choosingProfile) {
                BackHandler(model.stack.size > 1) { model.pop() }
                val editing = model.stack.last() as? Screen.EditProfile
                if (editing != null) ProfileEditor(model, editing.profile) else ProfilePicker(model)
            } else {
                BackHandler(model.stack.size > 1) { model.pop() }
                // `key` : chaque écran repart avec son propre focus.
                key(model.stack.last(), model.stack.size) {
                    when (val screen = model.stack.last()) {
                        Screen.Main -> Main(model)
                        is Screen.Detail -> DetailScreen(model, screen.itemId)
                        is Screen.Match -> MatchScreen(model, screen.itemId)
                        is Screen.Saga -> SagaScreen(model, screen.name)
                        is Screen.Browse -> BrowseScreen(model, screen.sourceId, screen.folder)
                        is Screen.EditSource -> SourceEditor(model, screen.sourceId)
                        is Screen.PickFolder -> FolderPicker(model, screen.category, screen.folder)
                        Screen.Hidden -> HiddenScreen(model)
                        is Screen.EditProfile -> ProfileEditor(model, screen.profile)
                        is Screen.Player -> PlayerScreen(model, screen.request)
                    }
                }
            }
            model.resumeChoice?.let { request ->
                Menu("Cette vidéo est déjà commencée", listOf(
                    "Reprendre à ${clock(model.watch.resumePosition(request.entry.id))}" to { model.push(Screen.Player(request)); Unit },
                    "Reprendre depuis le début" to { model.push(Screen.Player(request.copy(fromStart = true))); Unit },
                )) { model.resumeChoice = null }
            }
        }
    }
}

@Composable
private fun Main(model: AppModel) {
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal = 48.dp, vertical = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            tabs.forEachIndexed { i, name ->
                Choice(name, if (i == model.tab) Modifier.initialFocus() else Modifier, selected = i == model.tab) { model.tab = i }
            }
            Spacer(Modifier.weight(1f))
            Choice(model.profile.name) { model.choosingProfile = true }
        }
        when (model.tab) {
            0 -> HomeScreen(model)
            1 -> LibraryScreen(model)
            2 -> SourcesScreen(model)
            3 -> SearchScreen(model)
            else -> SettingsScreen(model)
        }
    }
}
