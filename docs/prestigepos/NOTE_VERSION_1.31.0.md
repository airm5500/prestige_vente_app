# PrestigePOS 1.31.0 (versionCode 58)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.18.0+72** (code partagé, fusion de `f21f3cb` ; détail :
`docs/NOTE_VERSION_5.18.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.18.0)

- Prestige Mobile : le **PDF du rapport de pointage BL** reprend les quantités vendue et entrée par ligne (colonnes
  « Vendu » / « Entré », « -5 » / « +3 » en noir, même référence que l'écran), relues juste avant l'édition ; sans la
  route du serveur ou sans mouvement, PDF inchangé ; lecture impossible : mention « Quantités vendues/entrées
  indisponibles ». Aucune demande serveur nouvelle.
- **PrestigePOS n'a ni le Pointage BL ni son rapport PDF** (borne libre-service et son administration seulement) :
  aucun de ses écrans n'ouvre le rapport ni ne relit les mouvements (aucune requête
  `v1/commande/bon/{blId}/mouvements`). Borne, panier, paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.31.0+58
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.31.0.apk`.

## Contrôles

- `test/prestigepos/pos_rapport_bl_mouvements_test.dart` (nouveau) : rapport de pointage BL, PDF et relecture des
  mouvements jamais ouverts par PrestigePOS.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.18.0+72 (REFERENCE_MOBILE =
  `f21f3cb6d86a78be3580d2d7f57c3be1591d2d13`).
- `test/prestigepos/pos_version_test.dart` : 1.31.0+58.
