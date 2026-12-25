# PrestigePOS 1.41.0 (versionCode 68)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.28.0+82** (code partagé, fusion de `cab2ea9` ; détail :
`docs/NOTE_VERSION_5.28.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.28.0)

- Prestige Mobile, **vente assurance**, prix de référence à la caisse (réponse du serveur du 25/12/2026, corrections
  serveur 1, 3 et 5 proposées, pas encore livrées) : plus de question « passe en premier » quand une autre assurance
  passe déjà en premier sur la ligne (« <assurance> passe déjà en premier sur cette ligne. ») ; question sans montants
  tant qu'un prix modifié n'est pas enregistré ; répartition enregistrée relue par `POST …/parts` après un passage en
  premier ; « · avant son plafond » au lieu de « · plafonné » ; encaissement bloqué, avec message et « Réessayer »,
  tant que le net n'est pas revenu après une saisie.
- **PrestigePOS n'a ni caisse ni vente assurance** (borne libre-service et son administration seulement) : aucun de
  ses écrans n'ouvre la vente assurance ni le panneau « Prise en charge » ; aucune requête `v1/prix-reference`, aucune
  lecture des réglages `KEY_PRIX_REF_*`. Borne, panier, paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.41.0+68
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.41.0.apk`.

## Contrôles

- `test/prestigepos/pos_prix_reference_test.dart` (inchangé) : vente assurance, panneau « Prise en charge » et routes
  `v1/prix-reference` jamais ouverts par PrestigePOS.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.28.0+82 (REFERENCE_MOBILE =
  `cab2ea9f450a33f3eb334cea6d4bdadcaf955948`).
- `test/prestigepos/pos_version_test.dart` : 1.41.0+68.
- Chiffres : voir le message du commit de fusion.
