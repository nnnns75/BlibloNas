package app.bliblonas.tv

import android.content.Context
import android.net.Uri
import android.view.KeyEvent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.tv.material3.*
import app.bliblonas.core.*
import java.io.File
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.videolan.libvlc.LibVLC
import org.videolan.libvlc.Media
import org.videolan.libvlc.MediaPlayer
import org.videolan.libvlc.interfaces.IMedia
import org.videolan.libvlc.util.VLCVideoLayout

fun clock(seconds: Double): String {
    val s = seconds.toLong().coerceAtLeast(0)
    val tail = "%02d:%02d".format(s / 60 % 60, s % 60)
    return if (s >= 3600) "${s / 3600}:$tail" else tail
}

private enum class Status { OPENING, PLAYING, FAILED, INTERRUPTED }

/** Pilote VLC : reprise, langues, sous-titres, épisode suivant. */
private class Controller(context: Context, private val model: AppModel, request: PlayRequest) {
    private val vlc = LibVLC(context, arrayListOf(
        "--freetype-rel-fontsize=${model.prefs.subtitleSize}",
        "--freetype-color=${model.prefs.subtitleColor}",
        "--freetype-background-opacity=${if (model.prefs.subtitleBackground) 160 else 0}",
        "--freetype-background-color=0",
    ))
    val player = MediaPlayer(vlc)
    val item = model.item(request.itemId)
    private val downloaded = context.getSharedPreferences("subtitles", Context.MODE_PRIVATE)
    private val cache = context.cacheDir

    var entry by mutableStateOf(request.entry)
        private set
    var status by mutableStateOf(Status.OPENING)
        private set
    var message by mutableStateOf("Ouverture…")
        private set
    var time by mutableStateOf(0.0)
        private set
    var duration by mutableStateOf(0.0)
        private set
    var paused by mutableStateOf(false)
        private set
    var finished by mutableStateOf(false)
        private set
    var rate by mutableStateOf(1f)
        private set
    var subtitleDelay by mutableStateOf(0L)
        private set
    var audioDelay by mutableStateOf(0L)
        private set
    var ratio by mutableStateOf("")
        private set
    var audioTracks by mutableStateOf(emptyList<Track>())
        private set
    var subtitleTracks by mutableStateOf(emptyList<Track>())
        private set
    var currentAudio by mutableStateOf(-1)
        private set
    var currentSubtitle by mutableStateOf(-1)
        private set

    private var startedAt = 0L
    private var applied = false
    private var opened = false
    private var ticks = 0
    private var ended = false
    private var broken = false
    /** Piste mémorisée pas encore apparue (fichier de sous-titres en cours de chargement). */
    private var pendingSubtitle: String? = null

    init {
        player.setEventListener { event ->
            if (event.type == MediaPlayer.Event.EndReached) ended = true
            if (event.type == MediaPlayer.Event.EncounteredError) broken = true
        }
    }

    val next get() = item?.entryAfter(entry.id)
    val title: String get() = item?.let { if (entry.episode == null) it.displayTitle else "${it.displayTitle} — ${episodeLabel(it, entry)}" } ?: entry.file.name
    private val memoryKey get() = item?.id ?: entry.id

    private fun fail(reason: String) {
        status = Status.FAILED
        message = reason
    }

    suspend fun load(target: Entry, fromStart: Boolean = false) {
        entry = target
        status = Status.OPENING
        message = "Ouverture…"
        time = 0.0
        duration = 0.0
        applied = false
        opened = false
        ended = false
        broken = false
        pendingSubtitle = null
        rate = 1f
        subtitleDelay = 0
        audioDelay = 0
        audioTracks = emptyList()
        subtitleTracks = emptyList()
        val source = model.source(target.file.sourceId) ?: return fail("Ce NAS n’est plus dans les réglages.")
        val password = model.password(source)
        if (fromStart) model.updateWatch(model.watch.restart(target.id), sync = false)
        var path = target.file.path
        if (Library.isDisc(path)) {
            message = "Lecture du Blu-ray…"
            path = try {
                withContext(Dispatchers.IO) { Nas(source, password).use { it.mainClip(target.file.path) } }
            } catch (e: Exception) {
                return fail("Blu-ray : ${e.message}")
            }
        }
        val media = Media(vlc, address(source, path))
        media.setHWDecoderEnabled(true, false)
        if (source.user.isNotEmpty()) {
            media.addOption(":smb-user=${source.user}")
            media.addOption(":smb-pwd=$password")
        }
        media.addOption(":network-caching=1500")
        val resume = model.watch.resumePosition(target.id)
        if (resume > 0) media.addOption(":start-time=${resume.toLong()}")
        player.media = media
        media.release()
        startedAt = System.currentTimeMillis()
        opened = true
        player.play()
        paused = false
    }

