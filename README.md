# blue energy — application mobile (Flutter, Android et iOS)

Une seule application pour les trois rôles. L'espace affiché dépend du rôle du compte, décidé par le serveur à la connexion (adresse email + code à usage unique envoyé par email).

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

- **Client** : `aissatou@demo.blue-energy.gn` (Aïssatou Bah)
- **Livreur** : `mamadou@demo.blue-energy.gn` (Mamadou Diallo)
- **Vendeur** : `saran@demo.blue-energy.gn` (Saran Keïta, Relais Taouyah)

N'importe quel code à 4 chiffres est accepté. Sur émulateur sans caméra, chaque écran de scan propose « Saisir le numéro à la main » (ex. `BLU-12K-004812`, `BLU-06K-001377`, `BLU-12K-004901` pour le réassort).

Pour tester le hors ligne : **Profil → Simuler une coupure de réseau**, faire des ventes, puis désactiver : les ventes partent seules vers le back-office.

## Espace vendeur : vente scannée, même hors ligne

1. Le vendeur scanne le QR de la collerette de la bouteille vendue. L'application vérifie le format (`BLU-06K-…` / `BLU-12K-…`), qu'elle n'a pas déjà été vendue et qu'il reste du stock.
2. Il choisit le type (échange ou 1re bouteille + consigne), le paiement, scanne le vide repris.
3. La vente est **enregistrée sur le téléphone** (`shared_preferences`) avec l'heure réelle du scan, le stock local est mis à jour tout de suite.
4. Elle entre dans une **file d'envoi** (`lib/state/app_state.dart`). Dès que le réseau revient (`connectivity_plus`, plus un essai toutes les 30 s), la file est envoyée dans l'ordre à l'API, avec une clé d'idempotence (l'identifiant de la vente) que le serveur utilise pour ignorer un doublon si un envoi est répété.
5. Le dashboard reçoit la vente, met à jour le stock du site, la carte des dépôts et la fiche du vendeur. S'il refuse (bouteille bloquée…), la vente passe en « refusée » chez le vendeur.

## Brancher le back-office (Supabase)

```bash
flutter run --dart-define-from-file=env.json
```

`env.json` contient `SUPABASE_URL` et `SUPABASE_KEY` (clé publiable). Sans ces valeurs, l'application tourne en démonstration. `SUPPORT_PHONE` (facultatif, ex. `+224620000000`) est le numéro du service client : sans lui, les boutons d'appel ne sont pas affichés. La connexion se fait avec un code à 6 chiffres envoyé par email : activez le fournisseur Email dans Supabase Auth et configurez son modèle pour envoyer un code OTP. Chaque compte de l'application doit avoir une adresse email et un numéro de téléphone dans `profiles`; l'email sert à la connexion et le numéro reste utilisé par les fonctions métier. Voir `supabase/README.md`.

Pour les comptes qui utilisaient déjà le SMS, faites rattacher leur adresse email vérifiée à leur utilisateur Auth existant avant de basculer l'application. Ajouter une adresse à `profiles.email` seule ne migre pas une ancienne identité Auth liée uniquement au téléphone.

Fonctions de la base appelées par l'application (`lib/data/api_client.dart`) :

| Fonction | Usage |
|---|---|
| `app_sync` | ventes, réassorts, commandes, livraisons, horaires, remises |
| `cancel_order`, `confirm_delivery` | annulation et confirmation par le client |
| `my_workspace` | profil, courses du livreur, stock et réassort du vendeur |
| `my_orders`, `vendor_orders`, `public_sites` | suivi des commandes et des points de vente |
| `my_notifications`, `mark_notifications_read` | notifications |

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

## Publier sur Android (Play Store)

1. La clé de signature est dans `android/app/upload-keystore.jks`, ses mots de passe dans `android/key.properties` (ces deux fichiers ne doivent jamais être publiés). **Sauvegardez-les hors de l'ordinateur** : sans eux, impossible de publier une mise à jour. Sans `key.properties`, le build release est signé avec la clé debug (usage local uniquement).
2. Générer le paquet : `flutter build appbundle --release --dart-define-from-file=env.json` (Play Store) ou `flutter build apk --release --split-per-abi --dart-define-from-file=env.json` (APK par architecture).
3. Renseigner `SUPPORT_PHONE` dans `env.json` pour afficher les boutons d'appel au service client.

## Reste à faire

- Test complet sur un vrai serveur (nécessite l'envoi d'emails pour le code de connexion).
- Notifications push iOS : clé APNs Apple en attente (hors périmètre actuel).
- Appels masqués livreur–client : nécessitent un service de téléphonie, non inclus.
