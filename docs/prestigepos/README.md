# PrestigePOS — borne de vente libre-service

PrestigePOS est une **application Android distincte** de Prestige Mobile, installable à côté d'elle sur le même
appareil (identifiant `com.dici.prestigepos`, nom « PrestigePOS », icône chariot + coche verte). Elle ne contient
que la **borne libre-service** : le client cherche ses produits (recherche, catégories en images, produits mis en
avant), compose son panier, les prix et le stock sont revérifiés sur le serveur, une **prévente** est créée et un
**ticket avec QR** sort sur l'imprimante : le client paie **à la caisse** (espèces). Le mobile money est proposé en
plus si le serveur Prestige l'annonce (module paiements mobile).

PrestigePOS se connecte au **même serveur Prestige** que Prestige Mobile : mêmes routes, même session
(cookie JSESSIONID de l'utilisateur borne).

Captures : [`captures/`](captures/) (assistant, administration, imprimante Bluetooth, borne en tablette paysage,
borne verticale, panier, ticket, imprimante en panne, terminal Sunmi).

## Architecture : un projet, deux applications (saveurs Android)

| | Prestige Mobile V3 (depuis 5.0.0) | PrestigePOS |
|---|---|---|
| Saveur Android | `mobile` (par défaut) | `pos` |
| Point d'entrée | `lib/main.dart` (inchangé) | `lib/main_pos.dart` |
| applicationId | `com.dici.prestigemobile.v3` (avant 5.0.0 : `com.dici.prestige_vente_app`) | `com.dici.prestigepos` (inchangé) |
| Version | `pubspec.yaml` (5.28.0+82) | `android/app/prestigepos-version.properties` (1.41.0+68) |
| Nom, icône, activité | `android/app/src/main` | `android/app/src/pos` (remplace nom, icône, activité) |
| Permissions en plus | — | Bluetooth (SPP), USB (OTG), démarrage de l'appareil (1.1.0) : `src/pos/AndroidManifest.xml` |
| APK de la CI | artefact `prestige-vente-apk` (`app-release.apk`) | artefact `prestigepos-apk` (`PrestigePOS-1.41.0.apk`) |

**Code partagé** : la borne (`lib/borne/`) — recherche, catégories, fiche, panier, vérification prix / stock,
création de la prévente, ticket, kiosque (épinglage), sortie par code administrateur (`lib/widgets/sortie_kiosque.dart`),
« Tester la borne », réglages de la borne —, le client du serveur (`lib/api/`), la session, le code administrateur,
la taille d'écran, les paiements mobile money. **Une correction faite dans la borne profite aux deux applications.**

**1.8.0** : le même projet construit aussi **Prestige Pointage** (saveur `pointage`, `com.dici.prestigepointage`,
`lib/main_pointage.dart`, voir `docs/prestigepointage/README.md`). PrestigePOS n'affiche **aucun** bouton « Pointer »
(borne tournée vers les clients) : `LanceurPointage` y tient Prestige Pointage pour absente.

Propre à PrestigePOS (`lib/prestigepos/`) : démarrage, assistant de premier lancement, administration, imprimantes
de ticket ESC/POS (`lib/prestigepos/impression/`) et le pont Android Bluetooth / USB
(`android/app/src/pos/kotlin/com/dici/prestigepos/`), absent de Prestige Mobile.

`flutter build apk --release` **sans** `--flavor` construit toujours Prestige Mobile (`pubspec.yaml` :
`flutter › default-flavor: mobile`). La CI vérifie que l'APK de Prestige Mobile garde le même applicationId, le même
nom, la même version et **exactement les mêmes permissions** que la version 4.9.4+35 avant sa fusion dans PrestigePOS
(job `prestige-mobile-identique`, référence : commit `520a83e` de `pres-/tender-thompson-ang0ls`).

## Ouvrir dans Android Studio

1. Récupérer la branche : `git fetch origin prestigepos && git checkout prestigepos`.
2. Ouvrir le dossier du projet dans Android Studio (extensions Flutter et Dart installées), puis
   `flutter pub get` (ou « Pub get » dans le bandeau d'Android Studio).
3. En haut, dans la liste des configurations d'exécution, choisir :
   - **« PrestigePOS »** : saveur `pos`, point d'entrée `lib/main_pos.dart` ;
   - **« Prestige Mobile »** : saveur `mobile`, point d'entrée `lib/main.dart`.

   Ces deux configurations sont versionnées dans `.run/` (`PrestigePOS.run.xml`, `Prestige Mobile.run.xml`) :
   Android Studio les affiche automatiquement. Ne pas utiliser une configuration « main.dart » sans saveur pour
   PrestigePOS (elle lancerait Prestige Mobile).
4. Brancher la tablette (débogage USB activé) et cliquer sur ▶. Les deux applications peuvent être installées
   ensemble sur le même appareil.

En ligne de commande :

```bash
flutter run --flavor pos -t lib/main_pos.dart        # PrestigePOS
flutter run                                          # Prestige Mobile (saveur mobile par défaut)
```

## Construire l'APK

```bash
flutter build apk --release --flavor pos -t lib/main_pos.dart
```

APK produit : `build/app/outputs/flutter-apk/app-pos-release.apk` (même fichier, nommé
`PrestigePOS-release-1.41.0.apk`, dans `build/app/outputs/apk/pos/release/`). La CI le publie dans l'artefact
**`prestigepos-apk`** à chaque envoi sur la branche `prestigepos`.

Version : modifier `android/app/prestigepos-version.properties` (`nomVersion`, et `codeVersion` **toujours
augmenté** pour une mise à jour). Le `pubspec.yaml` reste celui de Prestige Mobile.

## Installer

- Copier l'APK sur l'appareil et l'ouvrir (autoriser « Installer des applications inconnues »), ou
  `adb install -r PrestigePOS-1.1.0.apk`.
- Android 7 minimum ; testé pour tablettes Android 11+, terminaux Sunmi (V2s, V3) et bornes verticales.
- Prestige Mobile n'est pas touché : les deux applications ont chacune leurs réglages.

## Configurer (premier lancement)

Au premier lancement, PrestigePOS affiche « Bienvenue » ; **« Configurer PrestigePOS »** demande le **code
administrateur** de l'appareil (code par défaut `1234` à changer immédiatement, comme dans Prestige Mobile). Puis :

1. **Serveur** : adresse du serveur Prestige (IP `192.168.1.50` ou nom ; `https://…` pour une connexion chiffrée),
   port (8080) et application (`prestige`). L'adresse est vérifiée avant de continuer.
2. **Utilisateur borne** : créer dans Prestige un **compte dédié** à la borne, avec **uniquement le droit de créer
   des préventes** (ni encaissement, ni administration, ni retours). Saisir son login et son mot de passe
   (chiffré dans le stockage sécurisé d'Android). **« Tester la borne »** vérifie la connexion et la recherche de
   produits et donne la cause précise d'un échec.
3. **Présentation** : Vitrine (tablette, borne), Liste rapide (terminal Sunmi), Guidée (gros boutons, étapes) ;
   taille de l'écran (Automatique / Compact / Très compact) ; mobile money (proposé seulement si le serveur
   l'annonce). Depuis 1.8.2, une ligne d'état sous l'option dit ce qui manque (serveur sans module, aucun compte de
   paiement sur le serveur, utilisateur borne sans droit de clôture, serveur injoignable) ou « Proposé au client : … ».
   Même ligne dans Administration › « Paiement mobile money » (bouton « Vérifier à nouveau ») et étape « Module
   Mobile Money » de « Tester la borne ». Jamais sur l'écran client.
4. **Imprimante** (voir ci-dessous) puis « Test d'impression ».
5. **Démarrer la borne** : plein écran, écran épinglé (Android peut demander « Épingler l'application ? » :
   accepter). Ensuite, PrestigePOS ouvre directement la borne à chaque lancement.

Catégories, produits mis en avant, plafonds de quantité, ticket discret : Administration › **Réglages de la borne**.

### Imprimante de ticket

Papier **58 mm** (32 caractères) ou **80 mm** (48 caractères), réglable.

- **Automatique / Sunmi intégrée** : sur un terminal Sunmi, l'imprimante intégrée est détectée, rien à configurer.
- **Bluetooth** : allumer l'imprimante, « **Rechercher** » (imprimantes appairées puis découverte d'environ 12 s,
  imprimantes en tête), toucher l'imprimante, « **Ajouter** » : elle est choisie et mémorisée (jusqu'à 8). Android
  demande l'autorisation « **Appareils à proximité** » (Android 12+) ou la **localisation** (Android 11 et moins,
  nécessaire à la découverte Bluetooth) : accepter.
