# PrestigePOS 1.34.0 (versionCode 61)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.21.0+75** (code partagé, fusion de `2940d74` ; détail :
`docs/NOTE_VERSION_5.21.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.21.0)

- Prestige Mobile, **vente assurance** : répartition entre assurances rendue par le serveur après un enregistrement du
  prix de référence (`parts` du PUT `v1/prix-reference/vente/{venteId}/ligne/{detailId}` : par assurance, montant
  demandé, part prise en charge, « plafonné »), sous la ligne du panier et dans le panneau « Prise en charge » ;
  confirmation « passe en premier » avec « avant → après » lu par `POST …/ligne/{detailId}/parts` (lecture seule).
- **PrestigePOS n'a pas de caisse** (borne libre-service et son administration seulement) : aucun de ses écrans n'ouvre
  la vente assurance ; aucune requête `v1/prix-reference`, ni `…/parts`. Borne, panier de la borne, paiement, ticket et
  impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.34.0+61
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.34.0.apk`.

## Contrôles

- `test/prestigepos/pos_prix_reference_test.dart` : répartition entre assurances (5.21.0) jamais ouverte par
  PrestigePOS, code partagé confiné à la vente assurance.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.21.0+75 (REFERENCE_MOBILE =
  `2940d74547e2d4d26f9a6e52854d8b7b0efe4aae`).
- `test/prestigepos/pos_version_test.dart` : 1.34.0+61.
