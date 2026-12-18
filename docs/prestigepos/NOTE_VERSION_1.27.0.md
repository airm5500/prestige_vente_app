# PrestigePOS 1.27.0 (versionCode 53)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.14.0+67** (code partagé, fusion de `62e731f` ; détail :
`docs/NOTE_VERSION_5.14.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.14.0)

- Rapports PDF de pointage (Pointage BL, Contrôle de réception, Produits périmés) sobres et lisibles : noir et gris
  seulement (imprimables en noir et blanc), titre et bloc « Informations », bloc de synthèse (lignes, conformes, écarts
  en plus / en moins, totaux), tableau 9 pt à en-tête répété, écarts signés en gras, pied « Page x / y », nom de
  fichier lisible. Présentation seule : mêmes lignes, mêmes quantités, même impression. Style commun
  `lib/services/pdf_style.dart`.
- **Borne** : non concernée (ces rapports ne sont pas dans la borne) ; panier, paiement, ticket et impression ne
  changent pas.
- Comprend aussi la documentation serveur de la branche Mobile (demandes 84 et 86).

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.27.0+53
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.27.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.14.0+67 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.27.0+53.
