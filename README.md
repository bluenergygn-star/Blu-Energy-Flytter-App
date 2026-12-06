# blue energy — application mobile (Flutter, Android et iOS)

Une seule application pour les trois rôles. L'espace affiché dépend du rôle du compte, décidé par le serveur à la connexion (numéro de téléphone + code SMS, sans email ni mot de passe).

| Espace | Écrans |
|---|---|
| **Client** | Connexion · Accueil · Commande · Suivi (4 étapes) · Scanner pour confirmer · Signaler un problème · Dépôts (carte, disponibilité, fiche) · Chat service client · Chat livreur · Ma bouteille · Urgence fuite |
| **Livreur** | Mes courses · Fiche de la course · Scan au dépôt · En route · Pesée (obligatoire) · Contrôle sécurité et caisse · Reçu · Reprise du vide · Échec avec motif |
| **Vendeur** (nouveau) | Mon comptoir · Scanner une vente · Reprise du vide · Vente hors ligne · Mes ventes et synchro · Mon stock · Matériel · Réception du réassort · Demande de réassort · Bilan du jour et clôture |

## Installation

Prérequis : [Flutter](https://docs.flutter.dev/get-started/install) installé (`flutter doctor`).

```powershell
cd blue_energy_app
.\setup.ps1          # Windows  (ou ./setup.sh sous macOS / Linux)
flutter run
```

Le script `setup` génère les dossiers Android et iOS manquants avec `flutter create` (les fichiers déjà présents, dont `lib/`, le manifeste Android et l'`Info.plist` avec les permissions caméra, sont conservés), fixe iOS 15.5 minimum (exigé par le scanner) et télécharge les dépendances.

## Mode démonstration

Sans serveur configuré, l'application tourne avec les données des maquettes. Sur l'écran de connexion, trois boutons remplissent un compte de test :

- **Client** : numéro commençant par 62 (Aïssatou Bah)
- **Livreur** : numéro commençant par 66 (Mamadou Diallo)
- **Vendeur** : numéro commençant par 65 (Saran Keïta, Relais Taouyah)

N'importe quel code d'au moins 4 chiffres est accepté. Sur émulateur sans caméra, chaque écran de scan propose « Saisir le numéro à la main » (ex. `BLU-12K-004812`, `BLU-06K-001377`, `BLU-12K-004901` pour le réassort).

Pour tester le hors ligne : **Profil → Simuler une coupure de réseau**, faire des ventes, puis désactiver : les ventes partent seules vers le back-office.

## Espace vendeur : vente scannée, même hors ligne

1. Le vendeur scanne le QR de la collerette de la bouteille vendue. L'application vérifie le format (`BLU-06K-…` / `BLU-12K-…`), qu'elle n'a pas déjà été vendue et qu'il reste du stock.
2. Il choisit le type (échange ou 1re bouteille + consigne), le paiement, scanne le vide repris.
3. La vente est **enregistrée sur le téléphone** (`shared_preferences`) avec l'heure réelle du scan, le stock local est mis à jour tout de suite.
4. Elle entre dans une **file d'envoi** (`lib/state/app_state.dart`). Dès que le réseau revient (`connectivity_plus`, plus un essai toutes les 30 s), la file est envoyée dans l'ordre à l'API, avec une clé d'idempotence (l'identifiant de la vente) que le serveur utilise pour ignorer un doublon si un envoi est répété.
5. Le dashboard reçoit la vente, met à jour le stock du site, la carte des dépôts et la fiche du vendeur. S'il refuse (bouteille bloquée…), la vente passe en « refusée » chez le vendeur.

## Brancher Supabase

Le fichier `env.json` contient l'adresse du projet et la clé publique :

```bash
flutter run --dart-define-from-file=env.json
flutter build apk --split-per-abi --dart-define-from-file=env.json
```

Sans ce paramètre, l'application reste en mode démonstration.

Avec Supabase :
- Connexion par SMS (Supabase Auth, code à 6 chiffres). Le rôle vient du profil créé dans le dashboard : vendeur, livreur, sinon client.
- Au démarrage et après chaque synchronisation, l'application charge ses données de travail (`my_workspace`) : stock, matériel et réassort du vendeur, courses du livreur, commandes du client, dépôts et stock pour la carte.
- La file hors ligne envoie chaque action à la fonction `app_sync` avec son identifiant. Un refus métier (bouteille bloquée, déjà vendue…) est affiché, une erreur réseau est retentée.
- Le téléphone signale son état au dashboard (`device_heartbeat`) : en ligne, nombre d'envois en attente.

La base, les règles et l'installation sont décrites dans `../supabase/README.md`.

## Structure

```
lib/
  main.dart, app.dart          démarrage, choix de l'espace selon le rôle
  core/                        thème (charte), formats GNF, composants communs
  data/                        modèles, API, stockage local, données de démo
  state/app_state.dart         état, file hors ligne, synchronisation
  common/                      scanner QR, chat, carte, profil
  features/auth|client|driver|vendor/
```

## À faire ensuite

- Brancher l'API réelle et les notifications push (Firebase Cloud Messaging).
- Icône de l'application : `assets/images/logo.png` (par exemple avec le paquet `flutter_launcher_icons`).
- Vérifier le poids de l'APK (`flutter build apk --split-per-abi`, objectif < 15 Mo).
"# Blu-Energy-Flytter-App" 
"# Blu-Energy-Flytter-App" 
