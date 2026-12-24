# blue energy · base Supabase

Projet : `https://igishvuawizdccavbtwx.supabase.co`

Une seule base pour l'application mobile (client, livreur, vendeur), WhatsApp, le centre d'appel et le dashboard.

## 1. Créer le schéma

> **Attention, base en service : ne rejouez ni `installation_complete.sql` ni `migrations/20261209000001_online_payment.sql`.** Le dashboard a modifié `payment_target` sur la base pour éviter qu'un client paie deux fois ; ces fichiers remettraient l'ancienne version. Ils ne servent qu'à installer une base **vide**.
>
> Sur une base vide : coller **`installation_complete.sql`** dans le SQL Editor et lancer. Ce fichier contient les migrations ci-dessous. Les fichiers séparés servent à la CLI Supabase.

Dans Supabase → **SQL Editor**, exécuter dans l'ordre (copier-coller le contenu de chaque fichier, puis **Run**) :

1. `migrations/20261129000001_schema.sql` : tables, sécurité par rôle, temps réel
2. `migrations/20261129000002_functions.sql` : fonctions appelées par l'application
3. `migrations/20261129000003_views.sql` : vues du dashboard
4. `migrations/20261206000001_notifications.sql` : notifications (client, livreur, vendeur) et annulation de commande
5. `migrations/20261207000001_vendor_orders.sql` : espace vendeur — suivi des commandes du site, notifications de commande pour le vendeur, nom du client à la vente
6. `migrations/20261207000002_confirm_delivery.sql` : le client scanne sa bouteille à la réception
7. `migrations/20261208000001_one_role_per_phone.sql` : un numéro de téléphone = une seule catégorie (client, livreur ou vendeur)
8. `migrations/20261208000002_site_hours.sql` : heures d'ouverture des points de vente, réglées par le vendeur (statut Ouvert / Fermé automatique)
9. `migrations/20261208000003_refill_history.sql` : historique des recharges du client (`my_orders` complet)
10. `migrations/20261210000001_client_profile_name.sql` : modification du nom par le client dans l'application
11. `migrations/20261214000001_email_login_profiles.sql` : un email sans profil n'ouvre aucun espace (plus de client sans numéro) ; vue `v_accounts_missing_contact` des comptes sans email ou sans numéro
12. `migrations/20261214000003_chat.sql` : discussion client ↔ service client / livreur (`chat_messages`, `chat_send`)
13. `migrations/20261215000001_app_gaps.sql` : point GPS des commandes (`set_order_location`, `driver_order_locations`), prix du matériel (`catalog_prices`), espace privé `complaint-photos` pour les photos de signalement (`complaints.photo_url` = chemin du fichier)
14. `migrations/20261215000002_sites_list.sql` : `public_sites` renvoie aussi le nom, le type, l'adresse et la position des points de vente
15. `migrations/20261224000001_choose_role.sql` : le livreur ou vendeur choisit son rôle à l'inscription, confirmé par l'administrateur (`v_role_requests`, `approve_role_request(id, code_point_de_vente)`, `reject_role_request(id)`) ; confirmé, il choisit son espace à la connexion
15. `seed.sql` : données de démonstration (facultatif ; les heures sont recalées sur l'heure d'exécution)

Avec la CLI Supabase, ces commandes font la même chose :

Pas sur la base en service (`db push` rejouerait aussi les anciens fichiers) :

```bash
supabase link --project-ref igishvuawizdccavbtwx
supabase db push
psql "<chaîne de connexion>" -f supabase/seed.sql   # facultatif
```

## 2. Créer le premier administrateur

1. SQL Editor :
   ```sql
   insert into public.profiles (full_name, email, role)
   values ('Votre nom', 'vous@blue-energy.gn', 'admin');
   ```
2. **Authentication → Users → Add user** : même email et un mot de passe. Le compte est relié automatiquement au profil administrateur.
3. Connexion au dashboard avec cet email et ce mot de passe.

Les autres comptes (vendeurs, livreurs, dispatch, agents, comptable) se créent ensuite depuis le dashboard.

## 3. Activer la connexion par email (application mobile)

**Authentication → Sign In / Providers → Email** : activer la connexion par email et configurer l'envoi d'un code OTP (modèle email avec `{{ .Token }}`). L'application demande ce code et vérifie son usage unique auprès de Supabase Auth.

