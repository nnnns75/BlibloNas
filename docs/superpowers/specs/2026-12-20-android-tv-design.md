# BlibloNas pour Android TV

Approuvé le 2026-12-20.

## But
Les mêmes fonctions que sur Apple TV, sur Android TV 8 et plus, pilotées à la télécommande.
Pas de téléchargement hors ligne. Fond noir façon Netflix, interface en français.

## Choix
Application native (Kotlin, Compose for TV), libVLC pour la lecture, smbj pour le NAS (SMB seulement).
Écartées : une couche multiplateforme (rien à réutiliser du code Swift, lecteur vidéo moins bien servi).

## Compatibilité avec l'application Apple
Mêmes fichiers de synchronisation sur le NAS (`.bliblonas-sync[-profil].json` à la racine du partage) :
mêmes clés (chemin dans le NAS, identifiant de titre), dates en secondes depuis le 1er janvier 2001.

## Plan
1. `android/core` (Kotlin pur, testé) : noms de fichiers, bibliothèque, progression, pistes, profils,
   synchronisation, TMDB / AniList / OpenSubtitles.
2. NAS : détection, dossiers typés, analyse, Blu-ray (plus gros clip).
3. Écrans : accueil, bibliothèque, fiche, dossiers, recherche, réglages, profils, masqués.
4. Lecteur.
5. Essai sur émulateur avec un serveur Samba, puis APK par GitHub Actions (`.github/workflows/android.yml`).

## Contraintes
Dépôt public : aucun mot de passe, adresse, clé ou donnée personnelle dans le code ou l'historique.
Les clés TMDB et OpenSubtitles viennent des secrets du dépôt à la compilation.
