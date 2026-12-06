#!/usr/bin/env bash
# Installation du projet blue energy (macOS / Linux). Prérequis : Flutter installé.
set -e
cd "$(dirname "$0")"
flutter create --org com.blueenergy --project-name blue_energy --platforms android,ios .
if [ -f ios/Podfile ]; then
  sed -i.bak -E "s/^#? *platform :ios.*/platform :ios, '15.5'/" ios/Podfile && rm -f ios/Podfile.bak
fi
flutter pub get
echo "Terminé. Lancez : flutter run"