Chaque compte de l'application doit avoir une adresse email unique dans `profiles.email` et conserver son numéro dans `profiles.phone`. Les adresses doivent être ajoutées par l'équipe avant que les utilisateurs puissent se connecter : un email inconnu n'obtient aucun espace (modèle de mise à jour : `ajouter_emails.sql`; `select * from v_accounts_missing_contact` doit être vide). Le rôle reste celui du profil serveur. Pour les comptes qui utilisaient déjà le SMS, rattachez leur adresse email vérifiée à leur utilisateur Supabase Auth actuel avant le déploiement : modifier `profiles.email` seul ne migre pas une identité Auth liée uniquement à un numéro de téléphone.

Pour le développement, configurez un fournisseur SMTP dans Supabase afin que les codes arrivent dans les boîtes email de test. En mode démonstration local (sans `SUPABASE_URL`), les trois profils de test préremplissent `aissatou@demo.blue-energy.gn`, `mamadou@demo.blue-energy.gn` et `saran@demo.blue-energy.gn`; n'importe quel code à 4 chiffres est accepté.

À la première connexion, le compte Auth est relié au profil existant par son adresse email. Un email qui ne correspond pas à un profil d'application n'aura pas de rôle d'application; ajoutez les adresses autorisées aux profils avant le déploiement.

## Ce que contient la base

| Domaine | Tables |
|---|---|
| Sites | `sites` (dépôts, points relais), `site_stock` (pleines / vides par format) |
| Comptes | `profiles` (rôle, site du vendeur, état du téléphone) |
| Clients | `customers` (fiche unique par numéro), `addresses` (repère + GPS) |
| Parc | `bottles` (série, requalification, statut, poids), `bottle_movements` |
| Commandes | `orders` (tous canaux), `order_events` (historique des statuts) |
| Vendeurs | `vendor_sales`, `equipment`, `accessory_sales`, `restocks`, `restock_items`, `restock_requests`, `day_closures`, `sync_log` |
| Caisse | `payments` (consignes comptées à part), `prices` |
| Relation client | `complaints` (dont urgences fuite), `messages` |
| Notifications | `notifications` (une ligne par personne prévenue, lue ou non) |

Règles inscrites dans la base :

- **Pas de livraison clôturée sans poids** (contrainte `delivered_needs_weight`).
- **Vente hors ligne** : `scanned_at` garde l'heure réelle du scan, `received_at` l'heure d'arrivée. La colonne `offline` est calculée.
- **Idempotence** : chaque envoi du téléphone porte un identifiant (`client_id` / `client_ref`). Un envoi répété après une coupure n'est compté qu'une fois.
- **Contrôles de vente** : une bouteille bloquée, déjà chez un client, perdue ou en réparation est refusée ; le refus est visible par le vendeur et au dashboard.
- **Sécurité par rôle (RLS)** : le personnel voit tout ; un vendeur ne voit que son site ; un livreur ses courses ; un client ses commandes et sa bouteille ; un visiteur non connecté seulement les dépôts, le stock et les prix.

## Fonctions appelées par l'application

| Fonction | Usage |
|---|---|
| `app_sync(p_type, p_id, p)` | point d'entrée unique de la file hors ligne : ventes, accessoires, clôture, réassort, commandes, livraisons |
| `my_workspace()` | données de travail selon le rôle (stock, matériel, réassort, courses, commandes) |
| `device_heartbeat(...)` | état du téléphone (en ligne, envois en attente) pour le dashboard |
| `my_notifications(p_since)` | mes notifications, les plus récentes d'abord |
| `mark_notifications_read(p_ids)` | marque des notifications comme lues (toutes si vide) |
| `cancel_order(p_ref)` | annulation d'une commande, possible tant que la bouteille n'est pas préparée |
| `confirm_delivery(p_ref, p_bottle)` | le client confirme la livraison en scannant la bouteille reçue ; refusée et signalée si ce n'est pas celle de sa commande |
| `my_orders()` | mes commandes (statut, type, article, point de vente, bouteille préparée, poids, livreur, adresse, créneau, paiement, montant) |
| `vendor_hand_over(p_ref)` | achat au point de vente : le vendeur remet la commande au client (aussi via `app_sync('handover', …)`) |
| `vendor_orders(p_since)` | commandes de clients rattachées au site du vendeur (client, adresse, livreur, statut), 200 au plus |

Le dossier `test/` contient le script qui a servi à vérifier ces fonctions sur PostgreSQL 16 (vente, doublon, bouteille déjà vendue ou bloquée, consigne, réassort, livraison refusée sans poids, cloisonnement par rôle).

## Notifications

Chaque événement crée une notification pour la personne concernée (triggers de la migration `20261206000001`). L'application les récupère avec `my_notifications` et les affiche en bannière, ou dans la barre d'état du téléphone si elle est en arrière-plan.

