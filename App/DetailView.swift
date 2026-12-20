import Core
import SwiftUI

struct DetailView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let itemID: String

    var body: some View {
        if let item = model.items.first(where: { $0.id == itemID }) {
            content(item)
        } else {
            Text("Ce titre n’est plus dans la bibliothèque.")
        }
    }

    private func content(_ item: MediaItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                header(item)
                actions(item)
                if let overview = item.metadata?.overview, !overview.isEmpty { Text(overview) }
                if item.isEpisodic { episodes(item) } else if item.entries.count > 1 { versions(item) }
                if let cast = item.metadata?.cast, !cast.isEmpty {
                    Text("Distribution").font(.title3.bold())
                    Text(cast.joined(separator: " · ")).foregroundStyle(.secondary)
                }
            }
            .padding(Theme.margin)
        }
        .background {
            ZStack {
                Color.black
                if let backdrop = item.metadata?.backdrop {
                    Artwork(url: backdrop, symbol: "")
                        .overlay(LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.92), .black],
                                                startPoint: .top, endPoint: .bottom))
                }
            }
            .ignoresSafeArea()
        }
        .navigationTitle(item.displayTitle)
    }

    private func header(_ item: MediaItem) -> some View {
        HStack(alignment: .bottom, spacing: Theme.spacing) {
            Poster(url: item.metadata?.poster).frame(width: Theme.posterWidth)
            VStack(alignment: .leading, spacing: 8) {
                Text(item.displayTitle).font(.title.bold())
                Text(([item.displayYear.map(String.init)] + (item.metadata?.genres ?? []).map { $0 })
                        .compactMap { $0 }.joined(separator: " · "))
                    .foregroundStyle(.secondary)
                if !item.isEpisodic, let entry = item.entries.first {
                    Text(entry.file.name).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func actions(_ item: MediaItem) -> some View {
        let next = item.upNext(model.watch)
        let allWatched = item.entries.allSatisfy { model.watch.isWatched($0.id) }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                if let next {
                    Button {
                        model.play(item, next)
                    } label: {
                        Label(model.watch.resumePosition(next.id) > 0 ? "Reprendre" : "Lire", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                }
                #if os(iOS)
                if !item.isEpisodic, let next { DownloadButton(item: item, entry: next, withTitle: true) }
                #endif
                Button {
                    if model.favorites.contains(item.id) { model.favorites.remove(item.id) }
                    else { model.favorites.insert(item.id) }
                } label: {
                    Label("Ma liste", systemImage: model.favorites.contains(item.id) ? "checkmark" : "plus")
                }
                Button {
                    model.watch.setWatched(item.entries.map(\.id), !allWatched)
                } label: {
                    Label(allWatched ? "Marquer non vu" : "Marquer vu", systemImage: allWatched ? "eye.slash" : "eye")
                }
                Button {
                    model.hide(item.entries)
                    dismiss()
                } label: {
                    Label("Masquer", systemImage: "eye.slash.circle")
                }
                NavigationLink {
                    MatchView(itemID: item.id, query: item.title)
                } label: {
                    Label("Corriger l’affiche", systemImage: "pencil")
                }
            }
            .padding(.vertical, 8)
        }
    }

    private func episodes(_ item: MediaItem) -> some View {
        let seasons = Dictionary(grouping: item.entries) { item.numbering($0).season }
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(seasons.keys.sorted(), id: \.self) { season in
                Text("Saison \(season)").font(.title3.bold())
                ForEach(seasons[season] ?? []) { entry in
                    entryRow(item, entry, episodeLabel(item, entry))
                }
            }
        }
    }

    private func versions(_ item: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Versions").font(.title3.bold())
            ForEach(item.entries) { entryRow(item, $0, $0.file.name) }
        }
    }

    private func entryRow(_ item: MediaItem, _ entry: Entry, _ label: String) -> some View {
        HStack {
            playRow(item, entry, label)
            #if os(iOS)
            DownloadButton(item: item, entry: entry)
            #endif
        }
    }

    private func playRow(_ item: MediaItem, _ entry: Entry, _ label: String) -> some View {
        Button {
            model.play(item, entry)
        } label: {
            HStack {
                Image(systemName: model.watch.isWatched(entry.id) ? "checkmark.circle.fill" : "play.circle")
                Text(label).lineLimit(2)
                Spacer()
                if model.watch.progress(entry.id) > 0 {
                    ProgressView(value: min(model.watch.progress(entry.id), 1)).frame(width: 80)
                }
            }
            .padding(12)
        }
        .contextMenu {
            Button(model.watch.isWatched(entry.id) ? "Marquer non vu" : "Marquer vu") {
                model.watch.setWatched(entry.id, !model.watch.isWatched(entry.id))
            }
            Button("Masquer", role: .destructive) { model.hide([entry]) }
        }
    }
}

struct MatchView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let itemID: String
    @State var query: String
    @State private var results: [Metadata] = []
    @State private var searching = false

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.spacing) {
                TextField("Titre à chercher", text: $query).onSubmit { Task { await search() } }
                Button("Chercher") { Task { await search() } }
                if searching { ProgressView() }
                LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                    ForEach(results, id: \.self) { result in
                        Button {
                            Task { await model.choose(result, for: itemID) }
                            dismiss()
                        } label: {
                            VStack {
                                Poster(url: result.poster)
                                PosterLabel(title: result.title, subtitle: result.year.map(String.init) ?? "")
                            }
                        }
                        .cardStyle()
                    }
                }
                .focusRow()
                if model.effectiveTMDBKey.isEmpty { Text("Ajoutez une clé TMDB dans les réglages.").foregroundStyle(.secondary) }
            }
            .padding(Theme.margin)
        }
        .navigationTitle("Corriger l’affiche")
        .blackScreen()
        .task { await search() }
    }

    private func search() async {
        guard let item = model.items.first(where: { $0.id == itemID }) else { return }
        searching = true
        results = await MetadataService.candidates(query, item: item, key: model.effectiveTMDBKey)
        searching = false
    }
}
