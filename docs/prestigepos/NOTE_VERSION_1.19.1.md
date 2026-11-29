# PrestigePOS 1.19.1 (versionCode 43)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.6.1+57** (code partagé ; détail :
`docs/NOTE_VERSION_5.6.1.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.6.1)

- Demande 73 livrée (serveur `integration/recette-2026-10-29`, `936be80`) : refus HTTP 423 « heure du serveur
  fausse » : la borne affiche le `msgAppli` du serveur s'il est présent et non vide, sinon le `msg` comme en 1.19.0.
  Prévente non créée, aucune relance, journal par catégorie seulement : inchangés.
- Demande 74 livrée : emplacements de la réserve lus sous les noms livrés (aucun écart avec la lecture de la 1.19.0).

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, version 1.19.1+43 (`android/app/prestigepos-version.properties`), APK
  `PrestigePOS-release-1.19.1.apk`.

## Contrôles

- `test/prestigepos/pos_horloge_msg_appli_test.dart` : prévente de la borne refusée en 423 (`msgAppli` présent, `""`,
  absent).
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.6.1+57 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.19.1+43.
