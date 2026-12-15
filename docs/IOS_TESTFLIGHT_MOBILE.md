# Prestige Mobile V3 sur iPhone — envoi vers TestFlight

Même fonctionnement que pour Prestige Pointage (`docs/prestigepointage/IOS_TESTFLIGHT.md`) : même compte Apple, même
clé API, **mêmes quatre secrets, déjà déposés dans le dépôt**. Il ne reste qu'à enregistrer l'identifiant de
Prestige Mobile V3 et à créer sa fiche dans App Store Connect (étapes 1 et 2, une seule fois) ; ensuite, chaque version
s'envoie en modifiant un fichier.

> **Sécurité.** La clé API (fichier `.p8`) ne doit jamais être envoyée par e-mail, messagerie ou conversation. Elle
> reste dans les secrets GitHub, lisible par personne et jamais affichée dans les journaux.

## Ce qu'il faut

| Élément | Valeur pour Prestige Mobile V3 |
|---|---|
| Identifiant de l'application (bundle ID) | **`com.dici.prestigemobile.v3`** (le même que sur Android) |
| Nom affiché sur l'iPhone | « Prestige Mobile V3 » (comme le lanceur Android) |
| Version | celle de `pubspec.yaml` (`version: X.Y.Z+N`, aujourd'hui **5.8.1+61**) |
| Saveur Flutter / point d'entrée | `mobile` / `lib/main.dart` (schéma Xcode `mobile`, configuration `Release-mobile`) |
| Compte, clé API, secrets | ceux de Prestige Pointage (clé d'**équipe** avec l'accès **Admin**) : rien à refaire |
| iPhone des testeurs | iOS **15.5** ou plus récent, application **TestFlight** (gratuite, App Store) |

## 1. Enregistrer l'identifiant (Apple Developer)

<https://developer.apple.com/account> › **Certificates, Identifiers & Profiles** › **Identifiers** › **+** ›
**App IDs** › **App** › Description « Prestige Mobile V3 », Bundle ID **Explicit** : `com.dici.prestigemobile.v3` ›
**Register**. Aucune « capability » à cocher.

## 2. Créer l'application (App Store Connect)

<https://appstoreconnect.apple.com> › **Apps** › **+** › **Nouvelle app** :

- Plateformes : **iOS** ;
- Nom : « Prestige Mobile V3 » (nom public, modifiable plus tard ; il doit être libre sur l'App Store — sinon par
  exemple « Prestige Mobile V3 Officine ») ;
- Langue principale : **Français** ;
- Identifiant de lot (bundle ID) : `com.dici.prestigemobile.v3` (il apparaît dans la liste après l'étape 1) ;
- SKU : libre, par exemple `prestige-mobile-v3` ;
- Accès : complet.

Rien d'autre n'est nécessaire pour TestFlight (captures, description et prix ne servent qu'à la publication sur
l'App Store).

Facultatif, dans GitHub (**Settings** › **Secrets and variables** › **Actions** › onglet **Variables**) :

- `TESTFLIGHT_GROUP` : nom exact du groupe de testeurs à qui donner chaque build (variable commune aux deux
  applications : le groupe doit alors exister dans les deux fiches ; sinon, ligne `groupe: <nom>` dans le fichier de
  demande, voir « Testeurs externes et lien public ») ;
- `IOS_BUNDLE_ID_MOBILE` : seulement si l'identifiant devait être différent de `com.dici.prestigemobile.v3` (par
  exemple s'il était déjà pris).

## 3. Lancer un envoi

**Le plus simple :** demander « envoie la 5.8.1 sur TestFlight ». La version de `pubspec.yaml` (par exemple
`5.8.1+61`) est écrite en **première ligne** du fichier `ios/DEMANDE_TESTFLIGHT_MOBILE` de la branche
`pres-/tender-thompson-ang0ls`, puis poussée : cette modification lance l'envoi. Une première ligne différente de la
version est refusée (« Demande TestFlight … ne correspond pas … »). Les lignes suivantes gardent l'historique des
demandes : en ajouter une relance l'envoi de la même version.

**Vous-même, depuis GitHub :** modifier ce fichier dans l'interface web (crayon, puis « Commit changes » sur la branche
`pres-/tender-thompson-ang0ls`) ; ou **Actions** › **TestFlight — Prestige Mobile V3 (iOS)** › **Run workflow**
(numéro de build, groupe et notes au choix ; ce bouton n'apparaît que lorsque le workflow est sur la branche par défaut
du dépôt). Aucune étiquette (tag) n'est utilisée.

Ce que fait le workflow (`.github/workflows/testflight-mobile.yml`), sur l'image GitHub `macos-26` avec le plus récent
Xcode stable 27 ou plus (repli sur 26 avec un avertissement, comme pour Prestige Pointage) :

1. **verifier** : envoi demandé ? première ligne de la demande = version de `pubspec.yaml` ? secrets présents ?
2. **compilation-ios** : `flutter build ios --release --no-codesign --flavor mobile -t lib/main.dart`, puis contrôle
   du paquet (identifiant, version, nom « Prestige Mobile V3 », iOS 15.5 minimum, textes des autorisations,
   `ITSAppUsesNonExemptEncryption = false`, icône). Sans secret ni signature ; tourne aussi à chaque modification de
   `ios/`, `lib/`, `pubspec.yaml` ou du workflow sur la branche.
3. **testflight** (seulement si un envoi est demandé et que les secrets existent) : contrôle de la forme des secrets et
   de la clé `.p8` (fichier temporaire, droits 600, supprimé même en cas d'échec), vérification de la clé et de
   l'application auprès d'Apple, archive `-scheme mobile -configuration Release-mobile` **sans signature**, export de
   l'IPA signé par la signature dans le nuage d'Apple (`-allowProvisioningUpdates` avec la clé API : aucun certificat
   ni profil à gérer, aucun certificat créé sur la machine GitHub), envoi avec `asc` (version épinglée, empreinte
   SHA-256 vérifiée) et les notes « Quoi tester » en français ; puis, si un groupe est donné, ajout du build au groupe et,
   pour un groupe **externe**, soumission à la vérification bêta d'Apple ; sans groupe : notice « testeurs internes
   seulement ».

Numéro de build : `<N>.<numéro de l'envoi>` (par exemple `61.3`), toujours différent comme l'exige Apple ; version
affichée : `X.Y.Z` (par exemple `5.8.1`). Compter 20 à 40 minutes jusqu'à « Prête à tester » dans App Store Connect ›
Prestige Mobile V3 › TestFlight.

Erreurs fréquentes (messages du workflow) : « Application introuvable » (étapes 1-2 non faites ou identifiant
différent), « Clé App Store Connect refusée » (secrets à revoir), « Cloud signing permission error » (la clé n'a pas
l'accès Admin), « Certificats Apple » (« maximum number of certificates » : révoquer les anciens certificats
« Apple Development » créés par les machines GitHub).

## 4. Les testeurs

Comme pour Prestige Pointage : testeurs internes (membres de l'équipe App Store Connect, sans examen d'Apple) ou
externes (par e-mail ou lien public, court examen bêta d'Apple à la première build : renseigner « Informations de
test » et expliquer que l'application se connecte au serveur Prestige de l'officine sur son réseau local).

### Testeurs externes et lien public

Même fonctionnement que Prestige Pointage (`docs/prestigepointage/IOS_TESTFLIGHT.md`, même section, même script
`.github/scripts/testflight_groupe.py`) : un build n'apparaît dans le **lien public** qu'une fois **ajouté au groupe
externe ET approuvé par la vérification bêta d'Apple**.

Une fois, dans App Store Connect (Prestige Mobile V3 › **TestFlight**) : **Testeurs externes** › **+** (créer le
groupe, ajouter les testeurs et/ou activer le lien public), puis **Informations de test** : description bêta, e-mail
de commentaires, coordonnées (prénom, nom, téléphone, e-mail), compte de démonstration si l'application exige une
connexion.

Nom exact du groupe, par priorité : champ **groupe** de **Run workflow** ; ligne facultative `groupe: <nom>` dans
`ios/DEMANDE_TESTFLIGHT_MOBILE` (sous la version) ; variable de dépôt `TESTFLIGHT_GROUP`. Nom accepté : lettres,
chiffres, espaces et tirets, 1 à 64 caractères. L'étape « Groupe de testeurs et vérification bêta (lien public) »
ajoute le build au groupe puis, pour un groupe externe, le soumet à la vérification bêta (`betaAppReviewSubmissions`)
avec des messages clairs : soumis / déjà soumis (job vert), « Informations de test manquantes » ou « Groupe
introuvable » (erreur) ; sans groupe : notice « testeurs internes seulement ; définissez la variable de dépôt
TESTFLIGHT_GROUP (nom exact du groupe externe) pour le lien public », job vert.

### Sur l'iPhone

Installer **TestFlight**, accepter l'invitation (ou ouvrir le lien public), **Installer**. Au premier accès au serveur, iOS demande
l'autorisation **« réseau local »** : répondre **Autoriser** (sinon le serveur de l'officine est injoignable).

## Ce qui change sur iPhone

| Fonction | Terminal Sunmi (Android) | iPhone |
|---|---|---|
| Connexion, recherche, analyse et fiche produit, ventes, préventes, assurance, réserve, réception, ordonnances | oui | identique |
| Scan des codes-barres / DataMatrix à l'appareil photo (mobile_scanner) | oui | oui (autorisation demandée au premier scan) |
| Photo / import d'ordonnance, reconnaissance de texte (ML Kit) | oui | oui |
| Impression du ticket (imprimante intégrée Sunmi) | oui | **non** : « Imprimante non connectée. » / « Ticket non imprimé », la vente est enregistrée normalement ; l'aperçu du ticket (mode test) reste disponible |
| Lecteur d'empreinte Sunmi, NFC (pointage, badges) | selon le terminal | **absents** (indiqués indisponibles ; pointage par nom et code PIN) |
| Mode kiosque de la borne | oui | **non** (la borne reste utilisable, sans verrouillage de l'écran) |
| Capture guidée (photo d'étiquette par `camera_android`) | oui | **non** : « Caméra indisponible » |
| Ouvrir Prestige Pointage depuis Prestige Mobile | oui | non (réponse « non installée ») |

Aucune de ces fonctions n'est appelée au démarrage ; chaque appel natif absent est rattrapé (aucun plantage).

## Pour les développeurs

- Identité : `ios/Flutter/Mobile.xcconfig` (bundle ID, nom affiché, icône `AppIconMobile`, textes des autorisations),
  incluse par `Debug|Release|Profile-mobile` et par les configurations sans saveur `Debug|Release|Profile` (schéma
  Runner) ; Prestige Pointage : `ios/Flutter/Pointage.xcconfig`.
- Icône : `ios/Runner/Assets.xcassets/AppIconMobile.appiconset/Icon-Mobile-1024.png` (1024 × 1024, RGB sans canal
  alpha), dessin de `assets/icon/icon_v3.png` (celui du lanceur Android) à 86 % sur fond blanc plein cadre ; iOS
  arrondit lui-même les coins. L'ancienne `AppIcon` (icône transparente d'avant la V3) n'est plus utilisée.
- Canaux natifs iOS : `ios/Runner/AppDelegate.swift` (`prestige/fingerprint` : `empreinteAppareil`, `hardwareInfo` ;
  `prestige/ecran` ; `prestige/pointage` : « non installée »). Tout autre appel répond « non implémenté ».
- Construire sur un Mac : `flutter build ios --release --no-codesign --flavor mobile -t lib/main.dart`.
- Garde-fou : `test/ios_mobile_testflight_garde_test.dart`.
