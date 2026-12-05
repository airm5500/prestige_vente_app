# PrestigePOS 1.22.0 (versionCode 48)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.9.0+62** (code partagé, fusion de `0775463` ; détail :
`docs/NOTE_VERSION_5.9.0.md`). Les changements iOS de Prestige Mobile V3 5.8.1 (TestFlight, sans code de `lib/`)
arrivent aussi avec cette fusion ; ils ne concernent pas l'APK de PrestigePOS.

## Ce qui change (code partagé avec Prestige Mobile V3 5.9.0)

- Synchronisations des terminaux (transmission du serveur du 05/12, `lib/horsligne/synchro_officine.dart`) : les
  opérations de la file hors ligne de Prestige Mobile (ventes, stock, pointages RH par badge) gardent l'officine et
  l'heure de saisie ; leurs envois depuis la file portent `X-Officine`, `X-Saisie-Le`, `X-Officine-Nom`, `X-Appareil` ;
  refus 409 `AUTRE_OFFICINE` / `TROP_ANCIENNE` traités ; annonce de la file à la connexion. Serveur sans
  `synchronisation` : rien ne change.
- La borne crée ses préventes **en ligne** (`lib/borne/`), jamais depuis une file : aucun de ces en-têtes n'est envoyé
  par la borne. L'intercepteur ajouté aux clients HTTP (`avecDeploiement`) ne fait rien hors d'un envoi depuis la file.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.22.0+48
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.22.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.9.0+62 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.22.0+48.
