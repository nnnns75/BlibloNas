# BlibloNas — Essai technique — Plan de réalisation

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prouver qu'une app lisant un MKV du NAS se compile gratuitement, s'installe depuis le Deck sur l'Apple TV (puis iPad/iPhone) et se renouvelle seule.

**Architecture:** Projet Xcode décrit par XcodeGen (deux cibles, iOS et tvOS, mêmes sources) et un paquet Swift `Core` sans interface, testé seul. GitHub Actions produit des IPA non signées ; atvloadly (podman, sur le Deck) et SideStore les signent.

**Tech Stack:** Swift, SwiftUI, XcodeGen, VLCKit via `https://github.com/tylerjonesio/vlckit-spm` version exacte `3.6.0` (produit et module `VLCKitSPM`), GitHub Actions `macos-15`, podman.

**Spec:** `docs/superpowers/specs/2026-12-19-lecteur-nas-design.md`

## Global Constraints

- Nom affiché : `BlibloNas`. Identifiant de l'app : `app.bliblonas.essai`.
- Dépôt public : aucun mot de passe, identifiant, adresse du NAS, clé d'API ni adresse e-mail personnelle dans le code, les journaux ou l'historique git (auteur des commits : adresse `noreply` de GitHub).
- L'utilisateur saisit lui-même tout mot de passe.
- Rien n'est installé sur le NAS ni sur le Raspberry Pi.
- Cibles minimales provisoires : iOS 16.0, tvOS 16.0.
- Pas de Swift sur le Deck : les tests tournent sur GitHub Actions.

## Review Focus

- Chemin avec espaces, accents, `#`, `[` `]` → l'URL SMB reste valide (test en tâche 1).
- Mauvais mot de passe ou NAS éteint → message d'erreur à l'écran, pas d'écran noir sans fin (tâche 2).
- Retour à la télécommande pendant la lecture → la lecture s'arrête, pas de son en arrière-plan (tâche 2).
- Deck en veille au moment du renouvellement → l'app expire ; la marche à suivre pour la relancer est notée (tâche 4).
- Interface web d'atvloadly sans authentification → accessible seulement depuis le Deck (tâche 3).

---

### Task 1: Squelette, `Core` et compilation en ligne

**Files:**
- Create: `project.yml`, `App/BlibloNasApp.swift`, `.gitignore`, `.github/workflows/build.yml`
- Create: `Core/Package.swift`, `Core/Sources/Core/SMBLocation.swift`
- Test: `Core/Tests/CoreTests/SMBLocationTests.swift`

**Interfaces:**
- Produces: `public struct SMBLocation { init(host: String, path: String); var url: URL? }` (`path` = `partage/dossier/fichier`) ; artefacts CI `BlibloNas-tvOS.ipa` et `BlibloNas-iOS.ipa`.

- [ ] **Step 1: Écrire le test**

```swift
func testEncodesSpecialCharacters() {
    let u = SMBLocation(host: "nas.local", path: "Films/Été #1 [HD].mkv").url
    XCTAssertEqual(u?.absoluteString, "smb://nas.local/Films/%C3%89t%C3%A9%20%231%20%5BHD%5D.mkv")
}
func testToleratesLeadingSlashAndBackslashes() {
    XCTAssertEqual(SMBLocation(host: " nas.local ", path: "\\Films\\a.mkv").url?.absoluteString,
                   "smb://nas.local/Films/a.mkv")
}
func testRejectsEmpty() {
    XCTAssertNil(SMBLocation(host: "", path: "Films/a.mkv").url)
    XCTAssertNil(SMBLocation(host: "nas.local", path: "").url)
}
```

- [ ] **Step 2: Écrire `SMBLocation`, le projet (cibles `BlibloNas-iOS` et `BlibloNas-tvOS`, écran affichant « BlibloNas ») et `build.yml`**

Le workflow : `swift test --package-path Core`, `brew install xcodegen`, `xcodegen generate`, puis pour chaque cible `xcodebuild -configuration Release` (sdk `appletvos` / `iphoneos`) avec `CODE_SIGNING_ALLOWED=NO`, copie du `.app` dans `Payload/`, zip en `.ipa`, `actions/upload-artifact`. `Info.plist` : `NSLocalNetworkUsageDescription` en français.

- [ ] **Step 3: Régler l'auteur git local avec l'adresse `noreply` et committer**

L'utilisateur fournit son adresse `noreply` (GitHub → Settings → Emails). Vérifier avec `git log --format=%ae`.

- [ ] **Step 4: Publier**

L'utilisateur crée le dépôt public vide `BlibloNas` et s'authentifie lui-même pour le premier `git push -u origin main`.

- [ ] **Step 5: Vérifier la compilation**

Dans l'onglet Actions : tests `SMBLocationTests` réussis, deux artefacts `.ipa` téléchargeables. En cas d'échec, corriger à partir du journal et recommencer.

### Task 2: Lecture d'un MKV du NAS

