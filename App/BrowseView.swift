import Core
import SwiftUI

struct SourcesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            ForEach(model.sources) { source in
                NavigationLink {
                    BrowseView(source: source, folder: "")
                } label: {
                    Label("\(source.name) — \(source.proto.label)", systemImage: "externaldrive.connected.to.line.below")
                }
            }
            NavigationLink {
                SourceEditor()
            } label: {
                Label("Ajouter un dossier du NAS", systemImage: "plus")
            }
        }
        .navigationTitle("Dossiers")
        .blackScreen()
    }
}

/// Contenu d'un dossier, en liste ou en vignettes illustrées.
struct BrowseView: View {
    @EnvironmentObject var model: AppModel
    let source: Source
    let folder: String

    @AppStorage("browseGrid") private var grid = true
    @State private var entries: [RemoteEntry] = []
    @State private var error: String?
    @State private var loading = true

    var body: some View {
        let visible = entries.filter { $0.isDirectory || Library.isVideo($0.name) }
        let index = lookup()
        VStack {
            Picker("Affichage", selection: $grid) {
                Label("Affiches", systemImage: "square.grid.2x2").tag(true)
                Label("Liste", systemImage: "list.bullet").tag(false)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 500)
            .padding(.horizontal, Theme.margin)

            if loading {
                Spacer(); ProgressView(); Spacer()
            } else if let error {
                Spacer()
                Text(error).multilineTextAlignment(.center).padding()
                Button("Réessayer") { Task { await load() } }
                Spacer()
            } else if grid {
                ScrollView {
                    LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                        ForEach(visible) { entry in
                            cell(entry, index).cardStyle()
                        }
                    }
                    .padding(Theme.margin)
                }
            } else {
                List(visible) { entry in cell(entry, index) }
            }
        }
        .navigationTitle(folder.isEmpty ? source.name : String(folder.split(separator: "/").last ?? ""))
        .blackScreen()
        .task { await load() }
    }

    private func path(_ entry: RemoteEntry) -> String {
        folder.isEmpty ? entry.name : folder + "/" + entry.name
    }

    /// Titre de la bibliothèque pour chaque fichier et chaque sous-dossier direct.
    private func lookup() -> [String: (MediaItem, Entry)] {
        var result: [String: (MediaItem, Entry)] = [:]
        let prefix = folder.isEmpty ? "" : folder + "/"
        for item in model.items {
            for entry in item.entries where entry.file.sourceID == source.id && entry.file.path.hasPrefix(prefix) {
                guard let first = entry.file.path.dropFirst(prefix.count).split(separator: "/").first else { continue }
                result[String(first)] = (item, entry)
            }
        }
        return result
    }

    @ViewBuilder private func cell(_ entry: RemoteEntry, _ index: [String: (MediaItem, Entry)]) -> some View {
        let match = index[entry.name]
        if entry.isDirectory {
            NavigationLink {
                BrowseView(source: source, folder: path(entry))
            } label: {
                label(entry, match)
            }
        } else {
            Button {
                if let match {
                    model.play(match.0, match.1)
                } else {
                    let file = VideoFile(sourceID: source.id, path: path(entry),
                                         subtitles: Library.subtitles(for: entry.name, in: entries.map(\.name)),
                                         addedAt: Date())
                    model.play(nil, Entry(file: file, season: nil, episode: nil))
                }
            } label: {
                label(entry, match)
            }
            .contextMenu {
                let id = match?.1.id ?? VideoFile(sourceID: source.id, path: path(entry), subtitles: [], addedAt: Date()).id
                Button(model.watch.isWatched(id) ? "Marquer non vu" : "Marquer vu") {
                    model.watch.setWatched(id, !model.watch.isWatched(id))
                }
            }
        }
    }

    @ViewBuilder private func label(_ entry: RemoteEntry, _ match: (MediaItem, Entry)?) -> some View {
        let item = match?.0
        let title = entry.isDirectory ? entry.name : item.map { episodeLabel($0, match!.1) } ?? entry.name
        let fileID = match?.1.id ?? VideoFile(sourceID: source.id, path: path(entry), subtitles: [], addedAt: Date()).id
        if grid {
            VStack(spacing: 6) {
                Poster(url: item?.metadata?.poster, symbol: entry.isDirectory ? "folder.fill" : "film",
                       progress: entry.isDirectory ? 0 : model.watch.progress(fileID),
                       watched: !entry.isDirectory && model.watch.isWatched(fileID))
                PosterLabel(title: title, subtitle: entry.isDirectory ? "" : entry.name)
            }
        } else {
            HStack(spacing: 14) {
                Image(systemName: entry.isDirectory ? "folder.fill" : "play.circle").foregroundStyle(Theme.accent)
                VStack(alignment: .leading) {
                    Text(entry.name).lineLimit(2)
                    if !entry.isDirectory, let item {
                        Text(item.displayTitle).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if !entry.isDirectory && model.watch.isWatched(fileID) { Image(systemName: "checkmark") }
            }
        }
    }

    private func load() async {
        loading = true
        error = nil
        do {
            entries = try await NetworkBrowser.list(source, folder, password: model.password(source))
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }
}
