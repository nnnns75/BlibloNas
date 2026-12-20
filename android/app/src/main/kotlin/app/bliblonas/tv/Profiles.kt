package app.bliblonas.tv

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import androidx.tv.material3.*
import app.bliblonas.core.Profile
import app.bliblonas.core.now
import java.util.UUID

private val colors = listOf(0xFFAF52DE, 0xFF007AFF, 0xFFFF3B30, 0xFF34C759, 0xFFFF9500, 0xFFFF2D55,
    0xFF30B0C7, 0xFF5856D6, 0xFFFFCC00, 0xFF00C7BE, 0xFFA2845E, 0xFF32ADE6).map { Color(it) }

/** Les mêmes douze visages que sur les appareils Apple. */
@Composable
fun Avatar(index: Int, modifier: Modifier) {
    val variant = index.coerceAtLeast(0) % colors.size
    Canvas(modifier.clip(RoundedCornerShape(10.dp)).background(colors[variant])) {
        val w = size.width
        val h = size.height
        val eyeY = h * 0.38f
        for (x in listOf(w * 0.3f, w * 0.7f)) {
            val r = w * 0.065f
            when (variant % 4) {
                0 -> drawCircle(Color.White, r, Offset(x, eyeY))
                1 -> drawRoundRect(Color.White, Offset(x - r * 0.7f, eyeY - r * 1.6f), Size(r * 1.4f, r * 3.2f), CornerRadius(r * 0.7f))
                2 -> drawRect(Color.White, Offset(x - r * 1.3f, eyeY - r * 0.45f), Size(r * 2.6f, r * 0.9f))
                else -> drawArc(Color.White, 200f, 140f, false, Offset(x - r * 1.2f, eyeY - r * 0.7f), Size(r * 2.4f, r * 2.4f),
                    style = Stroke(w * 0.045f, cap = StrokeCap.Round))
            }
        }
        val mouth = Path()
        val line = Stroke(w * 0.055f, cap = StrokeCap.Round)
        when (variant % 3) {
            0 -> {
                mouth.moveTo(w * 0.28f, h * 0.63f)
                mouth.quadraticTo(w * 0.5f, h * 0.86f, w * 0.72f, h * 0.63f)
                drawPath(mouth, Color.White, style = line)
            }
            1 -> {
                mouth.moveTo(w * 0.3f, h * 0.62f)
                mouth.lineTo(w * 0.7f, h * 0.62f)
                mouth.quadraticTo(w * 0.5f, h * 0.92f, w * 0.3f, h * 0.62f)
                drawPath(mouth, Color.White)
            }
            else -> {
                mouth.moveTo(w * 0.32f, h * 0.7f)
                mouth.quadraticTo(w * 0.55f, h * 0.76f, w * 0.72f, h * 0.62f)
                drawPath(mouth, Color.White, style = line)
            }
        }
    }
}

/** « Qui regarde ? » */
@Composable
fun ProfilePicker(model: AppModel) {
    var managing by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Text(if (managing) "Gérer les profils" else "Qui regarde ?", style = MaterialTheme.typography.displaySmall, color = Color.White)
        Spacer(Modifier.height(32.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
            model.visibleProfiles.forEach { profile ->
                Card(onClick = { if (managing) model.push(Screen.EditProfile(profile)) else model.choose(profile.id) },
                    modifier = if (profile.id == model.profileId) Modifier.initialFocus() else Modifier,
                    colors = CardDefaults.colors(containerColor = Color.Black)) {
                    Box(contentAlignment = Alignment.Center) {
                        Avatar(profile.avatar, Modifier.size(130.dp))
                        if (managing) Text("✎", style = MaterialTheme.typography.displayMedium, color = Color.White)
                    }
                    Text(profile.name, Modifier.width(130.dp).padding(8.dp), maxLines = 1, color = Color.White)
                }
            }
            if (model.visibleProfiles.size < Profile.MAXIMUM) {
                Card(onClick = {
                    model.push(Screen.EditProfile(Profile(UUID.randomUUID().toString().uppercase(), "", model.visibleProfiles.size, now(), now())))
                }, colors = CardDefaults.colors(containerColor = Color.Black)) {
                    Box(Modifier.size(130.dp).background(Soft), contentAlignment = Alignment.Center) {
                        Text("+", style = MaterialTheme.typography.displayMedium, color = Color.White)
                    }
                    Text("Ajouter", Modifier.width(130.dp).padding(8.dp), color = Color.White)
                }
            }
        }
        Spacer(Modifier.height(32.dp))
        Choice(if (managing) "Terminé" else "Gérer les profils") { managing = !managing }
    }
}

@Composable
fun ProfileEditor(model: AppModel, original: Profile) {
    var name by remember { mutableStateOf(original.name) }
    var avatar by remember { mutableStateOf(original.avatar) }
    var confirming by remember { mutableStateOf(false) }
    val exists = model.visibleProfiles.any { it.id == original.id }
    Column(Modifier.fillMaxSize().padding(48.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
        Title(if (exists) "Modifier le profil" else "Nouveau profil")
        Field("Surnom", name, { name = it }, Modifier.initialFocus())
        for (row in (0 until colors.size).chunked(6)) {
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                for (index in row) {
                    Card(onClick = { avatar = index }, colors = CardDefaults.colors(containerColor = Color.Black)) {
                        Avatar(index, Modifier.size(72.dp).padding(if (avatar == index) 0.dp else 8.dp))
                    }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Choice("Enregistrer", selected = true) {
                if (name.isNotBlank()) {
                    model.saveProfile(original.copy(name = name, avatar = avatar))
                    model.pop()
                }
            }
            Choice("Annuler") { model.pop() }
            if (exists && original.id != Profile.MAIN_ID) Choice("Supprimer ce profil") { confirming = true }
        }
    }
    if (confirming) {
        Menu("Supprimer « ${original.name} » et sa progression ?", listOf("Supprimer" to {
            model.pop()
            model.deleteProfile(original.id)
        })) { confirming = false }
    }
}
