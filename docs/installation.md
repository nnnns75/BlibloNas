# Installer BlibloNas (essai technique)

## 1. Récupérer l'application
Sur GitHub, onglet Actions, dernière compilation réussie : télécharger `BlibloNas-tvOS` et
`BlibloNas-iOS`, puis décompresser pour obtenir les fichiers `.ipa`.

## 2. Apple TV, depuis le Deck
1. Une seule fois : `sudo systemctl enable --now avahi-daemon`
2. `scripts/atvloadly.sh start`
3. Apple TV : Réglages → Télécommandes et appareils → App Télécommande et appareils.
4. Sur le Deck, ouvrir http://127.0.0.1:5533, cliquer sur l'Apple TV et l'appairer.
5. Choisir `BlibloNas-tvOS.ipa`, saisir l'identifiant Apple créé pour cet usage, installer.

## 3. Résultats de l'essai
À remplir : variante atvloadly qui fonctionne, fluidité, format du fichier testé, date d'expiration.
