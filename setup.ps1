# Installation du projet blue energy (Windows PowerShell)
# Prérequis : Flutter installé (flutter doctor sans erreur bloquante).
# Usage : clic droit > Exécuter avec PowerShell, ou dans un terminal : .\setup.ps1

Set-Location $PSScriptRoot
Write-Host "1/3 Génération des dossiers Android et iOS (les fichiers existants sont conservés)..."
flutter create --org com.blueenergy --project-name blue_energy --platforms android,ios .
Write-Host "2/3 iOS : version minimale 15.5 (exigée par le scanner)..."
if (Test-Path "ios/Podfile") {
  (Get-Content "ios/Podfile") -replace "^#?\s*platform :ios.*", "platform :ios, '15.5'" | Set-Content "ios/Podfile"
}
Write-Host "3/3 Téléchargement des dépendances..."
flutter pub get
Write-Host ""
Write-Host "Terminé. Lancez l'application avec : flutter run"
