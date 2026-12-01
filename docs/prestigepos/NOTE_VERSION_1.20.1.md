# PrestigePOS 1.20.1 (versionCode 45)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.7.1+59** (code partagé, fusion de `f1c3489` ; détail :
`docs/NOTE_VERSION_5.7.1.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.7.1)

- Canal natif `prestige/ecran` (`EcranBridge.kt`, enregistré par `MainActivity` : écran protégé, luminosité, type de
  réseau) pour Prestige Pointage 1.4.0 ; `PosActivity` ne l'enregistre pas et la borne ne l'appelle jamais.
- `MobileApi.pointer` : `motif` facultatif (Prestige Pointage) ; sans motif, corps identique.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.20.1+45
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.20.1.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.7.1+59 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.20.1+45.