    private fun address(source: Source, path: String): Uri {
        val port = if (source.serverPort == 445) "" else ":${source.serverPort}"
        val encoded = Source.trimmed(path).split('/').joinToString("/") { Uri.encode(it) }
        return Uri.parse("smb://${source.server}$port/$encoded")
    }

    /** Appelé deux fois par seconde. */
    suspend fun tick() {
        if (!opened) return
        val now = player.time / 1000.0
        if (now > 0) time = now
        val length = player.length / 1000.0
        if (length > 0) duration = length
        val elapsed = System.currentTimeMillis() - startedAt
        if (status == Status.OPENING) {
            if (player.time > 0) status = Status.PLAYING
            else if (broken || ended || elapsed > 20_000) {
                opened = false
                player.stop()
                fail("Lecture impossible. Vérifiez le NAS, l’utilisateur et le mot de passe.")
            }
        } else if (status == Status.PLAYING) {
            if (!applied && elapsed > 1500) applyPreferences()
            paused = !player.isPlaying
            if (++ticks % 10 == 0) remember()
            if (ticks % 120 == 0) model.scheduleSync(0)
            if (ended || broken) {
                opened = false
                if (Playback.isRealEnd(time, duration)) {
                    model.setWatched(listOf(entry.id), true)
                    val following = next
                    if (model.prefs.autoNext && following != null) load(following) else finished = true
                } else {
                    remember()
                    player.stop()
                    status = Status.INTERRUPTED
                    message = "La lecture s’est interrompue. La position est conservée."
                }
            }
        }
        refreshTracks()
    }

    private fun refreshTracks() {
        audioTracks = player.audioTracks?.map { Track(it.id, it.name) }.orEmpty()
        subtitleTracks = player.spuTracks?.map { Track(it.id, it.name) }.orEmpty()
        currentAudio = player.audioTrack
        currentSubtitle = player.spuTrack
        val wanted = pendingSubtitle ?: return
        subtitleTracks.firstOrNull { it.name == wanted }?.let {
            player.setSpuTrack(it.index)
            currentSubtitle = it.index
            pendingSubtitle = null
        }
    }

    private fun applyPreferences() {
        applied = true
        refreshTracks()
        val anime = item?.kind == MediaKind.ANIME
        val prefs = model.prefs
        val audioLanguage = if (anime) prefs.animeAudio else prefs.audio
        val subtitleLanguage = if (anime) prefs.animeSubtitles else prefs.subtitles
        var mode = if (anime) prefs.animeMode else prefs.mode
        val memory = model.memory(memoryKey)

        val wanted = memory?.audio?.let { name -> audioTracks.firstOrNull { it.name == name }?.index }
            ?: TrackChooser.audio(audioTracks, audioLanguage)
        if (wanted != null) player.setAudioTrack(wanted)
        // Pas de doublage dans la langue voulue : sous-titres complets.
        else if (audioLanguage != Language.ORIGINAL && mode == SubtitleMode.FORCED_ONLY && audioTracks.size > 2) mode = SubtitleMode.ALWAYS

        // Fichiers de sous-titres posés à côté de la vidéo.
        val source = model.source(entry.file.sourceId) ?: return
        val folder = entry.file.path.substringBeforeLast('/')
        val preferred = entry.file.subtitles.firstOrNull { subtitleLanguage.matches(it.substringBeforeLast('.')) }
            ?: entry.file.subtitles.firstOrNull()
        for (name in entry.file.subtitles) {
            val select = memory?.subtitle == null && mode == SubtitleMode.ALWAYS && name == preferred
            player.addSlave(IMedia.Slave.Type.Subtitle, address(source, "$folder/$name"), select)
        }

        val remembered = memory?.subtitle
        if (remembered != null) {
            if (remembered.isEmpty()) player.setSpuTrack(-1)
            else pendingSubtitle = remembered
        } else if (entry.file.subtitles.isEmpty() || mode != SubtitleMode.ALWAYS) {
            TrackChooser.subtitle(subtitleTracks, subtitleLanguage, mode)?.let { player.setSpuTrack(it) }
        }
        // Un sous-titre téléchargé a le dernier mot, sauf si « Aucun » a été choisi.
        if (remembered != "") {
            downloaded.getString(entry.id, null)?.let { File(cache, it) }?.takeIf { it.exists() }
                ?.let { player.addSlave(IMedia.Slave.Type.Subtitle, Uri.fromFile(it), true) }
        }
    }

