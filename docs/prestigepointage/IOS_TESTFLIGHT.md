# Prestige Pointage sur iPhone — envoi vers TestFlight

Ce guide est pour le titulaire du compte Apple Developer. Il reprend le fonctionnement déjà utilisé pour
**Prestige Pharmacien** (dépôt `airm5500/prestige_app`, `docs/ios/README.md`) : même compte, même clé API, mêmes
quatre secrets. Les étapes 1 à 3 se font **une fois** ; ensuite, chaque version s'envoie en modifiant un fichier.

> **Sécurité.** La clé API (fichier `.p8`) ne doit jamais être envoyée par e-mail, messagerie ou conversation. Vous
> la déposez vous-même dans GitHub (étape 3) ; elle n'est ensuite lisible par personne, ni affichée dans les journaux.

## Ce qu'il faut

| Élément | Valeur pour Prestige Pointage |
|---|---|
| Identifiant de l'application (bundle ID) | **`com.dici.prestigepointage`** (le même que sur Android) |
| Nom affiché sur l'iPhone | « Prestige Pointage » |
| Version | celle d'Android : `android/app/prestigepointage-version.properties` (aujourd'hui **1.5.2**, code **12**) |
| Compte | Apple Developer Program (le même que pour Prestige Pharmacien) |
| Clé API App Store Connect | clé d'**équipe** avec l'accès **Admin** : la même que celle de Prestige Pharmacien convient |
| iPhone des testeurs | iOS **15.5** ou plus récent, application **TestFlight** (gratuite, App Store) |

## 1. Enregistrer l'identifiant (Apple Developer)

<https://developer.apple.com/account> › **Certificates, Identifiers & Profiles** › **Identifiers** › **+** ›
**App IDs** › **App** › Description « Prestige Pointage », Bundle ID **Explicit** : `com.dici.prestigepointage` ›
**Register**. Aucune « capability » à cocher.

## 2. Créer l'application (App Store Connect)

<https://appstoreconnect.apple.com> › **Apps** › **+** › **Nouvelle app** :

- Plateformes : **iOS** ;
- Nom : « Prestige Pointage » (nom public, modifiable plus tard ; il doit être libre sur l'App Store) ;
- Langue principale : **Français** ;
- Identifiant de lot (bundle ID) : `com.dici.prestigepointage` (il apparaît dans la liste après l'étape 1) ;
- SKU : par exemple `prestige-pointage` ;
- Accès : complet.

## 3. Déposer les secrets dans le dépôt prestige_vente_app

Ce sont **les mêmes quatre secrets** que ceux déjà déposés dans `airm5500/prestige_app`, avec les **mêmes valeurs**.
GitHub ne permet pas de relire un secret : reprenez les valeurs à leur source (tableau ci-dessous). La même clé d'équipe
Admin sert pour les deux applications ; il n'est pas utile d'en créer une autre.

Dépôt **`airm5500/prestige_vente_app`** › **Settings** › **Secrets and variables** › **Actions** › onglet
**Secrets** › **New repository secret**, quatre fois :

| Secret GitHub | Où le trouver |
|---|---|
| `APP_STORE_CONNECT_KEY_ID` | App Store Connect › **Utilisateurs et accès** › **Intégrations** › **App Store Connect API** › **Clés d'équipe** : colonne « ID de la clé » (10 caractères, celui du nom `AuthKey_XXXXXXXXXX.p8`) |
| `APP_STORE_CONNECT_ISSUER_ID` | même page : « ID de l'émetteur » (en haut, forme `xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx`) |
| `APP_STORE_CONNECT_PRIVATE_KEY` | **tout le contenu** du fichier `AuthKey_XXXXXXXXXX.p8` gardé lors de la création de la clé (ouvrir avec un éditeur de texte, tout copier, lignes `-----BEGIN PRIVATE KEY-----` et `-----END PRIVATE KEY-----` comprises). Fichier perdu : créer une nouvelle clé d'équipe Admin et mettre à jour les secrets des deux dépôts. |
| `APPLE_TEAM_ID` | <https://developer.apple.com/account> › **Membership details** : « Team ID » (10 caractères) |

Facultatif, onglet **Variables** du même écran :

- `TESTFLIGHT_GROUP` : nom exact d'un groupe de testeurs TestFlight à qui donner chaque build (sinon : testeurs
  internes seulement, qui reçoivent quand même chaque build) ; on peut aussi donner le groupe dans le fichier de
  demande (ligne `groupe: <nom>`, voir « Testeurs externes et lien public ») ;
- `IOS_BUNDLE_ID_POINTAGE` : seulement si l'identifiant devait être différent de `com.dici.prestigepointage`.

Tant que les quatre secrets n'existent pas, rien n'est envoyé : le workflow affiche seulement la notice « Secrets App
Store Connect absents ». La compilation iOS de contrôle (sans signature) tourne quand même.

## 4. Lancer un envoi

**Le plus simple :** demander « envoie Prestige Pointage sur TestFlight ». La version en cours (`<nomVersion>+<codeVersion>`
de `android/app/prestigepointage-version.properties`, par exemple `1.5.0+10`) est écrite en **première ligne** du
fichier `ios/DEMANDE_TESTFLIGHT_POINTAGE` de la branche `pres-/tender-thompson-ang0ls`, puis poussée. Cette
modification lance l'envoi. Une première ligne différente de la version est refusée (« Demande TestFlight … ne
correspond pas … »). Les lignes suivantes gardent l'historique des demandes : en ajouter une relance l'envoi de la même
version.

