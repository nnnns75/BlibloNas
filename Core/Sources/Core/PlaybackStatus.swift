public enum PlaybackStatus: Equatable {
    case opening, playing, failed, interrupted

    /// VLC signale de la même façon la fin d'une vidéo et une coupure réseau.
    public static func isRealEnd(position: Double, duration: Double) -> Bool {
        duration <= 0 || position >= duration - 90 || position / duration >= 0.92
    }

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
        case .interrupted: return "La lecture s’est interrompue. La position est conservée."
        case .failed: return "Lecture impossible. Vérifiez l’adresse, le chemin, l’utilisateur et le mot de passe."
        }
    }
}
