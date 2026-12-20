<p align="center"><img src="Resources/Common.xcassets/Logo.imageset/image@2x.png" width="140" alt="Logo BlibloNas"></p>

# BlibloNas

Vos films, séries et mangas rangés sur votre NAS, présentés avec leurs affiches et lus sur **Apple TV,
iPad et iPhone**.

> Les captures viennent du simulateur d’Apple. Les titres, les affiches et les personnes sont **inventés**.

## Profils

| Apple TV | iPhone |
|---|---|
| ![Qui regarde sur Apple TV](docs/screenshots/tv-profils.png) | <img src="docs/screenshots/iphone-profils.png" width="250" alt="Qui regarde sur iPhone"> |

## Apple TV

![Accueil sur Apple TV](docs/screenshots/tv-accueil.png)

| Bibliothèque | Fiche d’un film |
|---|---|
| ![Bibliothèque](docs/screenshots/tv-bibliotheque.png) | ![Fiche](docs/screenshots/tv-fiche.png) |

## iPhone

| Accueil | Bibliothèque | Fiche | Dossiers |
|---|---|---|---|
| ![Accueil](docs/screenshots/iphone-accueil.png) | ![Bibliothèque](docs/screenshots/iphone-bibliotheque.png) | ![Fiche](docs/screenshots/iphone-fiche.png) | ![Dossiers](docs/screenshots/iphone-dossiers.png) |

## iPad

<p align="center"><img src="docs/screenshots/ipad-accueil.png" width="600" alt="Accueil sur iPad"></p>

## Fonctions

- **NAS** en SMB (Samba), FTP ou SFTP, avec détection sur le réseau local.
- **Dossiers choisis** par catégorie : Films, Séries, Mangas.
- **Bibliothèque automatique** : affiches, résumés, genres, distribution (TMDB, AniList pour les animés),
  sagas, saisons et épisodes.
- **Reprise** de la lecture ou retour au début, marque « déjà vu », liste de favoris, recherche.
- **Profils** : jusqu’à 4, avec surnom et avatar ; chacun sa progression, sa liste et ses langues.
- **Masquer** un fichier, un dossier ou un titre (rien n’est supprimé du NAS), et le réafficher.
- **Synchronisation** entre Apple TV, iPad et iPhone : position, « vu » et « Ma liste », par un fichier sur
  le NAS (SMB), sans compte ni serveur.
- **Hors ligne** (iPhone, iPad) : films et épisodes copiés depuis le NAS (SMB), reprise après coupure.
- **Lecteur** VLC : choix de la langue et des sous-titres, recherche sur OpenSubtitles appliquée pendant
  la lecture, avance rapide, chapitres, vitesse, format d’image, épisode suivant.
- **Blu-ray en dossier** (`BDMV`) : lecture du film principal, sans les menus du disque.

## Android TV

Les mêmes fonctions sur Android TV 8 et plus (NAS en SMB, sans le hors-ligne), avec la même
synchronisation que les appareils Apple.

1. Onglet [Actions](../../actions/workflows/android.yml), dernière compilation réussie : télécharger
   `BlibloNas-AndroidTV`, décompresser.
2. Installer le `.apk` sur le téléviseur (application « Downloader », « Send Files to TV », clé USB ou
   `adb install`), en autorisant les sources inconnues.

Pour que les mises à jour s’installent par-dessus, le dépôt doit avoir le secret `ANDROID_KEYSTORE`
(un magasin de clés Java en base64, alias et mot de passe `bliblonas`).

## Installation sur Apple

1. Onglet [Actions](../../actions/workflows/build.yml), dernière compilation réussie : télécharger
   `BlibloNas-tvOS` (Apple TV) ou `BlibloNas-iOS` (iPad, iPhone), puis décompresser pour obtenir le `.ipa`.
   Un compte GitHub est nécessaire pour le téléchargement.
2. Installer le `.ipa` avec [Sideloadly](https://sideloadly.io). Avec un identifiant Apple gratuit,
   l’opération est à refaire tous les 7 jours.

Le premier réglage et le nommage des fichiers sont décrits dans [docs/installation.md](docs/installation.md).
iOS 16 et tvOS 16 au minimum.

## Compiler soi-même

```sh
brew install xcodegen
xcodegen generate
open BlibloNas.xcodeproj
```

Les tests du cœur de l’application (paquet `Core`) : `swift test --package-path Core`, ou
`scripts/test-core.sh` sous Linux avec Podman. Pour intégrer vos clés à la compilation sur GitHub,
créez les secrets de dépôt `TMDB_KEY` et `OPENSUBTITLES_KEY` ; sinon, saisissez-les dans les réglages.

## Limites

- Les images disque `.iso` (Blu-ray, DVD) ne sont pas lues.
- AFP n’est pas pris en charge.
- Pas de Plex, Jellyfin, Emby, services cloud ou Trakt.
- Dolby Vision et Atmos ne sont pas garantis.

## Crédits

Lecture : [VLCKit](https://code.videolan.org/videolan/VLCKit). Accès SMB :
[AMSMB2](https://github.com/amosavian/AMSMB2) (LGPL 2.1). Sous-titres : OpenSubtitles.
Informations sur les animés : AniList.
Ce produit utilise l’API TMDB mais n’est ni approuvé ni certifié par TMDB.
