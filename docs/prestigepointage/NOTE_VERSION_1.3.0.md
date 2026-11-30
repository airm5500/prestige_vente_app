# Prestige Pointage 1.3.0+5 — le téléphone de l'employé

Livrée avec Prestige Mobile V3 5.7.0+58. Même identifiant (`com.dici.prestigepointage`), même nom, même icône, mêmes
permissions (ni position, ni rien de nouveau).

## Retour du pharmacien (30/11)

« L'APK installé montre l'interface de Prestige vente app, “Pointer” ne réagit pas. » Il veut une application de
pointage seule, installée sur le téléphone de chaque employé, juste pour pointer.

**Diagnostic.** L'APK de la CI est bien la saveur `pointage` : `flutter build apk --release --flavor pointage -t
lib/main_pointage.dart` (job `prestigepointage`, artefact `prestigepointage-apk`, `PrestigePointage-<version>.apk`),
`com.dici.prestigepointage`, « Prestige Pointage », icône propre, contrôlés par la CI (`aapt2 dump badging`). Mais la
1.2.1 n'était qu'une **borne de l'officine** : premier lancement = assistant d'enrôlement (serveur, code
administrateur, compte d'un ADMINISTRATEUR, nom de l'appareil, enrôlement HMAC), puis le terminal de pointage partagé
de Prestige Mobile (`lib/rh/terminal_pointage_screen.dart`, mêmes écrans, d'où « l'interface de Prestige vente
app »), qui n'a **aucun bouton « Pointer »** : on y présente un badge (lecteur, caméra, NFC) ou l'empreinte d'un
lecteur Sunmi. Sur le téléphone d'un employé, sans enrôlement par un administrateur ni badge, rien ne pouvait
pointer. (Côté Prestige Mobile, le bouton « Pointer (Prestige Pointage) » ouvre l'application si elle est installée
sur le même appareil et affiche un message sinon : il n'est pas muet.)

## Ce qui change

- **Par défaut, l'application est le téléphone de l'employé** (`lib/prestigepointage/employe`) :
  1. adresse du serveur, une fois (vérifiée comme dans Prestige Mobile) ;
  2. connexion avec SES identifiants Prestige (`POST v1/user/auth`, session de l'application), « Rester connecté sur
     ce téléphone » (mot de passe dans le stockage sécurisé d'Android, effacé à la déconnexion, jamais journalisé) ;
  3. un écran : nom de l'employé, heure du serveur (en-tête `Date`), gros bouton « Pointer mon arrivée » / « Pointer mon
     départ » selon le dernier pointage, « Pointer plutôt … », mes pointages (16 h, ou du jour si le serveur date les
     pointages : demande 76, facultative), déconnexion. Rien d'autre (aucune vente, aucun menu de Prestige Mobile).
- Routes de la demande 51 (vérifiées sur le serveur, `RhRessource`) : `GET v1/rh/moi`, `POST v1/rh/moi/pointages`
  (`X-Client-Ref`, heure du serveur, mêmes contrôles que le téléphone : QR du moment si l'officine l'exige — scanné à la
  caméra —, position si exigée, 2 minutes), `GET v1/rh/moi/pointages` ; aucun droit RH requis, 401 sans session ; refus
  du serveur affiché tel quel, 423 : `msgAppli`.
- **Chaque appui réagit** : succès (« Entrée enregistrée à 08:02. »), refus du serveur, compte sans employé, QR
  annulé, envoi en cours, réseau coupé : le pointage est gardé **en attente** avec sa clé `X-Client-Ref` et renvoyé
  automatiquement (toutes les 20 s, au retour au premier plan, « Réessayer ») avec la **même** clé : jamais deux
  pointages. Le serveur date le pointage à la réception (la route n'accepte pas d'heure du téléphone) : l'écran le dit,
  et une attente de plus de 30 min est abandonnée avec un message (« pointez à nouveau »). 423 : gardé, renvoyé après.
- **La borne de l'officine reste disponible, pour l'administrateur seulement** : menu « Borne de l'officine
  (administrateur) », code administrateur de l'appareil, puis l'assistant d'enrôlement de la 1.2.1 inchangé (icône
  « Téléphone de l'employé » pour revenir tant que la borne n'est pas enrôlée). **Une borne déjà enrôlée reste une borne**
  (mise à jour sans changement). Choix retenu plutôt qu'une question au premier lancement : l'employé n'a rien à
  choisir.
- Serveur : demande 76 (facultative) — `date` sur chaque pointage de `GET v1/rh/moi/pointages`.