- **USB** : brancher l'imprimante par un câble OTG, « Rechercher », la choisir ; Android demande l'accès au
  périphérique : accepter (cocher « toujours » si proposé).
- **Réseau** (Wi-Fi / Ethernet) : adresse IP de l'imprimante (lui donner une IP fixe) et port **9100**.
- **Aucune** : le ticket est affiché à l'écran (numéro, QR et référence).

Options : « QR code en image » (imprimantes qui n'impriment pas le QR natif), « Imprimer les accents » (page
PC858 ; désactivé, « é » est imprimé « e », lisible partout), « Couper le papier ».

Le ticket a le même contenu que celui de la borne de Prestige Mobile : officine, « PRE-VENTE BORNE », numéro en
grand, produits (ou nombre d'articles en ticket discret), total, QR de la référence, référence, « Présentez ce
ticket à la caisse », date. Si l'impression échoue, **la cause s'affiche en clair et le ticket reste à l'écran**
(30 s) : le client peut le photographier ou noter le numéro ; la caisse retrouve la prévente par sa référence.

## Sortir du mode kiosque

Maintenir **2 secondes** le **cadenas** en haut à droite de la borne (un anneau se remplit), confirmer
« Quitter », puis saisir le **code administrateur**. On arrive à l'**Administration** : reprendre la borne,
assistant, imprimante, réglages de la borne, tester la borne, démarrage automatique, revenir à Android (1.1.0),
fermer PrestigePOS. Sans action pendant 3 minutes,
la borne reprend toute seule.

Épinglage sans confirmation (recommandé pour une borne publique) : PrestigePOS déclare `lockTaskMode="if_whitelisted"` ;
PrestigePOS **propriétaire de l'appareil** (1.1.0, voir « Démarrage automatique » ci-dessous) ou une solution de
gestion d'appareils (MDM) qui autorise `com.dici.prestigepos` en mode tâche verrouillée l'épingle alors sans
question ni sortie possible par les boutons Android. Sans MDM, protéger
l'épinglage par le code de l'appareil (Paramètres › Sécurité › Épinglage d'écran › « Demander le code avant de
désépingler »).

## Démarrage automatique avec l'appareil (1.1.0)

But : après une **coupure de courant** ou un **redémarrage**, la borne se rouvre **toute seule**, en mode kiosque,
sans que personne touche l'écran. Réglage **désactivé par défaut**.

**Pourquoi deux étapes.** Depuis Android 10, une application n'a plus le droit d'ouvrir son écran toute seule au
démarrage (Android bloque les ouvertures « depuis l'arrière-plan »). La méthode fiable sur Android 7 à 14 et sur
les terminaux Sunmi est que PrestigePOS soit **l'application d'accueil** de l'appareil : au démarrage, c'est Android
lui-même qui l'ouvre, et la touche Accueil ramène à la borne. Le **verrouillage sans confirmation** demande en plus
que PrestigePOS soit **propriétaire de l'appareil** (facultatif, étape 3). Sur Android 9 et moins, PrestigePOS
rouvre aussi la borne par lui-même au démarrage.

### Mise en place sur la borne (pas à pas)

1. **Activer le réglage.** Sortir de la borne (cadenas 2 s, « Quitter », code administrateur) › Administration ›
   **Démarrage automatique** › activer **« Démarrer automatiquement avec l'appareil »**.
2. **Choisir PrestigePOS comme application d'accueil.** Toucher **« Choisir PrestigePOS comme accueil »** : Android
   ouvre « Application d'accueil » (selon le modèle : Paramètres › Applications › Applications par défaut ›
   Application d'accueil, ou « Écran d'accueil »). Choisir **PrestigePOS**. Si Android propose « Une seule fois /
   Toujours » (en appuyant sur la touche Accueil), toucher **« Toujours »**. De retour dans PrestigePOS, la ligne
   « PrestigePOS est l'application d'accueil » doit être cochée.
3. **(Facultatif, recommandé pour une borne publique) Verrouillage sans confirmation : propriétaire de
   l'appareil.** Sans cette étape, Android peut demander « Épingler l'application ? » à chaque démarrage (toucher
   « OK » une fois). Pour le supprimer :
   - l'appareil doit n'avoir **aucun compte** (Paramètres › Comptes : retirer le compte Google, Sunmi…) ; au besoin,
     le faire juste après une réinitialisation ;
   - activer les **options pour les développeurs** et le **débogage USB**, brancher l'appareil à un ordinateur avec
     `adb`, puis :

     ```bash
     adb shell dpm set-device-owner com.dici.prestigepos/.PosAdminReceiver
     ```

     Réponse attendue : « Success: Device owner set to package com.dici.prestigepos ». Dans PrestigePOS, la ligne
     « Propriétaire de l'appareil » est cochée ; la borne se verrouille désormais sans aucune question.
   - Les comptes peuvent être rajoutés ensuite ; désactiver le débogage USB.
4. **Vérifier** : éteindre l'appareil (ou le débrancher), le rallumer : après le démarrage d'Android (et le code
   de déverrouillage de l'écran s'il y en a un), la borne s'ouvre seule. Sans licence Prestige valide, PrestigePOS
   s'ouvre sur « Licence Prestige absente » : **la borne ne travaille pas**. Si le serveur n'est pas encore joignable
   (box qui redémarre), la borne affiche « momentanément indisponible » et reprend seule.

Conseil : ne pas mettre de code de déverrouillage de l'écran sur une borne (sinon Android attend ce code avant
d'ouvrir l'accueil) ; protéger plutôt l'appareil physiquement et par le code administrateur de PrestigePOS.