    fun addSubtitle(file: File) {
        player.addSlave(IMedia.Slave.Type.Subtitle, Uri.fromFile(file), true)
        downloaded.edit().putString(entry.id, file.name).apply()
    }

    fun selectAudio(track: Track) {
        player.setAudioTrack(track.index)
        currentAudio = track.index
        model.remember(memoryKey) { it.copy(audio = track.name) }
    }

    fun selectSubtitle(track: Track) {
        pendingSubtitle = null
        player.setSpuTrack(track.index)
        currentSubtitle = track.index
        model.remember(memoryKey) { it.copy(subtitle = if (track.index < 0) "" else track.name) }
    }

    fun shiftSubtitles(milliseconds: Long) {
        subtitleDelay += milliseconds
        player.setSpuDelay(subtitleDelay * 1000)
    }

    fun shiftAudio(milliseconds: Long) {
        audioDelay += milliseconds
        player.setAudioDelay(audioDelay * 1000)
    }

    fun changeRate(value: Float) {
        rate = value
        player.rate = value
    }

    /** Avance continue : ×2, ×4, ×8, puis vitesse normale. */
    fun fastForward() = changeRate(if (rate >= 8f) 1f else if (rate >= 2f) rate * 2 else 2f)

    fun changeRatio(value: String) {
        ratio = value
        player.aspectRatio = value.ifEmpty { null }
    }

    fun togglePause() {
        if (player.isPlaying) player.pause() else player.play()
        paused = !paused
    }

    fun skip(seconds: Int) {
        if (duration <= 0) return
        time = (time + seconds).coerceIn(0.0, duration - 2)
        player.time = (time * 1000).toLong()
    }

    fun chapters() = (player.getChapters(-1)?.size ?: 0) > 1
    fun chapter(forward: Boolean) = if (forward) player.nextChapter() else player.previousChapter()

    fun remember() {
        if (status == Status.PLAYING) model.updateWatch(model.watch.record(entry.id, time, duration), sync = false)
    }

    fun release() {
        remember()
        opened = false
        player.stop()
        player.detachViews()
        player.release()
        vlc.release()
        model.scheduleSync(500)
    }
}