**Vous-même, depuis GitHub :** modifier ce fichier dans l'interface web (crayon, puis « Commit changes » sur la branche
`pres-/tender-thompson-ang0ls`) ; ou **Actions** › **TestFlight — Prestige Pointage (iOS)** › **Run workflow** (numéro
de build, groupe et notes au choix ; ce bouton n'apparaît que lorsque le workflow est sur la branche par défaut du
dépôt). Aucune étiquette (tag) n'est utilisée.

Ce que fait le workflow (`.github/workflows/testflight-pointage.yml`) :

Les deux jobs macOS tournent sur l'image GitHub `macos-26` (arm64) et prennent le plus récent Xcode **stable 27 ou
plus** (SDK iOS 27, exigé par Apple pour les envois à partir d'avril 2027, avertissement ITMS-90725). Le libellé
`xcode-27` (image macOS 27 avec Xcode 27.x) n'est servi par aucune machine pour ce dépôt (essai du 04/12 : job annulé
par GitHub, « not acquired by Runner of type hosted ») ; `macos-26` n'a encore que Xcode 26.x : repli sur le plus
récent 26 ou plus, avec un avertissement dans le résumé du run (accepté par Apple jusqu'en avril 2027). Dès que
`macos-26` contiendra un Xcode 27 stable, il sera pris sans rien changer. `xcodebuild -version` est affiché dans les
deux jobs.

1. **compilation-ios** : `flutter build ios --release --no-codesign --flavor pointage -t lib/main_pointage.dart`, puis
   contrôle du paquet (identifiant, version, nom « Prestige Pointage », iOS 15.5 minimum, textes des autorisations,
   `ITSAppUsesNonExemptEncryption = false`). Sans secret ni signature ; tourne aussi à chaque modification de `ios/`,
   de `lib/prestigepointage/` ou du workflow sur la branche.
2. **testflight** (seulement si un envoi est demandé et que les secrets existent) : Xcode 27 ou plus (repli 26 avec avertissement),
   contrôle de la forme des secrets et de la clé `.p8`, vérification de la clé et de l'application auprès d'Apple,
   `flutter build ios --config-only --flavor pointage`, archive `-scheme pointage -configuration Release-pointage`
   **sans signature** (depuis 1.5.2 : la signature de l'archive créait un certificat « Apple Development » neuf sur
   chaque machine GitHub, jusqu'à la limite du compte), puis export de l'IPA signé par la signature dans le nuage
   d'Apple (`-allowProvisioningUpdates` avec la clé API : aucun certificat ni profil à gérer), envoi avec les notes « Quoi tester » en français, puis, si un groupe est
   donné : ajout du build au groupe et, pour un groupe **externe**, soumission à la vérification bêta d'Apple (voir
   « Testeurs externes et lien public ») ; sans groupe : notice « testeurs internes seulement » ; enfin suppression de
   la clé.

Numéro de build : `<codeVersion>.<numéro de l'envoi>` (par exemple `10.3`), toujours différent comme l'exige Apple ;
version affichée : `nomVersion` (par exemple `1.5.0`). Compter 20 à 40 minutes : construction, signature, envoi, puis
traitement par Apple (la build passe « En traitement » puis « Prête à tester » dans App Store Connect › TestFlight).

Erreurs fréquentes (messages du workflow) : « Application introuvable » (étape 2 non faite ou identifiant différent),
« Clé individuelle » ou « Clé App Store Connect refusée » (secrets à revoir), « Cloud signing permission error » (la
clé n'a pas l'accès Admin).

## 5. Les testeurs

- **Testeurs internes** (jusqu'à 100 membres de l'équipe App Store Connect) : App Store Connect › Prestige Pointage ›
  **TestFlight** › **Testeurs internes** › **+** › créer un groupe › ajouter les personnes. Pas d'examen d'Apple.
- **Testeurs externes** (employés de l'officine, par e-mail ou lien public) : **TestFlight** › **Testeurs externes** ›
  **+**. La première build d'une version passe un court examen bêta d'Apple : renseigner « Informations de test »
  (contact, et expliquer que l'application se connecte au serveur Prestige de l'officine sur son réseau local).

### Testeurs externes et lien public

Un build n'apparaît dans le **lien public** (et chez les testeurs externes) qu'une fois **ajouté au groupe externe ET
approuvé par la vérification bêta d'Apple** (Beta App Review). Tant qu'aucun build du groupe n'est approuvé, le lien
affiche « Testers cannot join public link until this group has an approved build ». Le workflow fait les deux, à
condition de connaître le nom du groupe.

Une fois, dans App Store Connect (Prestige Pointage › **TestFlight**) :

1. **Testeurs externes** › **+** : créer le groupe (par exemple « DICI »), ajouter les testeurs et/ou activer le
   **lien public** ;
2. **Informations de test** (Test Information, menu de gauche) : **description bêta** (Beta App Description),
   **e-mail de commentaires** (Feedback Email), **coordonnées** pour la vérification (prénom, nom, téléphone, e-mail),
   et, si l'application exige une connexion, un **compte de démonstration** ; dans les notes pour la vérification,
   expliquer que l'application se connecte au serveur Prestige de l'officine sur son réseau local. Enregistrer.

Puis donner le **nom exact** du groupe au workflow, au choix (priorité dans cet ordre) :

1. champ **groupe** de **Run workflow** ;
2. ligne facultative `groupe: <nom>` dans `ios/DEMANDE_TESTFLIGHT_POINTAGE` (par exemple `groupe: DICI`, en 2e ligne,
   sous la version ; la 1re ligne reste la version) ;
3. variable de dépôt `TESTFLIGHT_GROUP` (Settings › Secrets and variables › Actions › Variables).

Nom accepté : lettres, chiffres, espaces et tirets, 1 à 64 caractères (il n'est jamais interpolé dans une commande :
lu par `.github/scripts/testflight_groupe.py` et envoyé seulement à l'API d'Apple).

Étape « Groupe de testeurs et vérification bêta (lien public) » du job testflight, après le traitement du build :
appels directs à l'API App Store Connect (jeton ES256 signé depuis la clé `.p8`, PyJWT et cryptography en versions
épinglées ; ni la clé ni le jeton ne sont affichés) : recherche du groupe, ajout du build, puis pour un groupe externe
`POST /v1/betaAppReviewSubmissions`. Messages possibles :

- « soumis, en attente de vérification par Apple » : rien à faire, le build arrive dans le lien public à
  l'approbation (souvent moins de 24 h ; les builds suivants d'une même version sont en général approuvés plus vite) ;
