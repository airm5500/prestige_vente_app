# PrestigePOS 1.36.0 (versionCode 63)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.23.0+77** (code partagé, fusion de `9fd8e9f` ; détail :
`docs/NOTE_VERSION_5.23.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.23.0)

- Prestige Mobile, **Pointage BL** (demande 89, contrat définitif du serveur du 23/12) : explications d'écart gardées
  sur le serveur quand il annonce `explicationsEcartsV2` (commentaire, auteur et heure rendus par le serveur, refus
  affichés tels quels, copie du terminal effacée seulement sur 200, reprise des explications d'avant la bascule) ;
  serveur sans V2 : comportement de la 5.22.0.
- Documentation : demande serveur 90 (réservation BL, un même terminal ne se bloque jamais lui-même), sans changement
  de code.
- **PrestigePOS n'a pas le Pointage BL** (borne libre-service et son administration seulement) : aucun de ses écrans
  ne l'ouvre ; les routes des explications n'y sont jamais branchées, donc aucune requête
  `v1/reception/{blId}/explications`, même si le serveur annonce `explicationsEcartsV2`. Borne, panier de la borne,
  paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.36.0+63
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.36.0.apk`.

## Contrôles

- `test/prestigepos/pos_pointage_ecarts_test.dart` : explications serveur (5.23.0) jamais branchées dans PrestigePOS,
  même avec l'annonce `explicationsEcartsV2`.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.23.0+77 (REFERENCE_MOBILE =
  `9fd8e9fd0cf2ceb6383a394daa5409a148435cbd`).
- `test/prestigepos/pos_version_test.dart` : 1.36.0+63.
