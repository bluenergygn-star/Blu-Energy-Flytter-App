# Play Store : ce qui reste avant l'envoi

1. Blue Energy valide les deux pages de ce dossier (remplir chaque `[À CONFIRMER]`) et les met en ligne sur son site.
2. Ajouter l'adresse de la politique dans `env.json` : `"PRIVACY_URL": "https://…"`. Sans elle, l'application n'affiche pas le lien.
3. Dans Play Console → Sécurité des données, donner l'adresse de `delete-account.html`.
4. Traiter les demandes « SUPPRESSION DE COMPTE » reçues dans la discussion du service client : la suppression se fait à la main côté serveur.
5. Fournir à Google un moyen de connexion pour l'examen (la connexion se fait par code email).

Construire le fichier Play : `flutter build appbundle --release --dart-define-from-file=env.json`

## Accès pour l'examinateur Google Play (« Sign-in details »)

La connexion se fait par code email, que Google ne peut pas recevoir. Depuis la version 1.0.0+2,
ces adresses ouvrent l'application avec des **données d'essai uniquement** (aucun appel au
serveur). Code : `270914`.

| Espace | Adresse |
|---|---|
| Client | `client@review.blue-energy.gn` |
| Livreur | `driver@review.blue-energy.gn` |
| Vendeur | `seller@review.blue-energy.gn` |

Texte à coller dans la console :

> Sign-in uses a one-time code sent by email. For review, enter one of the addresses below,
> tap "Recevoir le code" (Get the code), type 270914 and tap "Continuer" (Continue). No email
> is sent. These accounts show sample data only. To switch account, sign out from the profile
> screen.
