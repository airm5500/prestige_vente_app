# PrestigePOS 1.30.0 (versionCode 57)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.17.0+71** (code partagé, fusion de `d92eb5d` ; détail :
`docs/NOTE_VERSION_5.17.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.17.0)

- Prestige Mobile : le **Pointage BL** n'est plus ouvert sur deux terminaux en même temps (routes de présence
  existantes `POST` / `GET v1/reception/{blId}/presence` : refus « Ce BL est déjà ouvert par X sur l'appareil Y depuis
  HH:MM. » avec Réessayer / Retour, signal toutes les 20 s, lecture seule en cas de course ; vérification impossible :
  pointage comme avant, avis discret). Demande 88 au serveur (ouverture exclusive atomique).
- **PrestigePOS n'a pas le Pointage BL** (borne libre-service et son administration seulement) : la vérification n'y
  est **jamais branchée** — `activerPresencePointageBl()` n'est appelé que par `lib/main.dart` (Prestige Mobile) ;
  aucune requête de présence n'est faite par PrestigePOS. Borne, panier, paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.30.0+57
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.30.0.apk`.

## Contrôles

- `test/prestigepos/pos_presence_bl_test.dart` (nouveau) : vérification jamais branchée dans PrestigePOS, aucun écran
  du Pointage BL ouvert, `PresencePointageBl.api` nul après `PosApp.installer()`.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.17.0+71 (REFERENCE_MOBILE =
  `d92eb5d668203729a6b8d066d3a765d88416bd94`).
- `test/prestigepos/pos_version_test.dart` : 1.30.0+57.