### Revenir à Android (sortie fiable)

- Administration › **« Revenir à Android »** (ou Démarrage automatique › « Revenir à Android ») : le réglage est
  désactivé, le verrouillage est arrêté, PrestigePOS **n'est plus l'application d'accueil** et l'accueil d'Android
  s'ouvre. Fonctionne même si PrestigePOS était l'accueil (« Fermer PrestigePOS » seul le rouvrirait).
- Pour remettre la borne : rouvrir PrestigePOS et réactiver le réglage (étapes 1 et 2).

### Annuler le « propriétaire de l'appareil »

- Dans PrestigePOS : Administration › Démarrage automatique › **« Retirer le propriétaire de l'appareil »**
  (visible seulement si PrestigePOS l'est) : PrestigePOS redevient une application ordinaire (désinstallable).
- En dernier recours (PrestigePOS inutilisable) : **réinitialisation d'usine** de l'appareil (Paramètres › Système ›
  Réinitialiser) ; la borne sera à reconfigurer. Un propriétaire de l'appareil ne peut pas être désinstallé
  directement.

PrestigePOS ne demande **aucune** politique de l'appareil (pas d'effacement à distance, pas de mot de passe imposé) :
le statut sert seulement à verrouiller la borne sans confirmation.

## Google Play, piste « Test interne » (1.3.0)

