# Prestige Pointage — l'application de pointage de l'employé, sur son téléphone

Application Android **séparée** de Prestige Mobile.

**Depuis 1.3.0 (par défaut) : le téléphone de l'employé.** L'employé installe l'application sur SON téléphone, saisit
une fois l'adresse du serveur, se connecte avec SES identifiants Prestige, puis touche « Pointer mon arrivée » /
« Pointer mon départ » (routes de la demande 51, `v1/rh/moi`). Rien d'autre. Voir `NOTE_VERSION_1.3.0.md`.

**1.4.0 :** connexion au design de Prestige Mobile V3, mot de passe retenu et connexion automatique, adresse par
défaut 192.168.1.50:8080, message « hors du réseau de la pharmacie », sortie momentanée / retour / départ, badge de
l'employé affiché pour se connecter à un poste. Voir `NOTE_VERSION_1.4.0.md`.

**1.4.1 :** serveur des demandes 76, 77 et 78 (`acdf470`) : la veille marquée « hier » dans « Mes pointages »,
« Pointer mon retour » d'après le serveur (juste même après une réinstallation), limite des affichages du badge
(« Trop d'affichages… » tel quel, jamais de relecture automatique). Voir `NOTE_VERSION_1.4.1.md`.

**1.4.2 (décision du pharmacien du 02/12) : uniquement l'application de l'employé, sur son téléphone.** Elle s'ouvre
toujours sur l'espace employé ; plus de borne, d'assistant d'enrôlement ni de menu « Borne de l'officine
(administrateur) ». La borne reste disponible dans **Prestige Mobile**. Un appareil qui était une borne (1.0.0 à
1.4.1) envoie d'abord les pointages restés dans sa file (bandeau discret tant qu'il en reste), puis oublie l'identité
de la borne. Voir `NOTE_VERSION_1.4.2.md`. Les sections ci-dessous sur la borne décrivent les versions 1.0.0 à 1.4.1.

**1.4.3 :** sur une ancienne borne, les modèles d'empreinte des employés, l'état de leur partage et la copie des
employés sont effacés dès le premier lancement (la file n'en a pas besoin). Voir `NOTE_VERSION_1.4.3.md`.

**1.5.0 (plan du serveur du 03/12, avec Prestige Mobile 5.8.0) :** le téléphone doit être autorisé par l'officine
pour pointer (en-tête `X-Appareil`, bandeau orange « en attente » avec « Vérifier de nouveau », rouge « retiré »,
boutons grisés) ; « Mes demandes » : congé, permission, repos, maladie, autre (en cours / traitées, retrait confirmé
dans le bouton, nouvelle demande). Voir `NOTE_VERSION_1.5.0.md`.

**1.5.1 :** « Nouvelle demande » toujours visible ; serveur sans les demandes RH : bouton désactivé et « Les demandes
RH ne sont pas encore activées sur le serveur de l'officine (mise à jour du serveur nécessaire). » ; autre erreur :
bouton utilisable. iPhone : envoi TestFlight avec le plus récent Xcode stable 27 ou plus, repli 26 avec avertissement tant que l'image `macos-26` n'a pas Xcode 27. Voir `NOTE_VERSION_1.5.1.md`.

**1.5.2 :** badge jamais imprimé sur le web (serveur : demande 79, `imprime` null) : sous le code, « Badge pas encore
imprimé : la carte n'a pas encore été imprimée par l'administrateur. Ce code est valable dès maintenant. » ; le format
affiché reste celui du serveur. Voir `NOTE_VERSION_1.5.2.md`.

**1.5.3 :** nouvelle icône dans le style de Prestige Mobile V3 (boule vert sarcelle brillante en relief, horloge
blanche en relief, pastille ambre cochée en haut à droite) ; iPhone : le build envoyé est ajouté au groupe externe
TestFlight et soumis à la vérification bêta d'Apple (lien public). Voir `NOTE_VERSION_1.5.3.md`.

- Identifiant : `com.dici.prestigepointage`.
- Nom affiché : « Prestige Pointage », avec sa propre icône.
- Elle s'installe **à côté** de Prestige Mobile sur le même terminal.
- Côté serveur, elle repose sur la **demande 57** (commit serveur `31622a33`).

Elle est construite depuis **ce dépôt**, comme une saveur Android `pointage` :

| | Prestige Mobile | Prestige Pointage |
|---|---|---|
| Saveur Gradle | `mobile` (par défaut) | `pointage` |
| Point d'entrée | `lib/main.dart` | `lib/main_pointage.dart` |
| Version | `pubspec.yaml` | `android/app/prestigepointage-version.properties` |
| Manifeste, nom, icône | `android/app/src/main` | `android/app/src/pointage` (fusionné pour cette saveur seulement) |
| Code propre | — | `lib/prestigepointage/` (le terminal `lib/rh` est réutilisé) |

## Construire l'APK sur un poste

Il faut Flutter 3.32 et le SDK Android (comme pour Prestige Mobile).

```
flutter pub get
flutter build apk --release --flavor pointage -t lib/main_pointage.dart
```

- APK produit : `build/app/outputs/flutter-apk/app-pointage-release.apk`.
- Sans `--flavor`, `flutter build apk --release` construit toujours **Prestige Mobile**, à l'identique, car
  `default-flavor: mobile` est défini dans `pubspec.yaml`.
- La signature est la même que celle de Prestige Mobile (`android/key.properties`, sinon la clé de débogage).
- Sur la CI, le job `prestigepointage` de `build-apk.yml` construit l'APK et le contrôle (identifiant, version, nom,
  caméra, NFC, pas de position). Il le publie dans l'artefact `prestigepointage-apk`.