- « déjà soumis : … » (en attente, en cours, approuvé ou refusé) : le job reste vert ;
- « Informations de test manquantes » (erreur) : remplir les champs listés dans **TestFlight** › **Informations de
  test**, puis relancer l'envoi ;
- « Groupe introuvable » (erreur, avec la liste des groupes existants) : corriger le nom ;
- un groupe interne et un groupe externe portent le même nom (cas de « DICI ») : le groupe **externe** est choisi
  (c'est lui qui a le lien public) ; groupe interne seul : notice (un groupe interne reçoit automatiquement chaque
  build, Apple refuse l'ajout manuel : « Cannot add internal group to a build ») ;
- aucun groupe donné : notice « build disponible pour les testeurs internes seulement ; définissez la variable de
  dépôt TESTFLIGHT_GROUP (nom exact du groupe externe) pour le lien public » (ou la ligne `groupe:`), job vert.

Note : `asc` 5.14.3 sait aussi soumettre (`asc builds add-groups … --submit --confirm`), mais s'arrête sans rien
envoyer quand il ne peut pas prouver que le build est prêt, sans dire pourquoi ; l'appel direct permet des messages
précis (déjà soumis, informations de test manquantes, groupe introuvable).

### Sur l'iPhone

Installer **TestFlight**, ouvrir l'invitation (ou le lien public) › **Accepter** › **Installer**. Au premier accès au
serveur, iOS demande l'autorisation **« réseau local »** : répondre **Autoriser** (sinon le serveur de l'officine est
injoignable ; à rétablir dans Réglages › Confidentialité et sécurité › Réseau local).

