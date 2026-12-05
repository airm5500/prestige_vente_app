# PrestigePOS 1.21.1 (versionCode 47)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.8.1+61** (code partagé, fusion de `ba5b6d8` ; détail :
`docs/NOTE_VERSION_5.8.1.md`). Les versions 1.5.1 et 1.5.2 de Prestige Pointage (sans code partagé) et les captures
des fiches des boutiques (outil hors CI) arrivent avec cette fusion.

## Ce qui change (code partagé avec Prestige Mobile V3 5.8.1)

- Écran de vente de Prestige Mobile (`lib/ventes/prevente/vente_screen.dart`, `lib/ventes/common/vente_layout.dart`) :
  sur un téléphone en paysage, plus de débordement sous « Total à payer » (zones qui défilent au-dessus du panier,
  pied sur une ligne) ; portrait et tablette inchangés. La borne n'utilise pas cet écran (`lib/borne/`).

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.21.1+47
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.21.1.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.8.1+61 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.21.1+47.