@Composable
fun PlayerScreen(model: AppModel, request: PlayRequest) {
    val context = LocalContext.current
    val controller = remember { Controller(context, model, request) }
    var controls by remember { mutableStateOf(true) }
    var options by remember { mutableStateOf(false) }
    var searching by remember { mutableStateOf(false) }
    var idle by remember { mutableStateOf(0) }
    val root = remember { FocusRequester() }
    val play = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    val stopped = controller.status == Status.FAILED || controller.status == Status.INTERRUPTED

    DisposableEffect(Unit) {
        view.keepScreenOn = true
        onDispose {
            view.keepScreenOn = false
            controller.release()
        }
    }
    LaunchedEffect(Unit) {
        delay(100)
        controller.load(request.entry, request.fromStart)
        var half = 0
        while (true) {
            delay(500)
            controller.tick()
            if (++half % 2 == 0 && ++idle >= 6 && !controller.paused && !options && !searching && controller.status == Status.PLAYING) {
                controls = false
            }
        }
    }
    LaunchedEffect(controller.finished) { if (controller.finished) model.pop() }
    LaunchedEffect(controls, options, searching, stopped) {
        delay(80)
        if (!options && !searching && !stopped) runCatching { if (controls) play.requestFocus() else root.requestFocus() }
    }
    BackHandler {
        when {
            searching -> searching = false
            options -> options = false
            controls && controller.status == Status.PLAYING -> controls = false
            else -> model.pop()
        }
    }

    Box(Modifier.fillMaxSize().background(Color.Black).onPreviewKeyEvent { event ->
        val key = event.nativeKeyEvent
        if (key.action != KeyEvent.ACTION_DOWN) return@onPreviewKeyEvent false
        idle = 0
        val hidden = !controls && !options && !searching
        val media = when (key.keyCode) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_MEDIA_PLAY, KeyEvent.KEYCODE_MEDIA_PAUSE -> { controller.togglePause(); true }
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> { controller.fastForward(); true }
            KeyEvent.KEYCODE_MEDIA_REWIND -> { controller.skip(-model.prefs.skipBack); true }
            else -> false
        }
        if (media) { controls = true; return@onPreviewKeyEvent true }
        if (!hidden) return@onPreviewKeyEvent false
        when (key.keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT -> controller.skip(-model.prefs.skipBack)
            KeyEvent.KEYCODE_DPAD_RIGHT -> controller.skip(model.prefs.skipForward)
            KeyEvent.KEYCODE_BACK -> return@onPreviewKeyEvent false
        }
        controls = true
        true
    }) {
        AndroidView(factory = { VLCVideoLayout(it).also { layout -> controller.player.attachViews(layout, null, true, false) } },
            modifier = Modifier.fillMaxSize())
        Box(Modifier.size(1.dp).focusRequester(root).focusable())

        if (controller.status != Status.PLAYING) {
            Column(Modifier.align(Alignment.Center), horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(16.dp)) {
                Text(controller.message, color = Color.White)
                if (stopped) Choice("Fermer", Modifier.initialFocus()) { model.pop() }
            }
        }

        if (controls && !stopped && !options && !searching) {
            Column(Modifier.fillMaxWidth().align(Alignment.BottomCenter).background(Color(0xCC000000)).padding(horizontal = 40.dp, vertical = 20.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(controller.title, color = Color.White, maxLines = 1)
                val fraction = if (controller.duration > 0) (controller.time / controller.duration).toFloat().coerceIn(0f, 1f) else 0f
                Box(Modifier.fillMaxWidth().height(5.dp).background(Color.DarkGray)) {
                    Box(Modifier.fillMaxWidth(fraction).fillMaxHeight().background(Accent))
                }
                Row {
                    Hint(clock(controller.time))
                    Spacer(Modifier.weight(1f))
                    Hint("-" + clock(controller.duration - controller.time))
                }
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    if (controller.chapters()) item { Choice("⏮ Chapitre") { controller.chapter(false) } }
                    item { Choice("-${model.prefs.skipBack} s") { controller.skip(-model.prefs.skipBack) } }
                    item { Choice(if (controller.paused) "▶" else "⏸", Modifier.focusRequester(play)) { controller.togglePause() } }
                    item { Choice("+${model.prefs.skipForward} s") { controller.skip(model.prefs.skipForward) } }
                    if (controller.chapters()) item { Choice("Chapitre ⏭") { controller.chapter(true) } }
                    item { Choice(if (controller.rate == 1f) "⏩" else "⏩ × ${controller.rate.toInt()}") { controller.fastForward() } }
                    item { Choice("Audio et sous-titres") { options = true } }
                    item { Choice("Chercher des sous-titres") { searching = true } }
                    if (controller.next != null) item { Choice("Épisode suivant") { controller.remember(); controller.next?.let { scope.launch { controller.load(it) } } } }
                }
            }
        }
        if (options) TrackMenu(controller, { searching = true; options = false }) { options = false }
        if (searching) SubtitleSearch(model, controller) { searching = false }
    }
}

/** Menu plein écran, sur fond noir opaque pour rester lisible. */
@Composable
private fun Panel(content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit) {
    LazyColumn(Modifier.fillMaxSize().background(Color.Black), contentPadding = PaddingValues(horizontal = 80.dp, vertical = 32.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp), content = content)
}

