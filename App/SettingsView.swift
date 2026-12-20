import Core
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Form {
            Section("Profil") {
                Button {
                    model.choosingProfile = true
                } label: {
                    HStack(spacing: 16) {
                        Avatar(index: model.profile.avatar).frame(width: 44, height: 44)
                        Text(model.profile.name)
                        Spacer()
                        Text("Changer").foregroundStyle(.secondary)
                    }
                }
            }
            Section("Dossiers du NAS") {
                ForEach(model.sources) { source in
                    NavigationLink(source.name) { SourceEditor(source: source) }
                }
                NavigationLink("Ajouter") { SourceEditor() }
                Button("Actualiser la bibliothèque") { Task { await model.scan() } }.disabled(model.scanning)
                if !model.status.isEmpty { Text(model.status).font(.caption) }
            }
            Section("Éléments masqués") {
                NavigationLink("Afficher la liste (\(model.hiddenPaths.count))") { HiddenView() }
                Text("Appui long sur un titre, un fichier ou un dossier → « Masquer ». Rien n’est supprimé du NAS.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Synchronisation entre appareils") {
                Toggle("Activée", isOn: $model.syncEnabled)
                Button("Synchroniser maintenant") { Task { await model.syncNow() } }.disabled(!model.syncEnabled)
                if !model.syncStatus.isEmpty { Text(model.syncStatus).font(.caption) }
                Text("Position de lecture, « vu » et « Ma liste » passent par un fichier caché sur le NAS (SMB, droit d’écriture nécessaire). Ajoutez les mêmes dossiers sur chaque appareil.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Langues — films et séries") {
                languagePicker("Audio", $model.prefs.audio)
                languagePicker("Sous-titres", $model.prefs.subtitles)
                modePicker($model.prefs.mode)
            }
            Section("Langues — animés") {
                languagePicker("Audio", $model.prefs.animeAudio)
                languagePicker("Sous-titres", $model.prefs.animeSubtitles)
                modePicker($model.prefs.animeMode)
            }
            Section("Apparence des sous-titres") {
                Picker("Taille", selection: $model.prefs.subtitleSize) {
                    Text("Petite").tag(20)
                    Text("Normale").tag(16)
                    Text("Grande").tag(12)
                    Text("Très grande").tag(9)
                }
                Picker("Couleur", selection: $model.prefs.subtitleColor) {
                    Text("Blanc").tag(16_777_215)
                    Text("Jaune").tag(16_776_960)
                    Text("Gris").tag(12_632_256)
                }
                Toggle("Fond noir", isOn: $model.prefs.subtitleBackground)
            }
            Section("Lecture") {
                Toggle("Épisode suivant automatique", isOn: $model.prefs.autoNext)
                skipPicker("Retour rapide", $model.prefs.skipBack)
                skipPicker("Avance rapide", $model.prefs.skipForward)
            }
            Section("Services en ligne") {
                SecureField("Clé TMDB (affiches en français)", text: $model.tmdbKey)
                SecureField("Clé OpenSubtitles", text: $model.subtitlesKey)
                Button("Récupérer à nouveau les affiches") { Task { await model.refreshMetadata() } }
                    .disabled(model.scanning)
                Text("Clés gratuites sur themoviedb.org et opensubtitles.com. Ce produit utilise l’API TMDB mais n’est ni approuvé ni certifié par TMDB.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Réglages")
        .blackScreen()
    }

    private func languagePicker(_ title: String, _ value: Binding<Language>) -> some View {
        Picker(title, selection: value) {
            ForEach(Language.allCases) { Text($0.label).tag($0) }
        }
    }

    private func modePicker(_ value: Binding<SubtitleMode>) -> some View {
        Picker("Afficher les sous-titres", selection: value) {
            ForEach(SubtitleMode.allCases) { Text($0.label).tag($0) }
        }
    }

    private func skipPicker(_ title: String, _ value: Binding<Int>) -> some View {
        Picker(title, selection: value) {
            ForEach([10, 15, 30, 60], id: \.self) { Text("\($0) s").tag($0) }
        }
    }
}

struct HiddenView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List {
            if model.hiddenPaths.isEmpty { Text("Rien n’est masqué.").foregroundStyle(.secondary) }
            ForEach(model.hiddenPaths.sorted(), id: \.self) { path in
                Button {
                    model.unhide(path)
                } label: {
                    HStack {
                        Text(path)
                        Spacer()
                        Text("Réafficher").foregroundStyle(Theme.accent)
                    }
                }
            }
        }
        .navigationTitle("Masqués")
        .blackScreen()
    }
}

