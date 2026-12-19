import Core
import SwiftUI

/// Écran de l'essai technique : on désigne un fichier du NAS et on le lit.
struct ConnectView: View {
    @AppStorage("host") private var host = ""
    @AppStorage("path") private var path = ""
    @AppStorage("user") private var user = ""
    // Jamais enregistré pendant l'essai.
    @State private var password = ""
    @State private var target: Target?

    private struct Target: Identifiable {
        let id = UUID()
        let url: URL
    }

    var body: some View {
        Form {
            Section("BlibloNas — essai de lecture") {
                TextField("Adresse du NAS", text: $host)
                TextField("Chemin (partage/dossier/film.mkv)", text: $path)
                TextField("Utilisateur", text: $user)
                SecureField("Mot de passe", text: $password)
            }
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)

            Button("Lire") {
                if let url = SMBLocation(host: host, path: path).url { target = Target(url: url) }
            }
            .disabled(SMBLocation(host: host, path: path).url == nil)
        }
        .fullScreenCover(item: $target) { target in
            PlayerView(url: target.url, user: user, password: password)
        }
    }
}
