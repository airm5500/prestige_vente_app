# PrestigePOS 1.19.0 (versionCode 42)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.6.0+56** (code partagé ; détail :
`docs/NOTE_VERSION_5.6.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.6.0)

- Encaissement (saveur `mobile`) : le QR configuré du mode mobile money choisi est amené à l'écran (il tombait sous la
  barre « VALIDER » sur un Sunmi 360 dp) ; QR lu à la connexion si la lecture de la vente échoue ; agrégateur inactif :
  QR configuré affiché comme avant.
- Réserve : emplacement de la réserve affiché dans les deux sens dès que le serveur l'envoie (demande 74) ; contrôle des
  suggestions traitées comme l'onglet Suggestions du web.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change (la borne n'affiche pas de QR statique ; ses paiements passent par
  l'agrégateur, inchangés). Identité inchangée : `com.dici.prestigepos`, « PrestigePOS », `PosActivity`, icône de
  `src/pos`, version 1.19.0+42 (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.19.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.6.0+56 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.19.0+42.
