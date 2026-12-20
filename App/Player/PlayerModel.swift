import Core
import SwiftUI
import VLCKitSPM

/// Pilote VLC : reprise, langues, sous-titres, épisode suivant.
@MainActor
final class PlayerModel: ObservableObject {
    @Published private(set) var status = PlaybackStatus.opening
    @Published private(set) var time = 0.0
    @Published private(set) var duration = 0.0
    @Published private(set) var paused = false
    @Published private(set) var audioTracks: [Track] = []
    @Published private(set) var subtitleTracks: [Track] = []
    @Published private(set) var entry: Entry?
    @Published private(set) var finished = false
    @Published private(set) var audioDelay = 0
    @Published private(set) var subtitleDelay = 0
    @Published private(set) var rate: Float = 1
    @Published private(set) var ratio = ""
    /// Message affiché pendant la recherche du film principal d'un Blu-ray.
    @Published private(set) var discProgress = ""
    private var discTask: Task<Void, Never>?
    /// Piste mémorisée pas encore apparue (fichier de sous-titres en cours de chargement).
    private var pendingSubtitle: String?

    let player: VLCMediaPlayer
    private(set) var item: MediaItem?
    private weak var model: AppModel?
    private var timer: Timer?
    private var startedAt = Date()
    private var preferencesApplied = false
    private var ticks = 0

    init() {
        let profile = UserDefaults.standard.string(forKey: "profileID") ?? Profile.mainID
        let prefs = UserDefaults.standard.data(forKey: Profile.key("prefs", for: profile))
            .flatMap { try? JSONDecoder().decode(PlaybackPrefs.self, from: $0) } ?? PlaybackPrefs()
        player = VLCMediaPlayer(options: [
            "--freetype-rel-fontsize=\(prefs.subtitleSize)",
            "--freetype-color=\(prefs.subtitleColor)",
            "--freetype-background-color=0",
            "--freetype-background-opacity=\(prefs.subtitleBackground ? 160 : 0)",
        ])
    }

    var title: String {
        guard let entry else { return "" }
        guard let item else { return entry.file.name }
        return entry.episode == nil ? item.displayTitle : "\(item.displayTitle) — \(episodeLabel(item, entry))"
    }

    var next: Entry? { entry.flatMap { item?.entry(after: $0.id) } }
    var currentAudio: Int { Int(player.currentAudioTrackIndex) }
    var currentSubtitle: Int { Int(player.currentVideoSubTitleIndex) }
    var hasChapters: Bool { player.numberOfChapters(forTitle: player.currentTitleIndex) > 1 }

