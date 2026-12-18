# PrestigePOS 1.28.1 (versionCode 55)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.15.1+69** (code partagé, fusion de `12f9bcd` ; détail :
`docs/NOTE_VERSION_5.15.1.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.15.1)

- Rapports PDF du Pointage BL et du Contrôle de réception : un intertitre (« Écarts (n) », « Conformes (n) », « Non
  contrôlées (n) », « Emplacement : … ») n'est plus jamais laissé seul en bas de page ; il reste avec la ligne de titres
  du tableau et au moins ses 2 premières lignes (1 si le groupe n'en a qu'une), sinon tout le bloc passe à la page
  suivante. Titres répétés et « Page x / y » gardés. Mêmes lignes, même ordre, mêmes totaux, noir et gris seulement.
  Rapport des périmés inchangé.
- **Borne** : non concernée (ni le pointage BL ni ces rapports ne sont dans la borne) ; panier, paiement, ticket et
  impression ne changent pas.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.28.1+55
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.28.1.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.15.1+69 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.28.1+55.
