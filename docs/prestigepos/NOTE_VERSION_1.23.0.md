# PrestigePOS 1.23.0 (versionCode 49)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.10.0+63** (code partagé, fusion de `9b2b770` ; détail :
`docs/NOTE_VERSION_5.10.0.md`). Les commits de Prestige Pointage 1.5.3+13 (icône, TestFlight) arrivent aussi avec
cette fusion ; ils ne concernent pas l'APK de PrestigePOS.

## Ce qui change (code partagé avec Prestige Mobile V3 5.10.0)

- Pointage BL et contrôle réserve de Prestige Mobile : quantité vendue (« -5 », rouge) et entrée (« +3 », vert) à côté
  de la saisie du stock pointé, seulement si le serveur les donne (demande 81) ; sinon rien ne change.
- Ticket de prévente assurance / carnet de Prestige Mobile : composé par le gabarit local (total de la vente, part
  assurance, part client) tant que le serveur n'annonce pas `ticketPreventeTotal`.
- La borne n'utilise ni le pointage, ni le contrôle réserve, ni la prévente assurance : son ticket de prévente
  (comptant, image du serveur ou gabarit de la borne) ne change pas.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.23.0+49
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.23.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.10.0+63 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.23.0+49.
