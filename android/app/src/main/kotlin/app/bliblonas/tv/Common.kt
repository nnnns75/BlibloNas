package app.bliblonas.tv

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.tv.material3.*
import coil.compose.AsyncImage

val Accent = Color(0xFF8C5CF5)
val Soft = Color(0xFF1E1E1E)
val Grey = Color(0xFFAAAAAA)

/** Donne le focus à l'ouverture de l'écran, sans quoi la télécommande ne pointe nulle part. */
fun Modifier.initialFocus(): Modifier = composed {
    val requester = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        kotlinx.coroutines.delay(80)
        runCatching { requester.requestFocus() }
    }
    Modifier.focusRequester(requester)
}

@Composable
fun Title(text: String) = Text(text, style = MaterialTheme.typography.headlineSmall, color = Color.White)

@Composable
fun Hint(text: String) = Text(text, style = MaterialTheme.typography.bodySmall, color = Grey)

@Composable
fun Choice(text: String, modifier: Modifier = Modifier, selected: Boolean = false, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        modifier = modifier,
        colors = ButtonDefaults.colors(containerColor = if (selected) Accent else Soft, contentColor = Color.White),
    ) { Text(text, maxLines = 1, overflow = TextOverflow.Ellipsis) }
}

@Composable
fun Field(label: String, value: String, onChange: (String) -> Unit, modifier: Modifier = Modifier, secret: Boolean = false) {
    val focus = LocalFocusManager.current
    OutlinedTextField(
        value = value, onValueChange = onChange, singleLine = true,
        label = { androidx.compose.material3.Text(label) },
        visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
        colors = OutlinedTextFieldDefaults.colors(
            focusedTextColor = Color.White, unfocusedTextColor = Color.White, focusedBorderColor = Accent,
            unfocusedBorderColor = Color.DarkGray, focusedLabelColor = Accent, unfocusedLabelColor = Grey,
        ),
        // Un champ de saisie garde les flèches pour lui : haut et bas doivent le quitter.
        modifier = modifier.width(520.dp).onPreviewKeyEvent { event ->
            val direction = when (event.nativeKeyEvent.keyCode) {
                android.view.KeyEvent.KEYCODE_DPAD_DOWN -> FocusDirection.Down
                android.view.KeyEvent.KEYCODE_DPAD_UP -> FocusDirection.Up
                else -> return@onPreviewKeyEvent false
            }
            if (event.nativeKeyEvent.action == android.view.KeyEvent.ACTION_DOWN) focus.moveFocus(direction)
            true
        },
    )
}

/** Affiche (ou fond) avec progression et marque « vu ». */
@Composable
fun Artwork(url: String?, modifier: Modifier, symbol: String = "", progress: Double = 0.0, watched: Boolean = false) {
    Box(modifier.clip(RoundedCornerShape(8.dp)).background(Soft), contentAlignment = Alignment.Center) {
        Text(symbol, style = MaterialTheme.typography.displaySmall, color = Grey)
        if (url != null) AsyncImage(url, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        if (watched) {
            Text("✓", Modifier.align(Alignment.TopEnd).padding(6.dp).background(Accent, RoundedCornerShape(50)).padding(horizontal = 7.dp), color = Color.White)
        }
        if (progress > 0) {
            Box(Modifier.align(Alignment.BottomStart).padding(8.dp).fillMaxWidth().height(4.dp).background(Color.DarkGray)) {
                Box(Modifier.fillMaxWidth(progress.toFloat().coerceAtMost(1f)).fillMaxHeight().background(Accent))
            }
        }
    }
}

/** Vignette avec son titre ; un appui long ouvre le menu. */
@Composable
fun PosterCard(
    title: String, subtitle: String, url: String?, modifier: Modifier = Modifier, wide: Boolean = false,
    symbol: String = "🎬", progress: Double = 0.0, watched: Boolean = false, onLong: (() -> Unit)? = null, onClick: () -> Unit,
) {
    Card(onClick = onClick, onLongClick = onLong, modifier = modifier.width(if (wide) 240.dp else 130.dp),
        colors = CardDefaults.colors(containerColor = Color.Black)) {
        Artwork(url, Modifier.fillMaxWidth().aspectRatio(if (wide) 16f / 9 else 2f / 3), symbol, progress, watched)
        // Le retrait évite que l'arrondi de la carte ne rogne la première lettre.
        Column(Modifier.padding(horizontal = 10.dp, vertical = 5.dp)) {
            Text(title, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall, color = Color.White)
            if (subtitle.isNotEmpty()) Text(subtitle, maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.labelSmall, color = Grey)
        }
    }
}

/** Menu au centre de l'écran (appui long, reprise de lecture). */
@Composable
fun Menu(title: String, actions: List<Pair<String, () -> Unit>>, close: () -> Unit) {
    Dialog(onDismissRequest = close) {
        Column(Modifier.background(Soft, RoundedCornerShape(12.dp)).padding(24.dp).width(360.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(title, color = Color.White, maxLines = 2)
            actions.forEachIndexed { i, (label, action) ->
                Choice(label, if (i == 0) Modifier.fillMaxWidth().initialFocus() else Modifier.fillMaxWidth()) {
                    close()
                    action()
                }
            }
            Choice("Annuler", Modifier.fillMaxWidth()) { close() }
        }
    }
}
