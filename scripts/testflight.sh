#!/usr/bin/env bash
# Visit Gubbio: prepara la build iOS per TestFlight / App Store con un comando.
#
#   1. va nella cartella del progetto (funziona da qualsiasi directory)
#   2. passa su main e scarica l'ultima versione (git pull)
#   3. flutter pub get + pod install
#   4. flutter build ipa (numero di build automatico, sempre crescente)
#   5. apre l'archivio in Xcode (Organizer): resta solo "Distribute App"
#
# Prima volta, per poterlo lanciare da qualsiasi terminale con "testflight":
#   bash scripts/testflight.sh --installa
set -euo pipefail

PROGETTO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$PROGETTO/scripts/testflight.sh"

verde() { printf '\n\033[1;32m▶ %s\033[0m\n' "$1"; }
rosso() { printf '\n\033[1;31m✖ %s\033[0m\n' "$1"; }

if [[ "${1:-}" == "--installa" ]]; then
  RC="$HOME/.zshrc"
  [[ "${SHELL:-}" == *bash ]] && RC="$HOME/.bash_profile"
  if grep -q "alias testflight=" "$RC" 2>/dev/null; then
    echo "Comando 'testflight' già installato in $RC"
  else
    printf '\n# Visit Gubbio: build iOS per TestFlight\nalias testflight="bash \\"%s\\""\n' "$SCRIPT" >> "$RC"
    echo "Fatto! Chiudi e riapri il terminale, poi scrivi:  testflight"
  fi
  exit 0
fi

cd "$PROGETTO"

verde "Progetto: $PROGETTO"

# File che Flutter rigenera da solo: li rimettiamo come su git (uno per
# volta, così un percorso che manca non blocca gli altri).
for f in pubspec.lock ios/Podfile.lock windows macos linux; do
  git checkout -- "$f" 2>/dev/null || true
done

# Le impostazioni iOS di questo Mac (firma/Team di Xcode, Pods) restano:
# servono per la build. Le mettiamo da parte durante il pull e poi le
# rimettiamo.
ALTRE="$(git status --porcelain --untracked-files=no | grep -v ' ios/' || true)"
if [[ -n "$ALTRE" ]]; then
  rosso "Ci sono modifiche non salvate nel progetto (fuori da ios/):"
  echo "$ALTRE"
  echo
  echo "Salvale o annullale (git stash) e rilancia 'testflight'."
  exit 1
fi

IOS_LOCALI=0
if [[ -n "$(git status --porcelain --untracked-files=no -- ios)" ]]; then
  IOS_LOCALI=1
  git stash push --quiet -m "testflight: impostazioni iOS locali" -- ios
fi

verde "Passo su main e scarico l'ultima versione"
git fetch origin
git checkout main
git pull --ff-only origin main

if [[ "$IOS_LOCALI" == 1 ]]; then
  if ! git stash pop --quiet; then
    rosso "Non riesco a rimettere le impostazioni iOS locali: sono salvate in 'git stash list'."
    exit 1
  fi
fi

verde "Dipendenze Flutter"
flutter pub get

verde "Dipendenze iOS (pod install)"
(cd ios && pod install)

# Numero di build = data e ora (es. 2612071530): sempre più alto del
# precedente, così App Store Connect non rifiuta mai il caricamento.
BUILD="$(date +%y%m%d%H%M)"
VERSIONE="$(grep '^version:' pubspec.yaml | sed 's/version: *//; s/+.*//')"

verde "Build iOS: versione $VERSIONE, build $BUILD (qualche minuto...)"
flutter build ipa --release --build-number="$BUILD"

ARCHIVIO="$PROGETTO/build/ios/archive/Runner.xcarchive"
if [[ ! -d "$ARCHIVIO" ]]; then
  rosso "Archivio non trovato: $ARCHIVIO"
  exit 1
fi

verde "Fatto! Apro Xcode: premi \"Distribute App\" → App Store Connect"
open "$ARCHIVIO"