**Files:**
- Modify: `project.yml` (paquet VLCKit sur les deux cibles)
- Create: `App/ConnectView.swift`, `App/PlayerView.swift`, `Core/Sources/Core/PlaybackStatus.swift`
- Test: `Core/Tests/CoreTests/PlaybackStatusTests.swift`

**Interfaces:**
- Consumes: `SMBLocation`
- Produces: `public enum PlaybackStatus { case opening, playing, failed; static func resolve(hasError: Bool, hasVideo: Bool, secondsElapsed: Double) -> PlaybackStatus; var message: String? }`

- [ ] **Step 1: Écrire le test**

```swift
func testStates() {
    XCTAssertEqual(PlaybackStatus.resolve(hasError: false, hasVideo: false, secondsElapsed: 3), .opening)
    XCTAssertEqual(PlaybackStatus.resolve(hasError: false, hasVideo: true, secondsElapsed: 30), .playing)
    XCTAssertEqual(PlaybackStatus.resolve(hasError: true, hasVideo: false, secondsElapsed: 1), .failed)
    XCTAssertEqual(PlaybackStatus.resolve(hasError: false, hasVideo: false, secondsElapsed: 20), .failed)
    XCTAssertEqual(PlaybackStatus.failed.message,
                   "Lecture impossible. Vérifiez l’adresse, le chemin, l’utilisateur et le mot de passe.")
}
```

- [ ] **Step 2: Écrire l'énumération et les deux écrans**

`ConnectView` : champs Adresse, Chemin, Utilisateur, Mot de passe (`SecureField`), bouton « Lire » ; adresse, chemin et utilisateur mémorisés, mot de passe non conservé pendant l'essai. `PlayerView` : `VLCMediaPlayer` dans un `UIViewRepresentable`, options `:smb-user=` et `:smb-pwd=` sur le `VLCMedia` ; arrêt du lecteur à la fermeture de l'écran.

- [ ] **Step 3: Committer, pousser, vérifier** — tests réussis et deux `.ipa` produites.

### Task 3: Installation sur l'Apple TV depuis le Deck

**Files:**
- Create: `scripts/atvloadly.sh` (`start` | `stop` | `status`), `docs/installation.md`

- [ ] **Step 1: Activer la découverte réseau (inactive sur ce Deck)**

L'utilisateur lance : `sudo systemctl enable --now avahi-daemon`. Vérifier : `systemctl is-active avahi-daemon` → `active`.

- [ ] **Step 2: Écrire et lancer le script**

Base : `podman run -d --name=atvloadly --security-opt seccomp:unconfined --restart=always -p 127.0.0.1:5533:80 -v ~/.local/share/atvloadly:/data -v /var/run/dbus:/var/run/dbus -v /var/run/avahi-daemon:/var/run/avahi-daemon docker.io/bitxeno/atvloadly:latest`. Essayer sans `sudo` d'abord ; si l'Apple TV n'apparaît pas, essayer en mode `sudo podman` et noter la variante qui marche.

- [ ] **Step 3: Appairer** — Apple TV : Réglages → Télécommandes et appareils → App Télécommande et appareils ; page `http://127.0.0.1:5533` sur le Deck. Attendu : l'Apple TV listée comme connectée.

- [ ] **Step 4: Installer `BlibloNas-tvOS.ipa`** avec l'identifiant Apple dédié, saisi par l'utilisateur. Attendu : l'app s'ouvre. Si l'IPA non signée est refusée, noter l'erreur exacte et s'arrêter pour en parler.

- [ ] **Step 5: Essai de lecture** — un MKV habituel du NAS, idéalement HEVC 1080p avec DTS. Attendu : image et son fluides pendant 5 minutes ; mauvais mot de passe → message d'erreur ; retour → son coupé.

- [ ] **Step 6: Noter les résultats dans `docs/installation.md`, committer.**

### Task 4: Renouvellement automatique

**Files:**
- Modify: `scripts/atvloadly.sh`, `docs/installation.md`

- [ ] **Step 1: Faire démarrer atvloadly avec la session** (unité systemd utilisateur, ou système si `sudo podman` a été nécessaire). Vérifier après redémarrage du Deck : `scripts/atvloadly.sh status` → actif.
- [ ] **Step 2: Noter la date d'expiration affichée, puis la revérifier après 6 jours.** Attendu : date repoussée sans manipulation.
- [ ] **Step 3: Documenter la reprise si l'app a expiré, committer.**

### Task 5: iPad et iPhone

**Files:**
- Modify: `docs/installation.md`

- [ ] **Step 1: Relever les versions d'iOS/iPadOS et vérifier dans les tickets de SideStore qu'elles sont prises en charge.** Sinon, s'arrêter et proposer les options.
- [ ] **Step 2: Installer SideStore en suivant sa documentation à jour, puis `BlibloNas-iOS.ipa`.** Attendu : l'app s'ouvre et lit le même MKV.
- [ ] **Step 3: Après 6 jours, vérifier le renouvellement ; documenter et committer.**
