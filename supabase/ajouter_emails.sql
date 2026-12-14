-- =====================================================================
-- blue energy · ajouter l'adresse email des comptes existants
-- À adapter puis exécuter dans le SQL Editor (modèle, rien n'est modifié tant
-- que les adresses ci-dessous ne sont pas remplacées par de vraies adresses).
-- Une adresse = un seul compte (colonne unique). Le numéro de téléphone ne change pas.
-- =====================================================================

-- 1. Voir qui n'a pas encore d'email (ou de numéro)
select * from public.v_accounts_missing_contact order by role, full_name;

-- 2. Renseigner les emails (remplacer par les vraies adresses, utilisées pour recevoir le code)
update public.profiles set email = lower('REMPLACER@exemple.com') where phone = '224661170000' and email is null; -- Mamadou Diallo (livreur)
update public.profiles set email = lower('REMPLACER@exemple.com') where phone = '224651230000' and email is null; -- Saran Keïta (vendeur, Taouyah)
-- Client : le numéro vient de la fiche client
-- update public.profiles set email = lower('REMPLACER@exemple.com') where phone = '224622450000' and email is null; -- Aïssatou Bah

-- 3. Contrôle : doit renvoyer 0 ligne
select * from public.v_accounts_missing_contact;

-- Compte déjà connecté par SMS : rattacher l'email à l'utilisateur Auth existant
-- (Authentication → Users → ouvrir l'utilisateur → champ Email), sinon il sera créé en double.
