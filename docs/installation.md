# Installer et régler BlibloNas

## Installation
1. Sur GitHub, onglet Actions, dernière compilation réussie : télécharger `BlibloNas-tvOS` (Apple TV)
   ou `BlibloNas-iOS` (iPad, iPhone), puis décompresser pour obtenir le fichier `.ipa`.
2. Installer le `.ipa` avec Sideloadly. Avec un identifiant Apple gratuit, l'opération est à refaire
   tous les 7 jours.

## Premier lancement
1. Accueil → « Ajouter mon NAS » : protocole (SMB conseillé, FTP ou SFTP), adresse, utilisateur, mot
   de passe, puis « Parcourir le NAS… » puis « Ajouter un dossier » : Films, Séries ou Mangas. Plusieurs dossiers possibles ; seuls ceux-là sont analysés. Les Blu-ray en dossier (BDMV) et les .m2ts se lisent, pas les images .iso.
2. Réglages → Services en ligne : clé TMDB (themoviedb.org → Paramètres → API) et clé OpenSubtitles
   (opensubtitles.com → API consumers). Puis « Récupérer à nouveau les affiches ».

Sans clé TMDB, les films et séries n'ont pas d'affiche ; les animés utilisent AniList.

## Profils
« Qui regarde ? » s'affiche au lancement : jusqu'à 4 profils (« Gérer les profils » pour renommer ou
supprimer). La progression existante revient au premier profil. La bibliothèque et les copies hors ligne
sont communes.

## Synchronisation entre appareils
Ajoutez les mêmes dossiers sur chaque appareil, en SMB, avec un utilisateur qui a le droit d'écrire sur
le partage. Position de lecture, « vu » et « Ma liste » passent par le fichier caché
`.bliblonas-sync.json` à la racine du partage.

## Hors ligne (iPhone, iPad)
Fiche d'un film ou d'un épisode → bouton de téléchargement. Les copies sont dans Accueil → « Hors ligne ».
L'application doit rester ouverte pendant la copie (NAS en SMB).

## Nommer les fichiers pour une bonne reconnaissance
- `Films/Dune (2021).mkv`
- `Series/Dark/Saison 1/Dark S01E02.mkv`
- `Animes/[Groupe] Titre - 27 [1080p].mkv`

## Pas encore disponible
Plex, Jellyfin, Emby, services cloud, Trakt, hors ligne sur Apple TV,
AFP, garantie Dolby Vision / Atmos.
