# PrestigePOS 1.33.0 (versionCode 60)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.20.0+74** (code partagé, fusion de `3fb40cf` ; détail :
`docs/NOTE_VERSION_5.20.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.20.0)

- Prestige Mobile, **vente assurance** : prix et taux de référence (action « Prise en charge » dans la fenêtre
  « Modifier » d'une ligne, panneau par assurance, « passe en premier » confirmé dans le bouton, petite ligne sous le
  produit ; routes `v1/prix-reference/vente/{venteId}/ligne/{detailId}` et `/premier`, réglages
  `KEY_PRIX_REF_CAISSE`, `KEY_PRISE_EN_CHARGE_TOTALE`, `KEY_PRIX_REF_BASE_PAR_TP`).
- Prestige Mobile, **Pointage BL** : commentaire « Expliquer l'écart » porté à 200 caractères ; demande 89 préparée
  (`appareil` dans le corps du PUT et l'URL du DELETE, 409 `BL_OCCUPE` sans effacement).
- **PrestigePOS n'a ni caisse ni Pointage BL** (borne libre-service et son administration seulement) : aucun de ses
  écrans n'ouvre la vente assurance ni le pointage ; aucune requête `v1/prix-reference`, aucune lecture des réglages
  `KEY_PRIX_REF_*`, aucune requête `v1/reception/{blId}/explications`. Borne, panier, paiement, ticket et impression
  inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.33.0+60
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.33.0.apk`.

## Contrôles

- `test/prestigepos/pos_prix_reference_test.dart` (nouveau) : vente assurance, panneau « Prise en charge » et routes
  `v1/prix-reference` jamais ouverts par PrestigePOS.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.20.0+74 (REFERENCE_MOBILE =
  `3fb40cfc90c1af48c701e5fc477c868fe1c4b82a`).
- `test/prestigepos/pos_version_test.dart` : 1.33.0+60.
