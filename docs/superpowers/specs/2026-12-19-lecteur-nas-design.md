# BlibloNas — fiche de conception (2026-12-19)

Nom de l’app : « BlibloNas ». Elle a son propre nom et sa propre icône.

## But
Un lecteur vidéo personnel dans l'esprit d'Infuse, sur Apple TV, iPad et iPhone, qui lit les films
et séries rangés sur un NAS QNAP, avec une bibliothèque illustrée et en français.

## Objectifs de la première version
- Ajouter le NAS (adresse, utilisateur, mot de passe) et choisir les dossiers à lire, en SMB.
- Parcourir les dossiers et lancer n'importe quelle vidéo.
- Bibliothèque Films, Séries et Animés (saisons, épisodes), avec affiches récupérées automatiquement
  en ligne, titres et résumés en français (TMDB).
- Animés : AniList en secours si TMDB ne trouve rien (affiche ; résumé alors en anglais). Prise en
  charge des noms de type « [Groupe] Titre - 27 [1080p] » et de la numérotation continue des épisodes.
  Un dossier du NAS peut être déclaré comme dossier d'animés.
- Fichier non reconnu : il reste visible et lisible sous son nom de fichier.
- Lecture MKV, MP4, AVI, H.264, HEVC, DTS, AC3 ; sous-titres intégrés et fichiers .srt/.ass voisins.
- Choix de la piste audio et des sous-titres ; reprise de lecture ; marque « vu ».
- Langues préférées réglables (audio et sous-titres), avec un réglage distinct pour les animés
  (par exemple japonais sous-titré français) ; sous-titres forcés ; choix mémorisé par série.
- Apparence des sous-titres (taille, couleur, fond) et décalage du son ou des sous-titres.
- Recherche et téléchargement de sous-titres en ligne (OpenSubtitles, clé gratuite saisie dans les
  réglages, nombre de téléchargements quotidiens limité).

## Interface
Belle et soignée, inspirée de l'organisation d'Infuse sans en copier les visuels : accueil avec
« Reprendre » et « Ajouts récents », grilles d'affiches, fiche avec image de fond, résumé et épisodes,
menu des pistes accessible pendant la lecture. Maquettes validées avant de coder l'interface.
- Interface en français, utilisable à la télécommande (Apple TV) et au doigt (iPad, iPhone).

## Plus tard (hors première version)
Synchro entre appareils, Jellyfin, Plex, services cloud, téléchargement hors ligne, Trakt,
correction manuelle d'une mauvaise identification.

## Ce qu'on ne fait pas
- Égaler Infuse sur Dolby Vision, HDR et Atmos.
- Copier le code, le nom ou les visuels d'Infuse.
- Publier sur l'App Store.
- Installer quoi que ce soit sur le NAS ou sur le Raspberry Pi (Pi-hole inchangé).

> Décision du 2026-12-19 : application complète sans étape d’essai, SMB, FTP et SFTP (pas d’AFP),
> présentation façon Netflix sur fond noir, vues liste et affiches dans les dossiers, installation par
> Sideloadly.

L'app serait un échec si elle compilait mais saccadait sur les fichiers habituels du NAS, ou si le
renouvellement hebdomadaire demandait une manipulation à chaque fois.

## Contraintes
- Développement sur Steam Deck (SteamOS, x86_64), pas de Mac.
- Identifiant Apple gratuit : signature valable 7 jours, 3 apps installées au maximum par appareil.
- NAS TS-431P et Raspberry Pi 2 : processeurs 32 bits, incapables de faire tourner atvloadly.
- Dépôt GitHub public : aucun mot de passe, identifiant, adresse du NAS ni clé d'API dans le code
  ou l'historique. La clé TMDB (gratuite) se saisit dans les réglages de l'app.
- tvOS ne garantit pas la conservation des données locales : la base de la bibliothèque doit pouvoir
  être reconstruite à partir du NAS. Les positions de lecture sont gardées dans un petit stockage
  préservé ; leur perte reste possible en cas de réinstallation complète.
- Mot de passe du NAS dans le trousseau de l'appareil.

## Approches envisagées
| Approche | Avantage | Inconvénient |
|---|---|---|
| **A. SwiftUI + VLCKit (retenue)** | une base pour les 3 appareils, presque tous les formats | HDR/Atmos en retrait |
| B. SwiftUI + lecteur Apple (AVPlayer) | meilleur rendu HDR, app légère | ni MKV ni DTS |
| C. App web | aucune signature | pas de SMB, formats limités, inadaptée à l'Apple TV |

A est retenue car les fichiers d'un NAS sont souvent en MKV.

## Chaîne de fabrication
1. Code Swift écrit sur le Deck, poussé sur GitHub (dépôt public).
2. GitHub Actions (Mac en ligne, gratuit pour un dépôt public) compile des IPA non signées iOS et tvOS.
3. Apple TV : atvloadly, en conteneur sur le Deck, signe, installe et renouvelle.
4. iPad et iPhone : SideStore installe et renouvelle sur l'appareil.
5. Mises à jour : nouvelle IPA téléchargée sur le Deck puis installée par le même chemin.

xtool (compilation iOS sous Linux) reste un secours pour l'iPhone et l'iPad ; il ne gère pas tvOS.

Le Deck doit être allumé, éveillé et sur le réseau de la maison au moins une fois tous les 7 jours.
Utiliser un identifiant Apple créé pour cet usage ; l'utilisateur saisit lui-même son mot de passe.

## Étape 1 : essai technique (avant le lecteur)
Une app qui affiche un écran et lit un fichier MKV du NAS avec VLCKit.
Réussite : compilée par GitHub Actions, installée sur l'Apple TV depuis le Deck, lecture fluide,
renouvellement automatique constaté. Puis même essai sur iPad et iPhone.

Non vérifié à ce jour, donc à lever par cet essai :
- atvloadly sur SteamOS (conteneur, accès à Avahi et D-Bus) ;
- VLCKit sur tvOS via la compilation en ligne ;
- SideStore avec la version d'iOS de l'utilisateur (un signalement de casse vise iOS 26.4).

Si atvloadly échoue sur le Deck : Raspberry Pi 4 ou 5, ou compte développeur (99 €/an). Le choix
revient à l'utilisateur.

## Parties de l'application
- **Sources** : connexion SMB, liste des dossiers et fichiers.
- **Analyse** : nom de fichier → titre, année, saison, épisode.
- **Métadonnées** : recherche TMDB en français, AniList en secours pour les animés, cache des affiches.
- **Bibliothèque** : films, séries, animés, état vu et positions.
- **Lecteur** : VLCKit, commandes, pistes, sous-titres.
- **Interface** : SwiftUI partagée, adaptée à la télécommande et au tactile.

Sources, Analyse et Bibliothèque ne dépendent pas de l'interface et sont testées automatiquement.

## Laissé au réalisateur
Choix de la bibliothèque SMB pour parcourir (VLCKit ou autre), format de stockage, habillage visuel,
version minimale d'iOS/tvOS (à fixer d'après les appareils réels).

## À obtenir de l'utilisateur
Version d'iOS/iPadOS et de tvOS, compte GitHub, identifiant Apple dédié, clé TMDB (première version).
