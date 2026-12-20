import Core
import SwiftUI
import VLCKitSPM

private struct VideoSurface: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        player.drawable = view
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

func clock(_ seconds: Double) -> String {
    let s = max(0, Int(seconds))
    let tail = String(format: "%02d:%02d", s / 60 % 60, s % 60)
    return s >= 3600 ? "\(s / 3600):\(tail)" : tail
}

struct PlayerView: View {
    let request: PlayRequest

    @EnvironmentObject var model: AppModel
    @StateObject private var playback = PlayerModel()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var controls = true
    @State private var options = false
    @State private var searching = false
    @State private var idle = 0
    @State private var elapsed = 0
    @State private var scrub: Double?
    @FocusState private var focused: String?
    private let second = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VideoSurface(player: playback.player).ignoresSafeArea()
            if let message = playback.status.message {
                VStack(spacing: 20) {
                    Text(playback.discProgress.isEmpty ? message : playback.discProgress).multilineTextAlignment(.center)
                    if playback.status == .failed || playback.status == .interrupted { Button("Fermer") { dismiss() } }
                }
                .padding()
            }
            if !controls && !stopped { catcher }
            if controls && !stopped { overlay }
        }
        .foregroundStyle(.white)
        // Se déplacer entre les boutons compte comme une activité.
        .onChange(of: focused) { _ in idle = 0 }
        #if os(tvOS)
        .onExitCommand {
            if controls && playback.status == .playing { controls = false } else { dismiss() }
        }
        .onPlayPauseCommand { playback.togglePause(); show() }
        #endif
        .fullScreenCover(isPresented: $options) {
            TrackSheet(playback: playback).environmentObject(model)
        }
        .fullScreenCover(isPresented: $searching) {
            NavigationStack {
                SubtitleSearch(playback: playback)
                    .toolbar { Button("Fermer") { searching = false } }
            }
            .background(Color.black.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .environmentObject(model)
        }
        .onAppear {
            playback.start(request, model: model)
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            // Sur Apple TV, ouvrir un menu fait aussi « disparaître » l'écran.
            guard !options && !searching else { return }
            playback.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: playback.finished) { done in
            if done { dismiss() }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background { dismiss() }
        }
        .onReceive(second) { _ in
            idle += 1
            // La position part régulièrement vers le NAS, au cas où l'appli serait fermée net.
            elapsed += 1
            if elapsed % 60 == 0 { model.scheduleSync(after: 0) }
            if idle >= 6 && !playback.paused && !options && !searching && playback.status == .playing { controls = false }
        }
    }

    private var stopped: Bool { playback.status == .failed || playback.status == .interrupted }

    private func show() {
        idle = 0
        controls = true
    }

    /// Zone qui réveille les commandes.
    @ViewBuilder private var catcher: some View {
        #if os(tvOS)
        Color.clear
            .contentShape(Rectangle())
            .focusable()
            .onMoveCommand { direction in
                if direction == .left { playback.skip(-model.prefs.skipBack) }
                if direction == .right { playback.skip(model.prefs.skipForward) }
                show()
            }
            .onTapGesture { show() }
        #else
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { show() }
            .ignoresSafeArea()
        #endif
    }

    private var overlay: some View {
        VStack {
            HStack {
                #if !os(tvOS)
                Button { dismiss() } label: { Image(systemName: "xmark").font(.title2) }
                #endif
                Text(playback.title).font(.headline).lineLimit(1)
                Spacer()
            }
            Spacer()
            #if os(tvOS)
            ProgressView(value: playback.duration > 0 ? min(playback.time / playback.duration, 1) : 0)
            #else
            // Un seul saut, au moment où le doigt se lève.
            Slider(value: Binding(get: { scrub ?? playback.time }, set: { scrub = $0; idle = 0 }),
                   in: 0...max(playback.duration, 1)) { editing in
                if !editing, let target = scrub {
                    playback.seek(to: target)
                    scrub = nil
                }
            }
            #endif
            HStack {
                Text(clock(playback.time))
                Spacer()
                Text("-" + clock(playback.duration - playback.time))
            }
            .font(.caption.monospacedDigit())
            HStack(spacing: Theme.spacing) {
                if playback.hasChapters { button("backward.end") { playback.previousChapter() } }
                button("gobackward.\(model.prefs.skipBack)") { playback.skip(-model.prefs.skipBack) }
                button(playback.paused ? "play.fill" : "pause.fill") { playback.togglePause() }
                button("goforward.\(model.prefs.skipForward)") { playback.skip(model.prefs.skipForward) }
                if playback.hasChapters { button("forward.end") { playback.nextChapter() } }
                button("forward.fill") { playback.fastForward() }
                if playback.rate != 1 { Text("× \(playback.rate.formatted())").font(.headline) }
                button("captions.bubble") { options = true }
                button("magnifyingglass") { searching = true }
                if playback.next != nil { button("forward.end.alt.fill") { playback.playNext() } }
            }
        }
        .padding(Theme.margin)
        .background(LinearGradient(colors: [.black.opacity(0.7), .clear, .black.opacity(0.8)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            .onTapGesture { controls = false })
    }

    private func button(_ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button {
            idle = 0
            action()
        } label: {
            Image(systemName: symbol).font(.title2).padding(8)
        }
        .focused($focused, equals: symbol)
    }
}
