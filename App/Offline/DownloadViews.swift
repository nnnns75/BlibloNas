import Core
import SwiftUI

#if os(iOS)
/// Bouton « garder sur l'appareil » d'un film ou d'un épisode.
struct DownloadButton: View {
    @EnvironmentObject var downloads: Downloads
    let item: MediaItem
    let entry: Entry
    var withTitle = false

    var body: some View {
        if downloads.canDownload(entry) {
            let record = downloads.record(entry.id)
            Button {
                switch record?.state {
                case .running, .waiting: downloads.pause(entry.id)
                case .done: break
                default: downloads.add(item, entry)
                }
            } label: {
                if withTitle {
                    Label(title(record), systemImage: symbol(record))
                } else {
                    Image(systemName: symbol(record)).font(.title3).padding(8)
                }
            }
            .buttonStyle(.borderless)
        }
    }

    private func symbol(_ record: Download?) -> String {
        switch record?.state {
        case .running: return "pause.circle"
        case .waiting: return "clock"
        case .done: return "arrow.down.circle.fill"
        case .paused, .failed: return "arrow.clockwise.circle"
        case nil: return "arrow.down.circle"
        }
    }

    private func title(_ record: Download?) -> String {
        switch record?.state {
        case .running: return "\(Int((record?.fraction ?? 0) * 100)) %"
        case .waiting: return "En attente"
        case .done: return "Sur l’appareil"
        case .paused, .failed: return "Reprendre la copie"
        case nil: return "Télécharger"
        }
    }
}

/// Tout ce qui est gardé sur l'appareil : lisible sans NAS ni réseau.
struct DownloadsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var downloads: Downloads

    var body: some View {
        List {
            if downloads.list.isEmpty {
                Text("Ouvrez la fiche d’un film ou d’un épisode puis touchez « Télécharger ».")
                    .foregroundStyle(.secondary)
            }
            ForEach(downloads.list) { record in
                HStack(spacing: 12) {
                    Poster(url: downloads.poster(record)).frame(width: 60)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.entry.episode == nil ? record.item.displayTitle
                             : "\(record.item.displayTitle) — \(episodeLabel(record.item, record.entry))")
                            .lineLimit(2)
                        Text(detail(record)).font(.caption).foregroundStyle(.secondary)
                        if record.state != .done { ProgressView(value: min(record.fraction, 1)) }
                    }
                    Spacer()
                    if record.state == .done {
                        Image(systemName: "play.circle.fill").font(.title).foregroundStyle(Theme.accent)
                    } else {
                        DownloadButton(item: record.item, entry: record.entry)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if record.state == .done { model.play(record.item, record.entry) }
                }
                .swipeActions {
                    Button("Supprimer", role: .destructive) { downloads.remove(record.id) }
                }
            }
            if downloads.list.contains(where: { $0.state != .done }) {
                Text("Gardez BlibloNas ouvert pendant la copie : iOS l’interrompt en arrière-plan. Elle reprend où elle en était.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Hors ligne")
        .blackScreen()
    }

    private func detail(_ record: Download) -> String {
        let size = record.total.formatted(.byteCount(style: .file))
        switch record.state {
        case .done: return size
        case .running: return "\(record.received.formatted(.byteCount(style: .file))) sur \(size)"
        case .waiting: return "En attente"
        case .paused: return "En pause — balayez pour supprimer"
        case .failed: return record.message
        }
    }
}
#endif
