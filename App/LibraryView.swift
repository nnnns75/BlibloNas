import Core
import SwiftUI

struct LibraryView: View {
    enum Filter: String, CaseIterable { case movie = "Films", saga = "Sagas", series = "Séries TV", anime = "Mangas", favorites = "Ma liste" }
    enum Sort: String, CaseIterable { case title = "Titre", added = "Date d’ajout", year = "Année" }

    @EnvironmentObject var model: AppModel
    @AppStorage("libraryFilter") private var filter = Filter.movie
    @AppStorage("librarySort") private var sort = Sort.title
    @State private var genre = ""

    private var filtered: [MediaItem] {
        let standalone = Set(model.standaloneMovies.map(\.id))
        let list = model.items.filter {
            switch filter {
            case .movie: return standalone.contains($0.id)
            case .saga: return false
            case .series: return $0.kind == .series
            case .anime: return $0.kind == .anime
            case .favorites: return model.favorites.contains($0.id)
            }
        }
        switch sort {
        case .title: return list
        case .added: return list.sorted { $0.addedAt > $1.addedAt }
        case .year: return list.sorted { ($0.displayYear ?? 0) > ($1.displayYear ?? 0) }
        }
    }

    var body: some View {
        let list = filtered
        let genres = Set(list.flatMap { $0.metadata?.genres ?? [] }).sorted()
        ScrollView {
            VStack(spacing: Theme.spacing) {
                Picker("Rubrique", selection: $filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                if filter == .saga {
                    let sagas = Library.sagas(model.items)
                    if sagas.isEmpty {
                        Text("Les sagas apparaissent quand au moins deux films d’une même série sont présents (clé TMDB nécessaire).")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                        ForEach(sagas) { SagaCard(saga: $0) }
                    }
                    .focusRow()
                }
                HStack {
                    Picker("Tri", selection: $sort) {
                        ForEach(Sort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Genre", selection: $genre) {
                        Text("Tous les genres").tag("")
                        ForEach(genres, id: \.self) { Text($0).tag($0) }
                    }
                }
                if list.isEmpty && filter != .saga {
                    Text("Rien ici pour l’instant.").foregroundStyle(.secondary).padding(.top, 40)
                }
                LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                    ForEach(list.filter { genre.isEmpty || !genres.contains(genre) || ($0.metadata?.genres ?? []).contains(genre) }) {
                        ItemCard(item: $0)
                    }
                }
                .focusRow()
            }
            .padding(Theme.margin)
        }
        .navigationTitle("Bibliothèque")
        .blackScreen()
    }
}

struct SagaCard: View {
    @EnvironmentObject var model: AppModel
    let saga: Saga

    var body: some View {
        NavigationLink {
            ScrollView {
                LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                    ForEach(saga.movies) { ItemCard(item: $0) }
                }
                .focusRow()
                .padding(Theme.margin)
            }
            .navigationTitle(saga.name)
            .blackScreen()
        } label: {
            VStack(spacing: 6) {
                Poster(url: saga.movies.first?.metadata?.poster,
                       watched: saga.movies.allSatisfy { m in m.entries.allSatisfy { model.watch.isWatched($0.id) } })
                PosterLabel(title: saga.name, subtitle: "\(saga.movies.count) films")
            }
        }
        .cardStyle()
    }
}

struct SearchView: View {
    @EnvironmentObject var model: AppModel
    @State private var query = ""

    var body: some View {
        let wanted = Library.normalize(query)
        let found = model.items.filter {
            wanted.isEmpty || Library.normalize($0.displayTitle + " " + $0.title + " "
                                                + ($0.metadata?.cast ?? []).joined(separator: " ")).contains(wanted)
        }
        ScrollView {
            LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                ForEach(found) { ItemCard(item: $0) }
            }
            .focusRow()
            .padding(Theme.margin)
        }
        .searchable(text: $query, prompt: "Titre ou acteur")
        .navigationTitle("Recherche")
        .blackScreen()
    }
}
