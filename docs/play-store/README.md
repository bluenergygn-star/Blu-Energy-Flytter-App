# Play Store : ce qui reste avant l'envoi

1. Blue Energy valide les deux pages de ce dossier (remplir chaque `[À CONFIRMER]`) et les met en ligne sur son site.
2. Ajouter l'adresse de la politique dans `env.json` : `"PRIVACY_URL": "https://…"`. Sans elle, l'application n'affiche pas le lien.
3. Dans Play Console → Sécurité des données, donner l'adresse de `delete-account.html`.
4. Traiter les demandes « SUPPRESSION DE COMPTE » reçues dans la discussion du service client : la suppression se fait à la main côté serveur.
5. Fournir à Google un moyen de connexion pour l'examen (la connexion se fait par code email).

Construire le fichier Play : `flutter build appbundle --release --dart-define-from-file=env.json`