| Qui | Événements |
|---|---|
| Client | commande confirmée (prise par WhatsApp ou téléphone), livreur affecté, bouteille préparée, livreur en route, livraison effectuée, livraison clôturée, livraison non aboutie, commande annulée, signalement pris en charge ou résolu, message |
| Livreur | nouvelle course, course retirée (réaffectée), course annulée par le client, message |
| Vendeur | réassort en route, réassort reçu ou incomplet, demande de réassort planifiée / livrée / annulée, stock sous le seuil, vente refusée après coup, écart de stock à la clôture, signalement matériel pris en charge, commande du site (rattachée, affectée, préparée, en route, livrée, annulée) |

Règle : on ne prévient jamais quelqu'un de sa propre action (l'application l'affiche déjà elle-même). L'écart de stock fait exception.

**Nouveau statut `annulee`** : le client peut annuler tant que la commande est `recue` ou `affectee`. Le dashboard doit le reconnaître dans ses filtres et ses libellés de statut.

Test : `test/test_notifications.sql` (31 contrôles : qui est prévenu, qui ne l'est pas, cloisonnement par rôle, droits d'écriture).

## Commandes et clients du vendeur

Le vendeur suit dans son application les commandes dont `orders.site_id` est son site : c'est le dispatch qui rattache une commande à un site depuis le dashboard. `vendor_orders()` les renvoie (réservé aux comptes vendeur, un vendeur ne voit jamais un autre site). Un livreur ou un client qui l'appelle reçoit une erreur `42501`.

À chaque étape (rattachée au site, livreur affecté, préparée, en route, livrée, non aboutie, annulée), les vendeurs actifs du site reçoivent une notification `siteOrder` (trigger `on_site_order_notify`).

Les clients du vendeur ne sont pas une table à part : l'application les regroupe par numéro à partir des commandes du site et des ventes au comptoir. Le nom saisi à la vente (`customerName`) crée la fiche dans `customers` si le numéro est nouveau ; un nom déjà connu n'est jamais écrasé.

Test : `test/test_vendor_orders.sql` (19 contrôles). Ordre : `00_supabase_stub`, migrations 1 à 5, seed, puis le test.

## Bouteille scannée par le client

À la livraison, le client scanne la collerette de la bouteille reçue. `confirm_delivery` la compare à `orders.bottle_serial`, la bouteille scannée par le livreur à la préparation :
- identique : la commande passe à `cloturee` ;
- différente : un signalement `bouteille` est ouvert pour le dispatch (une seule fois par bouteille scannée) et la commande reste `livree` ;
- aucune bouteille enregistrée pour la commande : confirmation acceptée, marquée « non vérifiée ».

Test : `test/test_confirm_delivery.sql`. Ordre : `00_supabase_stub`, migrations 1 à 8, seed, puis le test.

## Un numéro = une seule catégorie

Un numéro de téléphone ne peut être que **client, livreur ou vendeur** (ou personnel du dashboard), jamais deux. La catégorie vient du profil côté serveur, pas du téléphone (migration `20261208000001_one_role_per_phone.sql`) :
- les numéros sont enregistrés sous une seule forme (`224XXXXXXXXX`) : « 622 45 00 99 » et « +224622450099 » sont le même numéro ;
- créer un second compte sur un numéro déjà pris est refusé avec un message clair (« Le numéro … est déjà utilisé par un compte client… ») ; pour faire d'un client un livreur, changez son rôle au lieu de créer un nouveau compte ;
- un compte qui change de catégorie perd sa fiche client (`customers.profile_id`), et `current_customer_id()` ne répond que pour un compte `client` ;
- `app_sync` réserve chaque envoi à sa catégorie : commande → client, livraison → livreur, vente et réassort → vendeur ;
- la vue `v_phone_conflicts` doit toujours être vide.

Dans l'application, la catégorie renvoyée à la connexion est la seule utilisée : le personnel du dashboard (admin, dispatch…) ou une catégorie inconnue est refusé, jamais ouvert en « client ». Le mode démonstration (sans `SUPABASE_URL`) garde ses trois profils d'essai.

Test : `test/test_one_role_per_phone.sql`. Ordre : `00_supabase_stub`, migrations 1 à 8, seed, puis le test. Le seed peut être rejoué (il ne réinsère pas un numéro déjà présent).

## Heures d'ouverture et statut Ouvert / Fermé

