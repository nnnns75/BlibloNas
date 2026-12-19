import Core
import SwiftUI

struct LibraryView: View {
    enum Filter: String, CaseIterable { case movie = "Films", series = "Séries", anime = "Animés", favorites = "Ma liste" }
    enum Sort: String, CaseIterable { case title = "Titre", added = "Date d’ajout", year = "Année" }

    @EnvironmentObject var model: AppModel
    @AppStorage("libraryFilter") private var filter = Filter.movie
    @AppStorage("librarySort") private var sort = Sort.title
    @State private var genre = ""

    private var filtered: [MediaItem] {
        let list = model.items.filter {
            switch filter {
            case .movie: return $0.kind == .movie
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
                HStack {
                    Picker("Tri", selection: $sort) {
                        ForEach(Sort.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Genre", selection: $genre) {
                        Text("Tous les genres").tag("")
                        ForEach(genres, id: \.self) { Text($0).tag($0) }
                    }
                }
                if list.isEmpty {
                    Text("Rien ici pour l’instant.").foregroundStyle(.secondary).padding(.top, 40)
                }
                LazyVGrid(columns: Theme.posterColumns, spacing: Theme.spacing) {
                    ForEach(list.filter { genre.isEmpty || !genres.contains(genre) || ($0.metadata?.genres ?? []).contains(genre) }) {
                        ItemCard(item: $0)
                    }
                }
            }
            .padding(Theme.margin)
        }
        .navigationTitle("Bibliothèque")
        .blackScreen()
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
            .padding(Theme.margin)
        }
        .searchable(text: $query, prompt: "Titre ou acteur")
        .navigationTitle("Recherche")
        .blackScreen()
    }
}
