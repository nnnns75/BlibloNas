import Core
import SwiftUI

struct TrackSheet: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var playback: PlayerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Audio") {
                    ForEach(playback.audioTracks) { track in
                        row(track.index < 0 ? "Aucun" : track.name, track.index == playback.currentAudio) {
                            playback.selectAudio(track)
                        }
                    }
                }
                Section("Sous-titres") {
                    ForEach(playback.subtitleTracks) { track in
                        row(track.index < 0 ? "Aucun" : track.name, track.index == playback.currentSubtitle) {
                            playback.selectSubtitle(track)
                        }
                    }
                    NavigationLink("Chercher des sous-titres en ligne") { SubtitleSearch(playback: playback) }
                }
                Section("Décalage des sous-titres : \(playback.subtitleDelay) ms") {
                    Button("Plus tôt (-250 ms)") { playback.shiftSubtitles(-250) }
                    Button("Plus tard (+250 ms)") { playback.shiftSubtitles(250) }
                }
                Section("Décalage du son : \(playback.audioDelay) ms") {
                    Button("Plus tôt (-100 ms)") { playback.shiftAudio(-100) }
                    Button("Plus tard (+100 ms)") { playback.shiftAudio(100) }
                }
                Section("Vitesse") {
                    ForEach([0.75, 1, 1.25, 1.5, 2] as [Float], id: \.self) { value in
                        row("× \(value.formatted())", playback.rate == value) { playback.setRate(value) }
                    }
                }
                Section("Format d’image") {
                    ForEach(["", "16:9", "4:3", "21:9"], id: \.self) { value in
                        row(value.isEmpty ? "Original" : value, playback.ratio == value) { playback.setRatio(value) }
                    }
                }
            }
            .navigationTitle("Lecture")
            .toolbar {
                Button("Fermer") { dismiss() }
            }
            .blackScreen()
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func row(_ label: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(label)
                Spacer()
                if selected { Image(systemName: "checkmark") }
            }
        }
    }
}

struct SubtitleSearch: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var playback: PlayerModel
    @Environment(\.dismiss) private var dismiss
    @State private var results: [SubtitleResult] = []
    @State private var message = "Recherche…"

    var body: some View {
        List {
            if !message.isEmpty { Text(message) }
            ForEach(results) { result in
                Button {
                    Task { await download(result) }
                } label: {
                    VStack(alignment: .leading) {
                        Text(result.release).lineLimit(2)
                        Text("\(result.downloads) téléchargements").font(.caption)
                    }
                }
            }
        }
        .navigationTitle("OpenSubtitles")
        .blackScreen()
        .task { await search() }
    }

    private func search() async {
        guard !model.effectiveSubtitlesKey.isEmpty else {
            message = "Ajoutez une clé OpenSubtitles dans les réglages."
            return
        }
        guard let entry = playback.entry else { return }
        let item = playback.item
        let title = item?.title ?? (entry.file.name as NSString).deletingPathExtension
        let numbering = entry.episode == nil ? nil : item?.numbering(entry)
        let language = item?.kind == .anime ? model.prefs.animeSubtitles : model.prefs.subtitles
        let request = OpenSubtitles.search(title, season: numbering?.season, episode: numbering?.episode,
                                           language: language.code.isEmpty ? "fr" : language.code,
                                           key: model.effectiveSubtitlesKey)
        do {
            results = try OpenSubtitles.results(await MetadataService.data(request))
            message = results.isEmpty ? "Aucun sous-titre trouvé." : ""
        } catch {
            message = "Recherche impossible. Vérifiez la clé et la connexion."
        }
    }

    private func download(_ result: SubtitleResult) async {
        message = "Téléchargement…"
        do {
            let answer = try await MetadataService.data(OpenSubtitles.download(result.fileID, key: model.effectiveSubtitlesKey))
            let link = try OpenSubtitles.link(answer)
            let content = try await MetadataService.data(URLRequest(url: link))
            let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            let file = folder.appendingPathComponent("\(result.fileID).srt")
            try content.write(to: file, options: .atomic)
            playback.addSubtitle(file)
            dismiss()
        } catch {
            message = "Téléchargement impossible (quota quotidien atteint ?)."
        }
    }
}