@Composable
private fun Option(label: String, selected: Boolean = false, modifier: Modifier = Modifier, action: () -> Unit) {
    Choice((if (selected) "✓ " else "") + label, modifier.fillMaxWidth(), selected = selected, onClick = action)
}

@Composable
private fun TrackMenu(controller: Controller, search: () -> Unit, close: () -> Unit) {
    Panel {
        item { Option("Fermer", modifier = Modifier.initialFocus(), action = close) }
        item { Title("Sous-titres") }
        items(controller.subtitleTracks) { track ->
            Option(if (track.index < 0) "Aucun" else track.name, track.index == controller.currentSubtitle) { controller.selectSubtitle(track) }
        }
        item { Option("Chercher des sous-titres en ligne", action = search) }
        item { Title("Audio") }
        items(controller.audioTracks) { track ->
            Option(if (track.index < 0) "Aucun" else track.name, track.index == controller.currentAudio) { controller.selectAudio(track) }
        }
        item { Title("Décalage des sous-titres : ${controller.subtitleDelay} ms") }
        item { Option("Plus tôt (-250 ms)") { controller.shiftSubtitles(-250) } }
        item { Option("Plus tard (+250 ms)") { controller.shiftSubtitles(250) } }
        item { Title("Décalage du son : ${controller.audioDelay} ms") }
        item { Option("Plus tôt (-100 ms)") { controller.shiftAudio(-100) } }
        item { Option("Plus tard (+100 ms)") { controller.shiftAudio(100) } }
        item { Title("Vitesse") }
        items(listOf(0.75f, 1f, 1.25f, 1.5f, 2f)) { value -> Option("× $value", controller.rate == value) { controller.changeRate(value) } }
        item { Title("Format d’image") }
        items(listOf("", "16:9", "4:3", "21:9")) { value -> Option(value.ifEmpty { "Original" }, controller.ratio == value) { controller.changeRatio(value) } }
    }
}

@Composable
private fun SubtitleSearch(model: AppModel, controller: Controller, close: () -> Unit) {
    var results by remember { mutableStateOf(emptyList<SubtitleResult>()) }
    var message by remember { mutableStateOf("Recherche…") }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    LaunchedEffect(Unit) {
        val key = model.effectiveSubtitlesKey
        if (key.isEmpty()) {
            message = "Ajoutez une clé OpenSubtitles dans les réglages."
            return@LaunchedEffect
        }
        val item = controller.item
        val entry = controller.entry
        val title = item?.title ?: FilenameParser.parse(entry.file.path).title
        val numbering = if (entry.episode == null) null else item?.numbering(entry)
        val language = if (item?.kind == MediaKind.ANIME) model.prefs.animeSubtitles else model.prefs.subtitles
        try {
            val request = OpenSubtitles.search(title, numbering?.first, numbering?.second, language.code.ifEmpty { "fr" }, key)
            results = OpenSubtitles.results(Online.bytes(request).decodeToString())
            message = if (results.isEmpty()) "Aucun sous-titre trouvé." else ""
        } catch (e: Exception) {
            message = "Recherche impossible. Vérifiez la clé et la connexion."
        }
    }
    Panel {
        item { Option("Fermer", modifier = Modifier.initialFocus(), action = close) }
        if (message.isNotEmpty()) item { Hint(message) }
        items(results) { result ->
            Option("${result.release} — ${result.downloads} téléchargements") {
                scope.launch {
                    message = "Téléchargement…"
                    try {
                        val key = model.effectiveSubtitlesKey
                        val answer = Online.bytes(OpenSubtitles.download(result.fileId, key)).decodeToString()
                        val content = Online.bytes(Request(OpenSubtitles.link(answer)!!))
                        val file = File(context.cacheDir, "${result.fileId}.srt")
                        file.writeBytes(content)
                        controller.addSubtitle(file)
                        close()
                    } catch (e: Exception) {
                        message = "Téléchargement impossible (quota quotidien atteint ?)."
                    }
                }
            }
        }
    }
}
