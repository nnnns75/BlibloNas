import Core
import SwiftUI
import VLCKitSPM

/// Pilote le lecteur VLC et traduit son état pour l'écran.
@MainActor
final class Playback: ObservableObject {
    @Published private(set) var status = PlaybackStatus.opening
    let player = VLCMediaPlayer()
    private var timer: Timer?
    private var startedAt = Date()

    func start(url: URL, user: String, password: String) {
        let media: VLCMedia? = VLCMedia(url: url)
        media?.addOption(":smb-user=\(user)")
        media?.addOption(":smb-pwd=\(password)")
        media?.addOption(":network-caching=1500")
        player.media = media
        startedAt = Date()
        player.play()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func refresh() {
        let hasVideo = player.time.intValue > 0
        // Un refus d'accès peut terminer la lecture sans passer par l'état d'erreur.
        let hasError = player.state == .error || (player.state == .ended && !hasVideo)
        status = .resolve(hasError: hasError, hasVideo: hasVideo,
                          secondsElapsed: Date().timeIntervalSince(startedAt))
        // Une fois l'image partie (ou l'échec constaté), la surveillance s'arrête.
        if status != .opening {
            timer?.invalidate()
            if status == .failed { player.stop() }
        }
    }

    func togglePause() {
        if player.isPlaying { player.pause() } else { player.play() }
    }

    func stop() {
        timer?.invalidate()
        player.stop()
    }
}

private struct VideoSurface: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        player.drawable = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct PlayerView: View {
    let url: URL
    let user: String
    let password: String

    @StateObject private var playback = Playback()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black
            VideoSurface(player: playback.player)
            if let message = playback.status.message {
                Text(message).foregroundStyle(.white).multilineTextAlignment(.center).padding()
            }
        }
        .ignoresSafeArea()
        #if os(tvOS)
        .focusable()
        .onExitCommand { dismiss() }
        .onPlayPauseCommand { playback.togglePause() }
        #else
        .onTapGesture { playback.togglePause() }
        .overlay(alignment: .topLeading) {
            Button("Fermer") { dismiss() }.buttonStyle(.borderedProminent).padding()
        }
        #endif
        .onAppear { playback.start(url: url, user: user, password: password) }
        .onDisappear { playback.stop() }
        .onChange(of: scenePhase) { phase in
            if phase == .background { dismiss() }
        }
    }
}