## Google Play (facultatif)

Le workflow est `.github/workflows/play-pointage.yml`. Il suit les mêmes conventions que Prestige Mobile (secrets,
clé d'envoi) et vise la piste « Test interne ».

1. **Créer l'application** dans la Play Console, avec l'identifiant `com.dici.prestigepointage` et le nom « Prestige
   Pointage ». Remplir la fiche, la politique de confidentialité, la classification et la sécurité des données
   (caméra pour la photo de contrôle, NFC ; aucune position).
2. **Premier envoi, à la main.** Google l'exige pour une nouvelle application. À chaque modification de Prestige
   Pointage, la CI produit l'App Bundle signé, dans l'artefact `prestigepointage-aab`, si les secrets de la clé
   d'envoi existent. Il suffit de le déposer dans « Test interne ».
3. **Envois suivants.** Écrire la version (par exemple `1.0.0+1`) en première ligne de `android/DEMANDE_PLAY_POINTAGE`,
   puis pousser. Seule une modification de ce fichier déclenche un envoi ; il faut aussi que le secret
   `PLAY_SERVICE_ACCOUNT_JSON` existe. Ce fichier n'existe pas dans le dépôt : aucun envoi n'a été fait.

Sans Google Play, il suffit d'installer l'APK de l'artefact `prestigepointage-apk`, par exemple sur un Sunmi.

## iPhone (TestFlight)

Prestige Pointage se construit aussi pour iPhone et s'envoie vers TestFlight comme Prestige Pharmacien : voir
[IOS_TESTFLIGHT.md](IOS_TESTFLIGHT.md) (secrets à déposer, lancement par `ios/DEMANDE_TESTFLIGHT_POINTAGE`, limites
iOS de l'écran du badge).

## Enrôlement (une seule fois, par un administrateur)

1. Ouvrir Prestige Pointage et saisir l'adresse du serveur Prestige, comme dans Prestige Mobile. Appuyer sur
   « Vérifier et continuer ».
2. Saisir le **code administrateur** de l'appareil, le même que dans Prestige Mobile.
3. Saisir le **compte d'un administrateur** : droit Ressources humaines `P_SM_RH` ou profil administrateur.
   - Il ne sert qu'à l'enrôlement et il est **déconnecté aussitôt**.
   - Le mot de passe n'est pas gardé.
4. Donner le **nom de l'appareil**, obligatoire (pré-rempli avec la marque et le modèle), par exemple « Borne entrée ».
5. La borne est prête. Elle ne se connecte plus jamais à un compte.
   - Chaque appel est signé avec sa clé : `v1/borne-pointage/*`, HMAC-SHA256.
   - La clé est gardée dans le stockage sécurisé d'Android (Keystore). Elle n'est jamais affichée ni journalisée, et
     elle est exclue des sauvegardes.

Ensuite :

- **Retirer une borne** : Prestige web › RH › Bornes de pointage › Retirer. La borne affiche alors « Appareil retiré :
  faites-le enrôler à nouveau ». Le même appareil réenrôlé remplace aussi l'ancienne borne.
- **Administration** : bouton en haut à droite, protégé par le code administrateur. On y trouve :
  - l'état de la borne ;
  - « Vérifier le serveur et envoyer les pointages » ;
  - la photo de contrôle ;
  - les empreintes ;
  - « Enrôler à nouveau » et « Retirer la borne de cet appareil » ;
  - « Fermer Prestige Pointage ».
- **Empreintes** :
  - Avec le partage activé sur le serveur (`KEY_EMPREINTES_PARTAGEES=1`), les modèles enrôlés ailleurs sont recopiés
    à l'ouverture, puis toutes les 15 min.
  - Sans le partage, l'enrôlement se fait sur la borne : Administration › Empreintes, avec un compte `P_SM_RH` connecté
    **temporairement** et déconnecté au retour.
  - Les modèles restent sur la borne, exactement comme en 4.4.0.

## Pointage

- **Badge** : QR imprimé `PRESTIGE-BADGE|1|…` ou code-barres 1D lus par la douchette ou la caméra, ou NFC (UID).
  - Le numéro du badge est cherché dans la copie des employés, avec les mêmes règles que la 4.6.2.
  - Le secret du QR n'est **jamais** envoyé, journalisé ni gardé.
- **Empreinte** : bouton « Pointer avec mon empreinte » si des modèles sont présents.
- **Confirmation** : « Bonjour Awa — ENTRÉE 08:02 ». Un même badge relu dans les 2 minutes est ignoré (« vous avez
  déjà pointé »). La photo de contrôle est prise si elle est activée.
- **Hors ligne** :
  - Le pointage est gardé sur la borne, dans une file SQLite, avec un identifiant obligatoire.
  - Il est envoyé **seul** au retour du serveur. Un renvoi du même pointage ne crée rien de plus (`deja`).
  - Avertissement à l'écran pour un pointage en attente depuis plus de 60 h, car le serveur le refuse au-delà de 72 h.
- **États signalés** par un bandeau :

  | État | Message |
  |---|---|
  | Borne retirée | « Appareil retiré : faites-le enrôler à nouveau » |
  | Hors du réseau de l'officine | « Borne utilisable seulement sur le réseau de l'officine » |
  | Serveur sans la demande 57 | « Serveur à mettre à jour » |
  | Horloge décalée de plus de 4 min (en-tête `Date` du serveur) | « Heure du terminal incorrecte », avec l'écart et l'heure du serveur |
  | Trop de demandes | La borne attend le délai `Retry-After` du serveur |

  Dans tous ces cas, les pointages restent en file.

## Sécurité

- Seuls `X-Borne`, `X-Borne-Date`, `X-Borne-Empreinte` et `X-Borne-Signature` circulent. La clé n'est que dans le
  stockage sécurisé.
- La signature porte sur les **octets exacts envoyés**.
- Le format est vérifié contre le code Java du serveur : `test/prestigepointage/signature_borne_test.dart`.
- L'empreinte de l'appareil (demande 56) ne sert qu'aux en-têtes et à l'enrôlement. ANDROID_ID ne quitte jamais le
  code natif.
- Aucune donnée d'employé n'est journalisée. La copie des employés ne contient que les champs réduits du serveur.
