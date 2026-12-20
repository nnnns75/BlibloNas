import Core
import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                if model.sources.isEmpty {
                    welcome
                } else {
                    if let featured { hero(featured) }
                    VStack(alignment: .leading, spacing: Theme.spacing) {
                        if model.scanning || !model.status.isEmpty {
                            HStack(spacing: 12) {
                                if model.scanning { ProgressView() }
                                Text(model.status).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        resumeRow
                        row("Ajouts récents", model.items.sorted { $0.addedAt > $1.addedAt })
                        row("Ma liste", model.items.filter { model.favorites.contains($0.id) })
                        row("Films", model.standaloneMovies)
                        sagaRow
                        row("Séries TV", model.items.filter { $0.kind == .series })
                        row("Mangas", model.items.filter { $0.kind == .anime })
                        ForEach(genres, id: \.self) { genre in
                            row(genre, model.items.filter { ($0.metadata?.genres ?? []).contains(genre) })
                        }
                        Button {
                            Task { await model.scan() }
                        } label: {
                            Label("Actualiser la bibliothèque", systemImage: "arrow.clockwise")
                        }
                        .disabled(model.scanning)
                    }
                    .padding(Theme.margin)
                }
            }
        }
        .navigationTitle("BlibloNas")
        #if os(iOS)
        .toolbar {
            Button {
                model.choosingProfile = true
            } label: {
                Avatar(index: model.profile.avatar).frame(width: 30, height: 30)
            }
            .accessibilityLabel("Changer de profil")
            NavigationLink {
                DownloadsView()
            } label: {
                Label("Hors ligne", systemImage: "arrow.down.circle")
            }
        }
        #endif
        .blackScreen()
    }

    /// Genres présents au moins quatre fois, les plus fournis d'abord.
    private var genres: [String] {
        var counts: [String: Int] = [:]
        for genre in model.items.flatMap({ $0.metadata?.genres ?? [] }) { counts[genre, default: 0] += 1 }
        let sorted = counts.filter { $0.value >= 4 }.sorted { $0.value > $1.value }
        return sorted.prefix(6).map { $0.key }
    }

    /// Titre mis en avant : un des plus récents, différent chaque jour.
    private var featured: MediaItem? {
        let recent = Array(model.items.filter { $0.metadata?.backdrop != nil }.sorted { $0.addedAt > $1.addedAt }.prefix(8))
        guard !recent.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .year, for: Date()) ?? 0
        return recent[day % recent.count]
    }

    private func hero(_ item: MediaItem) -> some View {
        Color.clear
            .frame(height: Theme.heroHeight)
            .overlay(Artwork(url: item.metadata?.backdrop, symbol: ""))
            .clipped()
            .overlay(LinearGradient(colors: [.clear, .black.opacity(0.4), .black], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(item.displayTitle).font(.largeTitle.bold()).lineLimit(2)
                    Text((item.metadata?.genres ?? []).prefix(3).joined(separator: " • "))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 16) {
                        if let next = item.upNext(model.watch) {
                            Button {
                                model.play(item, next)
                            } label: {
                                Label("Lecture", systemImage: "play.fill")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        NavigationLink {
                            DetailView(itemID: item.id)
                        } label: {
                            Label("Plus d’infos", systemImage: "info.circle")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(Theme.margin)
            }
    }

    private var welcome: some View {
        VStack(spacing: 24) {
            Image("Logo").resizable().scaledToFit().frame(width: 140, height: 140)
            Text("Bienvenue dans BlibloNas").font(.title2.bold())
            Text("Ajoutez un dossier de votre NAS pour créer votre bibliothèque.").foregroundStyle(.secondary)
            NavigationLink("Ajouter mon NAS") { SourceEditor() }.buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    @ViewBuilder private var resumeRow: some View {
        let resume = model.continueWatching
        if !resume.isEmpty {
            VStack(alignment: .leading) {
                Text("Reprendre").font(.title3.bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Theme.spacing) {
                        ForEach(resume, id: \.entry.id) { pair in
                            Button {
                                model.play(pair.item, pair.entry)
                            } label: {
                                VStack(spacing: 6) {
                                    Color.clear.aspectRatio(16 / 9, contentMode: .fit)
                                        .overlay(Artwork(url: pair.item.metadata?.backdrop ?? pair.item.metadata?.poster))
                                        .overlay(alignment: .bottom) {
                                            ProgressView(value: min(model.watch.progress(pair.entry.id), 1)).padding(8)
                                        }
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    PosterLabel(title: pair.item.displayTitle,
                                                subtitle: pair.entry.episode == nil ? "" : episodeLabel(pair.item, pair.entry))
                                }
                                .frame(width: Theme.posterWidth * 1.8)
                            }
                            .cardStyle()
                        }
                    }
                    .padding(.vertical, 12)
                }
                .focusRow()
            }
        }
    }

    @ViewBuilder private var sagaRow: some View {
        let sagas = Library.sagas(model.items)
        if !sagas.isEmpty {
            VStack(alignment: .leading) {
                Text("Sagas").font(.title3.bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Theme.spacing) {
                        ForEach(sagas) { SagaCard(saga: $0).frame(width: Theme.posterWidth) }
                    }
                    .padding(.vertical, 12)
                }
                .focusRow()
            }
        }
    }

    @ViewBuilder private func row(_ title: String, _ items: [MediaItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading) {
                Text(title).font(.title3.bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Theme.spacing) {
                        ForEach(items.prefix(30)) { ItemCard(item: $0).frame(width: Theme.posterWidth) }
                    }
                    .padding(.vertical, 12)
                }
                .focusRow()
            }
        }
    }
}
