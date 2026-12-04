# PrestigePOS 1.21.0 (versionCode 46)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.8.0+60** (code partagé, fusion de `a883950` ; détail :
`docs/NOTE_VERSION_5.8.0.md`) et Prestige Pointage 1.5.0+10 (`docs/prestigepointage/NOTE_VERSION_1.5.0.md`). Les
versions 1.4.1 à 1.4.3 de Prestige Pointage (sans code partagé) arrivent avec cette fusion.

## Ce qui change (code partagé avec Prestige Mobile V3 5.8.0)

- Réserve de Prestige Mobile : contrôle d'une suggestion traitée par pointage (plan du serveur du 03/12, point 2).
  La borne n'a pas le menu Réserve.
- `lib/rh/mobile_api.dart`, `rh_api.dart`, `rh_models.dart` : en-têtes `X-Appareil` / `X-Appareil-Nom` sur les
  appels `v1/rh/moi*` seulement, état de l'appareil lu s'il est donné (plan du 03/12, point 21). La borne n'appelle
  jamais ces routes.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.21.0+46
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.21.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.8.0+60 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.21.0+46.