struct SourceEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var source = Source(name: "", proto: .smb, host: "", path: "")
    @State private var password = ""
    @State private var port = ""
    @StateObject private var discovery = Discovery()
    @State private var picking: Source.Category?
    private let existing: Source?

    init(source: Source? = nil) {
        existing = source
        guard var source else { return }
        // Ancien réglage à un seul dossier : il devient le premier de la liste.
        if (source.folders ?? []).isEmpty {
            let path = source.path.split(separator: "/").joined(separator: "/")
            if !path.isEmpty {
                source.folders = [.init(path: path, category: source.isAnime ? .anime : .auto)]
                source.path = ""
                source.isAnime = false
            }
        }
        _source = State(initialValue: source)
    }

    private var draft: Source {
        var s = source
        s.port = Int(port)
        if s.name.isEmpty { s.name = "NAS" }
        return s
    }

    var body: some View {
        Form {
            Section("Détectés sur votre réseau") {
                ForEach(discovery.servers) { server in
                    Button {
                        source.proto = server.proto
                        source.host = server.host
                        port = server.port == 0 ? "" : String(server.port)
                        if source.name.isEmpty { source.name = server.name }
                    } label: {
                        HStack {
                            Image(systemName: "externaldrive.connected.to.line.below")
                            VStack(alignment: .leading) {
                                Text(server.name)
                                Text("\(server.proto.label) · \(server.host)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if source.host == server.host && source.proto == server.proto { Image(systemName: "checkmark") }
                        }
                    }
                }
                if discovery.servers.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Recherche… (sinon, saisissez l’adresse ci-dessous)").font(.caption)
                    }
                }
                Button("Relancer la recherche") { discovery.start() }
            }
            Section("Connexion") {
                Picker("Protocole", selection: $source.proto) {
                    ForEach(Source.Proto.allCases) { Text($0.label).tag($0) }
                }
                TextField("Adresse du NAS (ex. 192.168.1.10)", text: $source.host)
                TextField("Port (facultatif)", text: $port).keyboardType(.numberPad)
                TextField("Utilisateur (vide = invité)", text: $source.user)
                SecureField("Mot de passe", text: $password)
            }
            Section("Dossiers à analyser") {
                ForEach(source.folders ?? []) { folder in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(folder.path)
                            Text(folder.category.label).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            source.folders?.removeAll { $0.id == folder.id }
                        } label: {
                            Image(systemName: "trash")
                        }
                        #if os(iOS)
                        .buttonStyle(.borderless)
                        #endif
                    }
                }
                ForEach(Source.Category.choices) { category in
                    Button {
                        picking = category
                    } label: {
                        Label("Ajouter un dossier : \(category.label)", systemImage: "folder.badge.plus")
                    }
                    .disabled(draft.url() == nil)
                }
                Text("Seuls ces dossiers sont analysés.")
                    .font(.caption).foregroundStyle(.secondary)
                TextField("Nom affiché", text: $source.name)
            }
            Section {
                Button("Enregistrer et analyser") {
                    model.addOrUpdate(draft, password: password)
                    dismiss()
                }
                .disabled(draft.url() == nil || (source.folders ?? []).isEmpty)
                if let existing {
                    Button("Supprimer ce dossier", role: .destructive) {
                        model.remove(existing)
                        dismiss()
                    }
                }
            }
        }
        .sheet(item: $picking) { category in
            NavigationStack {
                FolderPicker(source: draft, password: password, folder: "") { path in
                    var folders = source.folders ?? []
                    folders.removeAll { $0.path == path }
                    folders.append(.init(path: path, category: category))
                    source.folders = folders
                    picking = nil
                }
                .toolbar { Button("Annuler") { picking = nil } }
            }
            .preferredColorScheme(.dark)
        }
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle(existing == nil ? "Nouveau dossier" : "Modifier")
        .blackScreen()
        .onDisappear { discovery.stop() }
        .onAppear {
            discovery.start()
            if let existing, password.isEmpty {
                password = model.password(existing)
                port = existing.port.map(String.init) ?? ""
            }
        }
    }
}

/// Choix d'un dossier en parcourant le NAS.
struct FolderPicker: View {
    let source: Source
    let password: String
    /// Relatif à la racine du serveur.
    let folder: String
    let choose: (String) -> Void

    @State private var entries: [RemoteEntry] = []
    @State private var message = "Connexion…"

    var body: some View {
        List {
            if !folder.isEmpty {
                Button {
                    choose(folder)
                } label: {
                    Label("Choisir « \(folder) »", systemImage: "checkmark.circle")
                }
            }
            ForEach(entries.filter(\.isDirectory)) { entry in
                NavigationLink {
                    FolderPicker(source: source, password: password,
                                 folder: folder.isEmpty ? entry.name : folder + "/" + entry.name, choose: choose)
                } label: {
                    Label(entry.name, systemImage: "folder")
                }
            }
            if !message.isEmpty { Text(message).font(.caption) }
        }
        .navigationTitle(folder.isEmpty ? "Partages" : folder)
        .blackScreen()
        .task {
            var root = source
            root.path = ""
            root.folders = nil
            do {
                entries = try await NetworkBrowser.list(root, folder, password: password)
                message = ""
            } catch {
                message = error.localizedDescription
            }
        }
    }
}
