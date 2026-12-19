public enum PlaybackStatus: Equatable {
    case opening, playing, failed

    /// Délai après lequel une lecture qui n'a rien affiché est considérée comme ratée.
    static let timeout = 20.0

    public static func resolve(hasError: Bool, hasVideo: Bool, secondsElapsed: Double) -> PlaybackStatus {
        if hasError { return .failed }
        if hasVideo { return .playing }
        return secondsElapsed >= timeout ? .failed : .opening
    }

    public var message: String? {
        switch self {
        case .opening: return "Ouverture…"
        case .playing: return nil
        case .failed: return "Lecture impossible. Vérifiez l’adresse, le chemin, l’utilisateur et le mot de passe."
        }
    }
}
