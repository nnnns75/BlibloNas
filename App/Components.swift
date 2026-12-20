import Core
import SwiftUI

enum Theme {
    static let accent = Color(red: 0.55, green: 0.36, blue: 0.96)
    #if os(tvOS)
    static let posterWidth: CGFloat = 250
    static let spacing: CGFloat = 44
    static let margin: CGFloat = 20
    static let heroHeight: CGFloat = 640
    static let labelInset: CGFloat = 18
    #else
    static let posterWidth: CGFloat = 130
    static let spacing: CGFloat = 16
    static let margin: CGFloat = 16
    static let heroHeight: CGFloat = 420
    static let labelInset: CGFloat = 7
    #endif
    static var posterColumns: [GridItem] {
        [GridItem(.adaptive(minimum: posterWidth), spacing: spacing, alignment: .top)]
    }
}

extension View {
    /// Fond noir sur tous les écrans, listes et formulaires compris.
    @ViewBuilder func blackScreen() -> some View {
        #if os(iOS)
        scrollContentBackground(.hidden)
            .background(Color.black.ignoresSafeArea())
            .toolbarBackground(Color.black, for: .navigationBar, .tabBar)
        #else
        background(Color.black.ignoresSafeArea())
        #endif
    }

    /// Apple TV : toute la largeur de la rangée attire le focus, même avec une seule vignette à gauche.
    @ViewBuilder func focusRow() -> some View {
        #if os(tvOS)
        frame(maxWidth: .infinity, alignment: .leading).focusSection()
        #else
        self
        #endif
    }

    /// Effet de carte à la télécommande, bouton nu au doigt.
    @ViewBuilder func cardStyle() -> some View {
        #if os(tvOS)
        buttonStyle(.card)
        #else
        buttonStyle(.plain)
        #endif
    }
}

struct Artwork: View {
    let url: URL?
    var symbol = "film"

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [Color(white: 0.22), Color(white: 0.1)], startPoint: .top, endPoint: .bottom)
                    Image(systemName: symbol).font(.largeTitle).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct Poster: View {
    let url: URL?
    var symbol = "film"
    var progress = 0.0
    var watched = false

    var body: some View {
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay(Artwork(url: url, symbol: symbol))
            .overlay(alignment: .bottom) {
                if progress > 0 { ProgressView(value: min(progress, 1)).padding(8) }
            }
            .overlay(alignment: .topTrailing) {
                if watched {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, Theme.accent).padding(6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct PosterLabel: View {
    let title: String
    var subtitle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).lineLimit(1)
            if !subtitle.isEmpty { Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Theme.labelInset)
        .padding(.bottom, Theme.labelInset / 2)
    }
}

struct ItemCard: View {
    @EnvironmentObject var model: AppModel
    let item: MediaItem

    var body: some View {
        NavigationLink {
            DetailView(itemID: item.id)
        } label: {
            VStack(spacing: 6) {
                Poster(url: item.metadata?.poster,
                       watched: item.entries.allSatisfy { model.watch.isWatched($0.id) })
                PosterLabel(title: item.displayTitle, subtitle: item.displayYear.map(String.init) ?? "")
            }
        }
        .cardStyle()
        .contextMenu {
            Button("Marquer vu") { model.watch.setWatched(item.entries.map(\.id), true) }
            Button("Marquer non vu") { model.watch.setWatched(item.entries.map(\.id), false) }
            Button("Masquer", role: .destructive) { model.hide(item.entries) }
        }
    }
}

func episodeLabel(_ item: MediaItem, _ entry: Entry) -> String {
    guard entry.episode != nil else { return item.displayTitle }
    let n = item.numbering(entry)
    let title = item.episodeTitles["\(n.season)-\(n.episode)"] ?? ""
    return "S\(n.season) · É\(n.episode)" + (title.isEmpty ? "" : " · \(title)")
}