Le vendeur règle l'heure d'ouverture et l'heure de fermeture de son point de vente dans l'application (Mon compte → Horaires d'ouverture). Le statut n'est jamais réglé à la main : il se déduit des heures (migration `20261208000002_site_hours.sql`).
- `vendor_set_hours('07:00', '20:00')` (aussi via `app_sync('hours', …)`) : réservé au vendeur, pour son site seulement. Les heures identiques ou mal écrites sont refusées. Une fermeture après minuit est permise (18:00 → 02:00).
- `site_open_now(site)` : ouvert si les heures le permettent (heure de Conakry, GMT) et si `sites.is_open` est vrai. `sites.is_open` devient l'interrupteur de blue energy : `false` = fermeture exceptionnelle, le point reste fermé malgré ses heures.
- `v_sites.open_now` donne le statut du moment au dashboard, `public_sites()` (lisible sans connexion) donne heures, statut et stock à l'application des clients.
- `sites.closes_at` (texte « 20h ») reste synchronisé avec `close_time`, dans les deux sens.
- Le téléphone recalcule le statut chaque minute à partir des heures : l'ouverture et la fermeture arrivent d'elles-mêmes, même hors ligne.

Test : `test/test_site_hours.sql` (29 contrôles). Ordre : `00_supabase_stub`, migrations 1 à 8, seed, puis le test.

## Achat ou livraison, de gaz ou de matériel à remplacer

Chaque commande a un **type**, visible du client, du vendeur et du livreur : `orders.kind` (`gaz` ou `materiel`) × `orders.mode` (`livraison` par un livreur, ou `achat` au point de vente, où le client vient retirer). Quatre libellés : « Livraison de gaz », « Achat de gaz », « Livraison de matériel », « Achat de matériel ». Une commande sans type reste une livraison de gaz.
- `orders.item_code`, `item_name`, `item_qty` : le matériel commandé (détendeur, tuyau, joint…), repris de `equipment`. Le prix vient toujours du serveur (`equipment.unit_price`), jamais du téléphone.
- Un achat porte son point de vente (`orders.site_id`) : seul le vendeur de ce site le voit et le remet. Il n'a pas de livreur.
- `app_sync('order', …)` reçoit `kind`, `mode`, `item`, `itemName`, `qty`, `site` (code du point de vente) ; il refuse un achat sans point de vente, un point de vente ou un matériel inconnu.
- Livraison de matériel : le livreur envoie `app_sync('delivery', …)` avec `kind: 'materiel'`, sans poids ni bouteille ; la commande est close directement et le paiement `accessoire` encaissé.
- Achat : `vendor_hand_over` clôt la commande, encaisse le matériel (paiement `accessoire`) et le retire du stock du point de vente. Pour du gaz, la bouteille reste enregistrée par la vente au comptoir (`vendor_record_sale`) : la remise ne touche ni au stock de bouteilles ni aux paiements, pour ne pas compter la vente deux fois.
- Seule la livraison de gaz exige un poids constaté (`delivered_needs_weight`).
- Notifications : le texte porte le type (« Commande prête à retirer », « Matériel livré », « Nouvelle commande · Achat de matériel »…). Celles des livraisons de gaz sont inchangées.

Test : `test/test_order_types.sql` (42 contrôles). Ordre : `00_supabase_stub`, migrations 1 à 9, seed, puis le test.

## Paiement en ligne (Chap Chap Pay)

Le client paie sa commande Orange Money / MTN MoMo sur la page de paiement Chap Chap Pay. L'application ne contient aucune clé : tout passe par deux fonctions Edge.

1. **Base** : jouer `migrations/20261209000001_online_payment.sql` (ou rejouer `installation_complete.sql`). Test : `test/test_online_payment.sql` (ordre : `00_supabase_stub`, migrations 1 à 10, seed, puis le test).
2. **Clés** (Supabase → Edge Functions → Secrets, ou `supabase secrets set …`) :
   - `CCP_API_KEY` : clé API Chap Chap Pay (test d'abord, puis réelle) ;
   - `CCP_ENCRYPTION_KEY` : clé d'encryptage (signature des callbacks) ;
   - facultatifs : `CCP_BASE_URL` (défaut `https://chapchappay.com/api`), `CCP_FEE_HANDLING` (`deduct` par défaut : frais payés par blue energy ; `add` : frais payés par le client), `PAY_RETURN_URL`.
3. **Déployer** :
   ```bash
   supabase functions deploy create_payment
   supabase functions deploy ccp_webhook --no-verify-jwt
   ```
4. Le callback de Chap Chap Pay arrive sur `https://<projet>.supabase.co/functions/v1/ccp_webhook` (envoyé à chaque création, aucun réglage à faire dans leur portail si `callback_url` est laissé par défaut vide).

À vérifier au premier essai en test (le fichier swagger reçu ne le précise pas) : l'en-tête qui porte la clé API sur les requêtes (`CCP-Api-Key` est utilisé) et l'algorithme de la signature (SHA-256 en hexadécimal ou base64 est accepté). La fonction webhook exige les deux secrets et rejette tout callback dont la signature HMAC ne correspond pas. Confirmer auprès de Chap Chap Pay le format exact de la signature lors du premier paiement de test.

Flux : commande envoyée → bouton « Payer » dans le suivi → `create_payment` → page Chap Chap Pay → callback `ccp_webhook` → `payment_apply` (commande payée, une seule ligne de caisse, notification) → l'application la voit payée au prochain rafraîchissement (30 s).

## Notifications push (Firebase)

Déjà en place sur la base : table `push_devices`, `register_push_device(p_token, p_platform, p_app_version)`, `unregister_push_device(p_token)` et le trigger `queue_blue_energy_push`, qui envoie l'`id` de chaque nouvelle notification à la fonction Edge `send_push` avec l'en-tête `x-push-secret` (secret du coffre `blue_energy_push_webhook_secret`).

La fonction Edge `functions/send_push` relit la notification, trouve les appareils du destinataire et l'envoie par Firebase Cloud Messaging. Elle vérifie l'en-tête auprès du coffre via `push_webhook_secret_ok` (`functions/send_push/secret_check.sql`, à jouer une fois) : aucun secret à recopier.

1. Jouer `functions/send_push/secret_check.sql` dans le SQL Editor.
2. Secret Edge Functions `FIREBASE_SERVICE_ACCOUNT` : contenu JSON de la clé de compte de service (Firebase → Paramètres du projet → Comptes de service → Générer une clé, projet `blu-energy-f8838`).
3. Déployer `send_push` **sans** vérification JWT (`supabase functions deploy send_push --no-verify-jwt`, ou l'éditeur du tableau de bord avec « Verify JWT » désactivé).

À vérifier au premier essai : que l'identifiant d'installation envoyé par l'application est accepté comme `token` par FCM. Sinon (erreur 400 dans les journaux), l'application doit envoyer `FirebaseMessaging.getToken()`.

## Discussion (chat)

Deux fils dans `messages` : `support:<customer_id>` (client ↔ service client) et `order:<order_id>` (client ↔ livreur de la commande). L'application les appelle par une clé lisible (`support` ou `order:<référence>`) :

| Fonction | Usage |
|---|---|
| `chat_messages(p_key)` | les 200 derniers messages du fil, `mine` = écrit par moi |
| `chat_send(p_key, p_body, p_client_id)` | envoie un message (1 à 1000 caractères) ; `p_client_id` évite un doublon si l'envoi est répété |

Seuls le client de la commande et son livreur (ou le client pour son fil support) y accèdent ; toute autre clé donne l'erreur `42501`. La migration resserre aussi la règle d'écriture de `messages` : avant, un utilisateur connecté pouvait écrire dans n'importe quel fil. L'autre participant reçoit une notification de type `message` (trigger existant). Le personnel répond depuis le dashboard en écrivant dans `messages` avec le fil `support:<customer_id>`. L'application relit le fil toutes les 5 secondes quand l'écran est ouvert ; en démonstration la discussion reste locale.

### iOS

Côté application, tout est prêt : droit `aps-environment` (`Runner.entitlements`), modes d'arrière-plan `remote-notification` (`Info.plist`), iOS 15 minimum. La fonction `send_push` envoie aussi la charge Apple (priorité 10, son). Il reste trois choses qui passent par les comptes Apple et Firebase :

1. **Firebase** → Paramètres du projet → Vos applications → ajouter une application **iOS** avec l'identifiant `com.blueenergy.blueenergy`, `GoogleService-Info.plist` est déjà dans `ios/Runner/` et déclaré dans le projet Xcode (identifiant iOS `com.blueenergy.blueenergy` : Apple refuse le tiret bas de l'ancien `com.blueenergy.blue_energy`, qui reste celui d'Android).
2. **Apple Developer** → Certificats, identifiants → Clés → créer une clé avec **Apple Push Notifications service (APNs)** et télécharger le `.p8` (une seule fois). Noter l'identifiant de la clé et l'identifiant d'équipe.
3. **Firebase** → Paramètres du projet → Cloud Messaging → application iOS → **Clé d'authentification APNs** : envoyer le `.p8` avec son identifiant de clé et l'identifiant d'équipe.

L'identifiant de l'application (`App ID`) doit avoir la capacité **Push Notifications** active chez Apple. Les notifications push ne fonctionnent pas dans le simulateur : essayer sur un vrai iPhone.