## Ce qui change sur iPhone

| Fonction | Android | iPhone |
|---|---|---|
| Connexion, pointage, sortie momentanée, historique, mes demandes | oui | identique |
| Identifiant de l'appareil (`X-Appareil`, `v1/appareil/nom`) | SHA-256(ANDROID_ID + « : » + paquet) | SHA-256(identifierForVendor + « : » + bundle ID), gardé dans le trousseau iOS pour rester le même après une réinstallation |
| QR de l'officine (si elle l'exige) | appareil photo | appareil photo (autorisation demandée au premier scan) |
| Écran du badge : capture d'écran | **interdite** (FLAG_SECURE) | **impossible à interdire** sur iOS (voir ci-dessous) |
| Écran du badge : aperçu dans le sélecteur d'applications | masqué | masqué (voile vert « Badge masqué. ») |
| Écran du badge : enregistrement ou recopie de l'écran | interdit | badge recouvert tant que l'enregistrement ou la recopie (AirPlay) dure |
| Luminosité au maximum pendant le badge | oui | oui, rendue dès que l'application passe en arrière-plan |
| Type de réseau dans le message « hors du réseau de la pharmacie » | oui | oui |

**Limite iOS — capture d'écran du badge.** Apple ne donne aucun moyen d'empêcher une capture d'écran : un employé peut
photographier son propre badge pendant les 60 s d'affichage, comme il pourrait le photographier avec un autre
téléphone. Les protections restent celles du serveur et de l'application : badge relu à chaque affichage (affichages
comptés et limités par le serveur), affiché 60 s puis oublié, jamais écrit ni journalisé, connexion au poste avec le
code PIN quand l'officine l'exige, badge réimprimable (donc révocable) par l'administrateur.

## Pour les développeurs

- Saveurs iOS : schémas Xcode `pointage` et `mobile` (`ios/Runner.xcodeproj/xcshareddata/xcschemes`), configurations
  `Debug-pointage`, `Release-pointage`, `Profile-pointage` (et `-mobile`), comme Flutter l'exige pour `--flavor`.
  `pubspec.yaml` garde `default-flavor: mobile`.
- Identité : `ios/Flutter/Pointage.xcconfig` (bundle ID, nom affiché, icône `AppIconPointage`, textes des
  autorisations) ; saveur mobile (Prestige Mobile V3) : `ios/Flutter/Mobile.xcconfig`, envoi TestFlight
  `docs/IOS_TESTFLIGHT_MOBILE.md`.
- iOS 15.5 minimum (google_mlkit_text_recognition) : projet Xcode et `ios/Podfile`.
- Icône (1.5.3, style de Prestige Mobile V3) : `ios/Runner/Assets.xcassets/AppIconPointage.appiconset` (1024 × 1024,
  RGB sans alpha), dessin de `assets/icon/icon_pointage.png` (boule vert sarcelle en relief, horloge blanche, pastille
  ambre cochée) à 86 % sur fond blanc plein cadre, comme `AppIconMobile` ; iOS arrondit lui-même les coins. Générée,
  avec les icônes Android de `android/app/src/pointage/res`, par `python3 tool/icone_prestigepointage.py` (Pillow).
- `ios/Runner/Info.plist` : nom et textes par variables `PRESTIGE_*` ; ATS `NSAllowsLocalNetworking` seulement ;
  `NSLocalNetworkUsageDescription` ; `ITSAppUsesNonExemptEncryption = false`. Prestige Pointage ne demande que
  l'appareil photo ; les textes de position, photos et médiathèque sont exigés par l'App Store pour des modules communs
  de Prestige Mobile présents dans l'application (geolocator, image_picker, file_picker), jamais appelés par Prestige
  Pointage, donc jamais affichés.
- Canaux natifs : `ios/Runner/AppDelegate.swift` (`prestige/fingerprint` : `empreinteAppareil`, `hardwareInfo` ;
  `prestige/ecran` : `proteger`, `luminosite`, `reseau` ; `prestige/pointage` : « non installée »). Tout autre appel
  répond « non implémenté » et le code Dart a son repli (aucun plantage). Lecteur d'empreinte Sunmi, NFC, borne et
  imprimante Sunmi : absents sur iPhone et jamais appelés par Prestige Pointage (`sunmi_printer_plus` a un module iOS
  vide ; `camera_android` n'existe que sur Android).
- Construire sur un Mac : `flutter build ios --release --no-codesign --flavor pointage -t lib/main_pointage.dart`.