    func start(_ request: PlayRequest, model: AppModel) {
        guard entry == nil else { return }
        self.model = model
        item = request.item
        load(request.entry, fromStart: request.fromStart)
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func load(_ entry: Entry, fromStart: Bool = false) {
        guard let model, let source = model.source(entry.file.sourceID) else {
            status = .failed
            return
        }
        self.entry = entry
        status = .opening
        time = 0
        duration = 0
        preferencesApplied = false
        pendingSubtitle = nil
        audioTracks = []
        subtitleTracks = []
        audioDelay = 0
        subtitleDelay = 0
        rate = 1
        player.rate = 1
        startedAt = Date()
        discTask?.cancel()
        discProgress = ""
        if fromStart { model.watch.restart(entry.id) }

        #if os(iOS)
        // Copie présente sur l'appareil : pas besoin du NAS.
        if let local = Downloads.local(entry.id) {
            play(local.video, of: source, entry: entry)
            return
        }
        #endif
        guard Library.isDisc(entry.file.path) else {
            open(entry.file.path, of: source, entry: entry)
            return
        }
        discProgress = "Lecture du Blu-ray…"
        discTask = Task { [weak self] in
            do {
                let clip = try await NetworkBrowser.mainClip(source, disc: entry.file.path, password: model.password(source))
                guard let self, !Task.isCancelled else { return }
                self.discProgress = ""
                self.startedAt = Date()
                self.open(clip, of: source, entry: entry)
            } catch {
                guard let self, !Task.isCancelled else { return }
                // Dit où ça bloque, pour pouvoir corriger.
                self.discProgress = "Blu-ray : \(error.localizedDescription)"
                self.status = .failed
            }
        }
    }

    private func open(_ path: String, of source: Source, entry: Entry) {
        guard let url = source.url(for: path) else {
            status = .failed
            return
        }
        play(url, of: source, entry: entry)
    }

    private func play(_ url: URL, of source: Source, entry: Entry) {
        guard let model else { return }
        let made: VLCMedia? = VLCMedia(url: url)
        guard let media = made else { status = .failed; return }
        var options = url.isFileURL ? [] : vlcCredentials(user: source.user, password: model.password(source))
        if !url.isFileURL { options.append(":network-caching=1500") }
        let resume = model.watch.resumePosition(entry.id)
        if resume > 0 { options.append(":start-time=\(Int(resume))") }
        options.forEach { media.addOption($0) }
        player.media = media
        player.play()
        paused = false
    }

    private func tick() {
        guard let entry, discProgress.isEmpty else { return }
        let now = Double(player.time.intValue) / 1000
        if now > 0 { time = now }
        let length = Double(player.media?.length.intValue ?? 0) / 1000
        if length > 0 { duration = length }

        let ended = player.state == .ended || player.state == .stopped
        if status == .opening {
            let started = player.time.intValue > 0
            let failed = player.state == .error || (player.state == .ended && !started)
            status = .resolve(hasError: failed, hasVideo: started, secondsElapsed: Date().timeIntervalSince(startedAt))
            if status == .failed { player.stop() }
        } else if status == .playing {
            if !preferencesApplied, Date().timeIntervalSince(startedAt) > 1.5 { applyPreferences() }
            ticks += 1
            if ticks % 10 == 0 { remember() }
            if player.state == .paused { paused = true }
            if player.state == .playing || player.isPlaying { paused = false }
            if ended || player.state == .error {
                if PlaybackStatus.isRealEnd(position: time, duration: duration) {
                    finish(entry)
                } else {
                    remember()
                    status = .interrupted
                    player.stop()
                }
            }
        }
        refreshTracks()
    }

    private func finish(_ entry: Entry) {
        model?.watch.setWatched(entry.id, true)
        if model?.prefs.autoNext == true, let next {
            player.stop()
            load(next)
        } else {
            status = .opening
            self.entry = nil
            finished = true
        }
    }

    private func tracks(_ indexes: [Any]?, _ names: [Any]?) -> [Track] {
        let i = (indexes as? [NSNumber]) ?? []
        let n = (names as? [String]) ?? []
        return zip(i, n).map { Track(index: $0.intValue, name: $1) }
    }

    private func refreshTracks() {
        let audio = tracks(player.audioTrackIndexes, player.audioTrackNames)
        let subs = tracks(player.videoSubTitlesIndexes, player.videoSubTitlesNames)
        if audio != audioTracks { audioTracks = audio }
        if subs != subtitleTracks { subtitleTracks = subs }
        if let wanted = pendingSubtitle, let track = subs.first(where: { $0.name == wanted }) {
            player.currentVideoSubTitleIndex = Int32(track.index)
            pendingSubtitle = nil
        }
    }

    private var memoryKey: String? { item?.id ?? entry?.id }

    private func applyPreferences() {
        guard let model, let entry, let source = model.source(entry.file.sourceID) else { return }
        preferencesApplied = true
        refreshTracks()
        let anime = item?.kind == .anime
        let prefs = model.prefs
        let audioLanguage = anime ? prefs.animeAudio : prefs.audio
        let subtitleLanguage = anime ? prefs.animeSubtitles : prefs.subtitles
        var mode = anime ? prefs.animeMode : prefs.mode
        let memory = memoryKey.flatMap { model.memory[$0] }
        // Un sous-titre téléchargé a le dernier mot, sauf si « Aucun » a été choisi.
        defer { if memory?.subtitle != "" { restoreDownloaded(entry) } }

        if let name = memory?.audio, let track = audioTracks.first(where: { $0.name == name }) {
            player.currentAudioTrackIndex = Int32(track.index)
        } else if let index = TrackChooser.audio(audioTracks, language: audioLanguage) {
            player.currentAudioTrackIndex = Int32(index)
        } else if audioLanguage != .original, mode == .forcedOnly, audioTracks.count > 1 {
            // Pas de doublage dans la langue voulue : sous-titres complets.
            mode = .always
        }

        // Fichiers de sous-titres posés à côté de la vidéo.
        let folder = entry.file.path.split(separator: "/").dropLast().joined(separator: "/")
        let preferred = entry.file.subtitles.first {
            subtitleLanguage.matches(($0 as NSString).deletingPathExtension)
        } ?? entry.file.subtitles.first
        var local: [URL] = []
        #if os(iOS)
        local = Downloads.local(entry.id)?.subtitles ?? []
        #endif
        for name in entry.file.subtitles {
            let copy = local.first { $0.lastPathComponent == name }
            guard let url = copy ?? source.url(for: folder.isEmpty ? name : folder + "/" + name) else { continue }
            let force = memory?.subtitle == nil && mode == .always && name == preferred
            _ = player.addPlaybackSlave(url, type: .subtitle, enforce: force)
        }

        if let name = memory?.subtitle {
            if name.isEmpty {
                player.currentVideoSubTitleIndex = -1
                return
            }
            // La piste d'un fichier externe arrive un peu plus tard.
            pendingSubtitle = name
            return
        }
        if let index = TrackChooser.subtitle(subtitleTracks, language: subtitleLanguage, mode: mode) {
            player.currentVideoSubTitleIndex = Int32(index)
        }
    }

    /// Sous-titre téléchargé : appliqué tout de suite, et repris à la prochaine lecture.
    func addSubtitle(_ file: URL) {
        _ = player.addPlaybackSlave(file, type: .subtitle, enforce: true)
        guard let entry else { return }
        var saved = Self.downloaded
        saved[entry.id] = file.lastPathComponent
        UserDefaults.standard.set(saved, forKey: "downloadedSubtitles")
    }

    private static var downloaded: [String: String] {
        UserDefaults.standard.dictionary(forKey: "downloadedSubtitles") as? [String: String] ?? [:]
    }

    private func restoreDownloaded(_ entry: Entry) {
        guard let name = Self.downloaded[entry.id] else { return }
        let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
        // tvOS peut avoir vidé le cache : il faut alors le télécharger à nouveau.
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        _ = player.addPlaybackSlave(file, type: .subtitle, enforce: true)
    }

    private func keep(_ change: (inout TrackMemory) -> Void) {
        guard let model, let key = memoryKey else { return }
        var memory = model.memory[key] ?? TrackMemory()
        change(&memory)
        model.memory[key] = memory
    }

    func selectAudio(_ track: Track) {
        player.currentAudioTrackIndex = Int32(track.index)
        keep { $0.audio = track.name }
        objectWillChange.send()
    }

    func selectSubtitle(_ track: Track) {
        pendingSubtitle = nil
        player.currentVideoSubTitleIndex = Int32(track.index)
        keep { $0.subtitle = track.index < 0 ? "" : track.name }
        objectWillChange.send()
    }

    func shiftAudio(_ milliseconds: Int) {
        audioDelay += milliseconds
        player.currentAudioPlaybackDelay = audioDelay * 1000
    }

    func shiftSubtitles(_ milliseconds: Int) {
        subtitleDelay += milliseconds
        player.currentVideoSubTitleDelay = subtitleDelay * 1000
    }

    func setRate(_ value: Float) {
        rate = value
        player.rate = value
    }

    /// Avance continue : ×2, ×4, ×8, puis vitesse normale.
    func fastForward() {
        setRate(rate >= 8 ? 1 : (rate >= 2 ? rate * 2 : 2))
    }

    /// "" rend le format d'origine.
    func setRatio(_ value: String) {
        ratio = value
        player.videoAspectRatio = value.isEmpty ? nil : strdup(value)
    }

    func togglePause() {
        if player.isPlaying { player.pause() } else { player.play() }
        paused.toggle()
    }

    func seek(to seconds: Double) {
        guard duration > 0 else { return }
        let target = max(0, min(seconds, duration - 2))
        player.time = VLCTime(int: Int32(target * 1000))
        time = target
    }

    func skip(_ seconds: Int) { seek(to: time + Double(seconds)) }
    func nextChapter() { player.nextChapter() }
    func previousChapter() { player.previousChapter() }

    func playNext() {
        guard let next else { return }
        remember()
        player.stop()
        load(next)
    }

    private func remember() {
        guard let entry, status == .playing else { return }
        model?.watch.record(entry.id, position: time, duration: duration)
    }

    func stop() {
        remember()
        discTask?.cancel()
        timer?.invalidate()
        player.stop()
    }
}
