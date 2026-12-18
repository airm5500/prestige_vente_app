# PrestigePOS 1.28.0 (versionCode 54)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.15.0+68** (code partagé, fusion de `4023814` ; détail :
`docs/NOTE_VERSION_5.15.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.15.0)

- Rapports PDF du Pointage BL et du Contrôle de réception : lignes **en écart en premier**, en trois parties
  (« Écarts (n) », « Conformes (n) », « Non contrôlées (n) »), ordre de l'écran gardé dans chaque partie ; en mode
  groupé, écarts toutes zones avec la colonne Zone puis le reste groupé par emplacement. Mêmes lignes, mêmes quantités,
  mêmes totaux, noir et gris seulement. Rapport des périmés inchangé.
- Pointage BL : chaque BL s'ouvre en « Tous (Groupés) » (par emplacement) ; un autre choix vaut pour le BL ouvert.
- **Borne** : non concernée (ni le pointage BL ni ces rapports ne sont dans la borne) ; panier, paiement, ticket et
  impression ne changent pas.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.28.0+54
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.28.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.15.0+68 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.28.0+54.