PrestigePOS est une **deuxième application** dans la Play Console (`com.dici.prestigepos`), à côté de Prestige Mobile
(`com.dici.prestige_vente_app`) ; **mêmes secrets** GitHub pour les deux. Guide pas à pas : `docs/android/README.md`
(sections 2, 6 et 9 : deux applications ; section 11 : règles de Google Play pour le propriétaire de l'appareil, la
tâche verrouillée, HOME, le démarrage automatique, le Bluetooth et l'USB).

- Workflow `.github/workflows/play.yml`, branche `prestigepos` : version Play construite avec
  `--flavor pos -t lib/main_pos.dart` et `--android-project-arg=playStore=true` (targetSdk 36), contrôlée à chaque
  envoi ; App Bundle signé en artefact **`prestigepos-aab`** dès que la clé d'envoi est déposée ; envoi en Test
  interne quand `android/DEMANDE_PLAY` de cette branche contient la version de PrestigePOS (ex. `1.11.1+30`).
- **L'APK des bornes Sunmi ne change pas** : construit sans `playStore` (targetSdk 35) et signé comme avant avec la
  clé debug du PC. Une borne installée depuis Play n'est pas propriétaire de l'appareil (pas d'`adb`) : le
  verrouillage passe alors par l'épinglage standard d'Android. Pour les bornes, garder l'APK du PC.

## Dépannage

| Problème | Que faire |
|---|---|
| Imprimante Bluetooth non trouvée | Allumée, chargée, à moins de 10 m, pas connectée à un autre téléphone ; l'appairer dans les réglages Bluetooth d'Android (code souvent `0000` ou `1234`), puis « Rechercher » : elle apparaît dans les appareils appairés. Sur Android 11 et moins, activer la **localisation**. |
| « Autorisation Bluetooth refusée » | Paramètres Android › Applications › PrestigePOS › Autorisations › **Appareils à proximité** (ou Localisation) : Autoriser. |
| « Le Bluetooth est désactivé » | Bouton « Activer le Bluetooth », ou depuis les réglages rapides. |
| Ticket sans QR ou caractères étranges | Activer « QR code en image » ; désactiver « Imprimer les accents ». |
| Ticket coupé / trop large | Vérifier la largeur du papier (58 / 80 mm) puis « Test d'impression ». |
| Imprimante réseau injoignable | Même réseau Wi-Fi, IP correcte (imprimer la page de configuration de l'imprimante), port 9100. |
| Borne « momentanément indisponible » | Serveur injoignable ou utilisateur borne refusé : la cause est affichée sous le message ; la borne reprend seule dès que le serveur répond. |
| Borne sans produits | Administration › **Tester la borne** : connexion, droits et recherche vérifiés étape par étape (mot de passe, compte désactivé, mots-clés des catégories, emplacement de stock de l'utilisateur borne). |
| « Licence Prestige absente » | Enregistrer la licence avec Prestige Mobile (licence du serveur), puis « Réessayer ». |

## Tests

```bash
flutter test test/prestigepos        # tests PrestigePOS (job CI « prestigepos »)
```

- `escpos_test.dart` : ticket type ESC/POS **octet par octet** en 58 et 80 mm (références commentées dans
  `test/prestigepos/references/`), QR natif / image, code-barres, accents, découpage des noms ;
- `imprimante_test.dart` : réglages de l'imprimante, choix de l'imprimante, messages d'échec, imprimante réseau
  réelle (socket TCP local) ;
- `paiement_test.dart` : « Payer en caisse » toujours, mobile money seulement si le serveur l'annonce ;
- `pos_integration_test.dart` : parcours borne complet contre le faux serveur en HTTP réel, ticket sur imprimante
  réseau ;
- `pos_e2e_test.dart` : application entière (premier lancement → assistant → borne → prévente → ticket ; sortie
  par code ; serveur injoignable ; session expirée ; imprimante en panne ; autorisation refusée ; licence absente) ;
- `pos_ergonomie_test.dart` : tablette paysage / portrait, borne verticale 1080 × 1920, Sunmi V2s / V3, texte ×1,0
  et ×1,3 : rendu, cibles ≥ 48 dp, contraste ;
- `pos_performance_test.dart` : démarrage, vitrine de 500 produits, recherche tapée vite ;
- `pos_reseau_test.dart` : serveur lent (2–8 s), coupure puis reprise ;
- `pos_droits_test.dart` (1.3.1) : droits de l'utilisateur borne (lus avec son en-tête), mobile money masqué sans droit
  de clôture, 403 pendant le paiement mobile → message et ticket de prévente, 409 branché ;
- `pos_mobile_money_test.dart` (1.8.2) : ligne d'état Mobile Money (404, aucun compte de paiement, utilisateur
  borne sans droit, proposé, injoignable) dans l'administration et l'assistant, capacités relues, option décochée,
  rien sur l'écran client, Sunmi V2s texte ×1,3 ;
- `pos_copies_ticket_test.dart` (1.8.3) : borne avec des réglages à 3 copies : un seul ticket, jamais le dialogue de
  caisse « Ticket suivant (i/N) » de Prestige Mobile 4.10.3 ;
- `pos_icones_test.dart` (1.9.0) : borne et administration gardent les tailles d'icônes d'origine (l'agrandissement
  de Prestige Mobile 4.11.0 ne s'y applique pas), tablette et Sunmi V2s ;
- 1.10.0 : Prestige Mobile 4.12.0+41 (demandes 59 et 60 : manquants du BL, droit des suggestions de réserve) sans
  effet sur la borne ;
- 1.10.1 : Prestige Mobile 4.12.1+42 (retour des manquants abandonné reproposé, serveur du 11/11) sans effet sur la
  borne ;
- 1.11.0 : Prestige Mobile 4.13.0+43 et zone « Client » facultative de la borne (décision du pharmacien du 14/11) :
  `pos_client_test.dart` (unitaires, écrans), `pos_client_e2e_test.dart` (parcours, zone vidée entre deux clients),
  `pos_client_reseau_test.dart` (vrai HTTP), `pos_client_ergonomie_test.dart`, `pos_client_performance_test.dart` ;
- 1.11.1 : Prestige Mobile 4.13.1+44 — retour du pharmacien du 15/11 : mobile money proposé à un compte borne au
  profil prévente (sans clôture automatique, la caisse termine la vente payée) : `pos_droits_test.dart` (cas
  reproduit, avec le droit, option désactivée), `pos_mobile_money_test.dart` ; `pos_version_test.dart` : 1.11.1+30 ;
- 1.12.0 : Prestige Mobile 4.14.0+45 — demande du 19/11 : ticket de vente comme le serveur, remise sur les ventes de la
  caisse (jamais à la borne) ; borne : ticket de prévente du serveur en raster ESC/POS sur l'imprimante externe quand
  la route existe : `pos_ticket_serveur_test.dart` ; `pos_version_test.dart` : 1.12.0+31 ;
- 1.13.0 : Prestige Mobile 4.15.0+46 — demande 62 : droit P_BORNE_PAIEMENT_MOBILE de la borne (clôture automatique),
  ticket « PAYÉE » tant que le serveur n'a pas terminé la vente, 403 → une nouvelle demande sans clôture ; caisse :
  prévente payée terminée avec son paiement ; remise des comptes de prévente : `pos_droits_test.dart` (cas du
  pharmacien, caisse fermée, droit retiré) ; `pos_version_test.dart` : 1.13.0+32 ;
- 1.41.0 : Prestige Mobile V3 5.28.0+82 fusionnée (prix de référence à la caisse de la vente assurance, réponse du
  serveur du 25/12/2026 : pas de question « passe en premier » quand une autre assurance passe déjà en premier, question
  sans montants tant qu'un prix modifié n'est pas enregistré, répartition relue après le passage, « avant son plafond »,
  encaissement bloqué tant que le net n'est pas revenu ; PrestigePOS n'a ni caisse ni vente assurance : rien ne change dans
  ses écrans) ; `pos_identite_v3_test.dart` (référence 5.28.0+82) ; `pos_version_test.dart` : 1.41.0+68 ;
- 1.40.0 : Prestige Mobile V3 5.27.0+81 fusionnée (quantités non enregistrées du pointage BL, du contrôle réception
  et des livraisons gardées sur le téléphone, confirmation avant de remplacer la saisie non envoyée d'un autre,
  requêtes en attente de la fin de la relecture du compte après un 409 `sessionChangee`, bandeau compact ; PrestigePOS
  n'a ni Pointage BL ni contrôle réception ou livraison : rien ne change dans ses écrans) ; `pos_identite_v3_test.dart`
  (référence 5.27.0+81) ; `pos_version_test.dart` : 1.40.0+67 ;
- 1.39.0 : Prestige Mobile V3 5.26.0+80 fusionnée (mode de recherche « contient » choisi seulement dans les Réglages
  de Prestige Mobile, puce « Contient » retirée des champs de recherche de la vente et de l'accueil ; la borne n'a
  jamais eu cette puce et ses réglages d'administration n'ont pas de choix de mode : rien ne change dans PrestigePOS) ;
  `pos_identite_v3_test.dart` (référence 5.26.0+80) ; `pos_version_test.dart` : 1.39.0+66 ;
- 1.38.0 : Prestige Mobile V3 5.25.0+79 fusionnée (une écriture saisie par un utilisateur ne part jamais sous la
  session d'un autre : quantités et explications du pointage BL gardées pour leur auteur, rejeu après 401 seulement
  sous le même utilisateur ; PrestigePOS : rejeu inchangé pour le même compte ; aucun Pointage BL, aucun contrôle
  réception ni livraison) ; `pos_identite_v3_test.dart` (référence 5.25.0+79) ; `pos_version_test.dart` :
  1.38.0+65 ;
- 1.37.0 : Prestige Mobile V3 5.24.0+78 fusionnée (demande 90 : BL de pointage rendu sous la bonne session avant la
  déconnexion ou la connexion d'un autre compte ; PrestigePOS n'a pas le Pointage BL : aucune garde ouverte, donc aucun
  DELETE …/presence ni attente à la déconnexion) ; `pos_presence_bl_test.dart` (+ 1.37.0) ;
  `pos_identite_v3_test.dart` (référence 5.24.0+78) ; `pos_version_test.dart` : 1.37.0+64 ;
- 1.36.0 : Prestige Mobile V3 5.23.0+77 fusionnée (demande 89 : explications d'écart du pointage BL gardées sur le
  serveur quand il annonce `explicationsEcartsV2` ; PrestigePOS n'a pas le Pointage BL : routes jamais branchées,
  aucune requête d'explication) ; `pos_pointage_ecarts_test.dart` (+ 1.36.0) ; `pos_identite_v3_test.dart`
  (référence 5.23.0+77) ; `pos_version_test.dart` : 1.36.0+63 ;
- 1.35.0 : Prestige Mobile V3 5.22.0+76 fusionnée (demandes serveur 86, 87 et 88 : réservation du BL en pointage,
  messagerie avec extrait et nombre de destinataires, recherche « contient » ; PrestigePOS n'a ni Pointage BL ni
  messagerie : la réservation n'y est jamais branchée, aucune requête v1/reception/…/reservation ni DELETE …/presence,
  aucune écriture de quantité pointée) ; `pos_presence_bl_test.dart` (+ 1.35.0) ; `pos_identite_v3_test.dart`
  (référence 5.22.0+76) ; `pos_version_test.dart` : 1.35.0+62 ;
- 1.34.0 : Prestige Mobile V3 5.21.0+75 fusionnée (répartition entre assurances rendue par le serveur dans la vente
  assurance de Prestige Mobile et « avant → après » de la confirmation « passe en premier », POST
  v1/prix-reference/…/parts ; PrestigePOS n'a pas de caisse : aucun écran ne l'ouvre, aucune de ces requêtes) ;
  `pos_prix_reference_test.dart` (5.21.0) ; `pos_identite_v3_test.dart` (référence 5.21.0+75) ;
  `pos_version_test.dart` : 1.34.0+61 ;
- 1.33.0 : Prestige Mobile V3 5.20.0+74 fusionnée (prix et taux de référence en vente assurance : panneau « Prise en
  charge » de la vente assurance de Prestige Mobile ; PrestigePOS n'a pas de caisse : aucun écran ne l'ouvre, aucune
  requête v1/prix-reference ni lecture des réglages KEY_PRIX_REF_* ; commentaire « Expliquer l'écart » à 200 et demande
  89 préparée, Pointage BL jamais ouvert) ; `pos_prix_reference_test.dart` ; `pos_identite_v3_test.dart` (référence
  5.20.0+74) ; `pos_version_test.dart` : 1.33.0+60 ;
- 1.32.0 : Prestige Mobile V3 5.19.0+73 fusionnée (Pointage BL de Prestige Mobile : pastilles « Vendu » / « Entré »,
  écarts qui se compensent, « Expliquer l'écart » gardé sur le terminal ou sur le serveur avec la demande 89, « Rapport »
  en haut ; PrestigePOS n'a pas le Pointage BL : aucun écran ne l'ouvre, aucune requête v1/reception/{blId}/explications) ;
  `pos_pointage_ecarts_test.dart` ; `pos_identite_v3_test.dart` (référence 5.19.0+73) ; `pos_version_test.dart` :
  1.32.0+59 ;
- 1.31.0 : Prestige Mobile V3 5.18.0+72 fusionnée (quantités vendue et entrée dans le PDF du pointage BL de Prestige
  Mobile ; PrestigePOS n'a ni le Pointage BL ni son rapport : aucun écran ne l'ouvre, aucune relecture des mouvements) ;
  `pos_rapport_bl_mouvements_test.dart` ; `pos_identite_v3_test.dart` (référence 5.18.0+72) ; `pos_version_test.dart` :
  1.31.0+58 ;
- 1.30.0 : Prestige Mobile V3 5.17.0+71 fusionnée (Pointage BL de Prestige Mobile ouvert sur un seul terminal à la
  fois, routes de présence v1/reception/{blId}/presence ; PrestigePOS n'a pas le Pointage BL : la vérification n'y est
  jamais branchée — `activerPresencePointageBl()` n'est appelé que par `lib/main.dart`, aucune requête de présence) ;
  `pos_presence_bl_test.dart` ; `pos_identite_v3_test.dart` (référence 5.17.0+71) ; `pos_version_test.dart` : 1.30.0+57 ;
- 1.29.0 : Prestige Mobile V3 5.16.0+70 fusionnée (messagerie entre collègues de Prestige Mobile, lot M1 : PrestigePOS
  n'a que la borne et son administration, la messagerie n'y est jamais activée — aucun fichier de `lib/messagerie/` dans
  ses imports, emplacement « Messages » vide ; la borne partagée suspend la messagerie de Prestige Mobile quand elle
  est ouverte) ; `pos_messagerie_test.dart` ; `pos_identite_v3_test.dart` (référence 5.16.0+70) ;
  `pos_version_test.dart` : 1.29.0+56 ;
- 1.28.1 : Prestige Mobile V3 5.15.1+69 fusionnée (PDF du Pointage BL et du Contrôle de réception : un intertitre
  — partie ou emplacement — n'est plus jamais laissé seul en bas de page, il passe à la page suivante avec la ligne de
  titres et au moins 2 lignes ; la borne n'est pas concernée) ; `pos_identite_v3_test.dart` (référence 5.15.1+69) ;
  `pos_version_test.dart` : 1.28.1+55 ;
- 1.28.0 : Prestige Mobile V3 5.15.0+68 fusionnée (rapports PDF du Pointage BL et du Contrôle de réception avec les
  écarts en premier — « Écarts », « Conformes », « Non contrôlées » —, Pointage BL ouvert en « Tous (Groupés) » ; la
  borne n'est pas concernée) ; `pos_identite_v3_test.dart` (référence 5.15.0+68) ; `pos_version_test.dart` : 1.28.0+54 ;
- 1.27.0 : Prestige Mobile V3 5.14.0+67 fusionnée (rapports PDF de pointage — Pointage BL, Contrôle de réception,
  Produits périmés — en noir et gris, avec bloc « Informations », synthèse, tableau 9 pt et « Page x / y » ; présentation
  seule ; la borne n'est pas concernée) ; `pos_identite_v3_test.dart` (référence 5.14.0+67) ; `pos_version_test.dart` :
  1.27.0+53 ;
- 1.26.0 : Prestige Mobile V3 5.13.0+66 fusionnée (recherche « contient » au Pointage BL, à la Réception BL et au
  Contrôle Livraison ; réglage « Contient » par défaut pour les produits et les clients de la vente à crédit, donc aussi
  pour la recherche tapée de la borne ; message du serveur affiché à la mise à jour d'emplacement et d'EAN) ;
  `pos_identite_v3_test.dart` (référence 5.13.0+66) ; `pos_version_test.dart` : 1.26.0+52 ;
- 1.25.0 : Prestige Mobile V3 5.12.0+65 fusionnée (Mise à jour Emplacement : nouveau mode « Par emplacement »,
  produits scannés puis mis à jour un par un ; champ emplacement du produit suivant de nouveau saisissable ; la borne
  n'est pas concernée) ; `pos_identite_v3_test.dart` (référence 5.12.0+65) ; `pos_version_test.dart` : 1.25.0+51 ;
- 1.24.0 : Prestige Mobile V3 5.11.0+64 fusionnée (réserve : collecte au terminal d'une suggestion, produit suivant
  automatique, « Valider la sortie » / « Valider l'entrée » ; vente / prévente : la dernière saisie est toujours
  cherchée ; la borne n'est pas concernée) ; `pos_identite_v3_test.dart` (référence 5.11.0+64) ;
  `pos_version_test.dart` : 1.24.0+50 ;
- 1.23.0 : Prestige Mobile V3 5.10.0+63 fusionnée (pointage BL et contrôle réserve : quantités vendue / entrée à
  côté de la saisie, si le serveur les donne ; ticket de prévente assurance avec le total ; la borne n'est pas
  concernée) ; `pos_identite_v3_test.dart` (référence 5.10.0+63) ; `pos_version_test.dart` : 1.23.0+49 ;
- 1.22.0 : Prestige Mobile V3 5.9.0+62 fusionnée (synchronisations des terminaux : officine et heure de saisie gardées
  avec les opérations de la file hors ligne de Prestige Mobile, en-têtes X-Officine… sur les seuls envois de cette
  file, annonce de la file à la connexion ; la borne crée ses préventes en ligne, jamais en file : aucun de ces
  en-têtes, rien ne change pour elle) ; `pos_identite_v3_test.dart` (référence 5.9.0+62) ; `pos_version_test.dart` :
  1.22.0+48 ;
- 1.21.1 : Prestige Mobile V3 5.8.1+61 fusionnée (écran de vente de Prestige Mobile sans débordement sur un téléphone
  en paysage — la borne n'utilise pas cet écran — ; Prestige Pointage 1.5.1 et 1.5.2, sans code partagé ; rien ne
  change pour la borne) ; `pos_identite_v3_test.dart` (référence 5.8.1+61) ; `pos_version_test.dart` : 1.21.1+47 ;
- 1.21.0 : Prestige Mobile V3 5.8.0+60 fusionnée (contrôle d'une suggestion de réserve par pointage — menu Réserve de
  Prestige Mobile, absent de la borne — ; code partagé avec Prestige Pointage 1.5.0 : en-têtes X-Appareil /
  X-Appareil-Nom sur v1/rh/moi* seulement, jamais appelés par la borne ; rien ne change pour la borne) ;
  `pos_identite_v3_test.dart` (référence 5.8.0+60) ; `pos_version_test.dart` : 1.21.0+46 ;
- 1.20.1 : Prestige Mobile V3 5.7.1+59 fusionnée (code partagé avec Prestige Pointage 1.4.0 : canal natif
  `prestige/ecran` jamais appelé par la borne, motif facultatif du pointage ; rien ne change pour la borne) ;
  `pos_identite_v3_test.dart` (référence 5.7.1+59) ; `pos_version_test.dart` : 1.20.1+45 ;
- 1.20.0 : Prestige Mobile V3 5.7.0+58 fusionnée (QR des modes de règlement lus par leur adresse — serveur du
  26/11 —, vue de validation finale avant l'envoi de la vente, contrôle des BL réglé par le serveur quand il
  l'annonce — demande 75 —) ; `pos_identite_v3_test.dart` (référence 5.7.0+58) ; `pos_version_test.dart` : 1.20.0+44 ;
- 1.19.1 : Prestige Mobile V3 5.6.1+57 fusionnée (demandes 73 et 74 livrées par le serveur, `936be80` : refus 423
  « heure du serveur fausse » avec le `msgAppli` s'il est présent et non vide, sinon le `msg` ; emplacements de la
  réserve lus sous les noms livrés) ; `pos_horloge_msg_appli_test.dart` (borne : présent, "", absent) ;
  `pos_identite_v3_test.dart` (référence 5.6.1+57) ; `pos_version_test.dart` : 1.19.1+43 ;
- 1.19.0 : Prestige Mobile V3 5.6.0+56 fusionnée (QR configuré du mobile money de nouveau visible à l'encaissement,
  emplacement de la réserve affiché dès que le serveur l'envoie — demande 74 —, contrôle des suggestions de réserve
  traitées comme sur le web) ; `pos_identite_v3_test.dart` (référence 5.6.0+56) ; `pos_version_test.dart` : 1.19.0+42 ;
- 1.18.0 : Prestige Mobile V3 5.5.0+55 fusionnée (heure du serveur fausse, transmission du serveur du 24/11 : refus
  HTTP 423 affiché avec le message du serveur, aucune relance, préventes de la borne non créées et message affiché,
  files gardées et envoyées une fois après la correction) : `pos_horloge_test.dart` ; `pos_identite_v3_test.dart`
  (référence 5.5.0+55) ;
  `pos_version_test.dart` : 1.18.0+41 ;
- 1.17.0 : Prestige Mobile V3 5.4.0+54 fusionnée (2e ticket des ventes à crédit rétabli, réédition des ventes,
  « Contraste d'impression » renforcé par défaut) ; PrestigePOS : ticket du serveur envoyé aux imprimantes externes avec
  le même contraste (`TicketEscPos.matricePng`), ticket ESC/POS de la borne en gras si renforcé, option « Contraste
  renforcé » dans la page Imprimante, réglage chargé au démarrage (`main_pos`) : `pos_contraste_test.dart` ;
  `pos_identite_v3_test.dart` (référence 5.4.0+54) ; `pos_version_test.dart` : 1.17.0+40 ;
- 1.16.0 : Prestige Mobile V3 5.3.0+53 fusionnée (pointage sur un terminal sans service d'empreinte Sunmi : bandeau
  « badge ou code personnel », réglage « Confirmer le pointage par empreinte ») ; PrestigePOS n'a aucun pointage :
  `PosActivity` inchangée, rien de ce changement n'y est atteint : `pos_pointage_empreinte_test.dart` ;
  `pos_identite_v3_test.dart` (référence 5.3.0+53) ; `pos_version_test.dart` : 1.16.0+39 ;
- 1.15.0 : Prestige Mobile V3 5.2.0+52 fusionnée (présentation de l'accueil de Prestige Mobile au choix : Actuelle,
  Metro mosaïque, Metro bandes) ; accueil de PrestigePOS inchangé ; identité et icône inchangées :
  `pos_identite_v3_test.dart` (référence 5.2.0+52) ; `pos_version_test.dart` : 1.15.0+38 ;
- 1.14.0 : Prestige Mobile V3 5.1.0+51 fusionnée (retours du pharmacien du 20/11 : texte tapé repris dans la liste
  des résultats, fenêtre de quantité, premier ticket Sunmi, « Préparation du ticket… », taux des organismes plafonnés à
  100 %, Analyse article) ; imprimante intégrée de la borne reconnue au fabricant Sunmi, service d'impression lié au
  démarrage (`main_pos`), ticket envoyé après la connexion réelle : `pos_imprimante_sunmi_test.dart` ; identité et icône
  inchangées : `pos_identite_v3_test.dart` (référence 5.1.0+51) ; `pos_version_test.dart` : 1.14.0+37 ;
- 1.13.4 : Prestige Mobile V3 5.0.1+50 fusionnée (icônes de Mobile V3 sans cadre, version lue dans `pubspec.yaml`, APK
  `PrestigeMobileV3-release-…`) : icône adaptative de PrestigePOS (`src/pos`) inchangée, vérifiée dans l'APK par la CI
  (icône XML) : `pos_identite_v3_test.dart` ; `pos_version_test.dart` : 1.13.4+36 ;
- 1.13.3 : Prestige Mobile V3 5.0.0+49 fusionnée (nouvelle application `com.dici.prestigemobile.v3`, nom et icône
  « V3 ») : identité de PrestigePOS inchangée (identifiant, nom, activité, fichiers d'icône, aucune requête de l'ancienne
  application) : `pos_identite_v3_test.dart` ; `pos_version_test.dart` : 1.13.3+35 ;
- 1.13.2 : Prestige Mobile 4.15.2+48 — réponse du serveur aux demandes 64 et 65 (règle du pharmacien : payer à la borne
  termine la vente) : borne toujours `cloturer:true`, plus de repli `cloturer:false`, mobile money non proposé sans droit
  de clôture, refus « caisse fermée » → ticket de prévente ; caisse : refus du panier verrouillé affichés tels quels :
  `pos_droits_test.dart`, `pos_mobile_money_test.dart` ; `pos_version_test.dart` : 1.13.2+34 ;
- 1.13.1 : Prestige Mobile 4.15.1+47 — réponse du serveur à la demande 63 : ticket du serveur en niveaux de gris converti
  en 1 bit (conversion partagée, Sunmi et imprimantes externes ; avant, un PNG gris sortait tout noir sur l'imprimante
  externe), droit P_REMISE_VENTE et « sans remise » à la caisse : `pos_ticket_serveur_test.dart` (PNG gris 58 / 80 mm) ;
  `pos_version_test.dart` : 1.13.1+33 ;
- `pos_play_test.dart` (1.3.0) : saveur pos dans le workflow Google Play, targetSdk 36 pour la version Play seulement
  (APK des bornes sans `playStore`), règles Play (administrateur sans politique, HOME désactivé par défaut, tâche
  verrouillée, démarrage, Bluetooth, USB) ;
- `pos_version_test.dart` : saveurs, version 1.0.0+1, manifestes, icônes, configurations Android Studio, CI.

Captures : `APERCUS=1 flutter test test/outils/captures_prestigepos_test.dart --update-goldens`.
