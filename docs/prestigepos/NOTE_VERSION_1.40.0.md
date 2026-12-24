# PrestigePOS 1.40.0 (versionCode 67)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.27.0+81** (code partagé, fusion de `fa899d6` ; détail :
`docs/NOTE_VERSION_5.27.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.27.0)

- Prestige Mobile : les quantités « non enregistrées » du pointage BL, du contrôle réception et du contrôle des
  livraisons sont gardées sur le téléphone avec leur auteur (coffre chiffré des explications d'écart) et restaurées
  après un arrêt de l'application, sans envoi automatique ; confirmation « Remplacer une saisie non envoyée ? » avant
  qu'une saisie remplace celle, non envoyée, d'un autre utilisateur ; bandeau des quantités compact.
- Code commun de la session : après un 409 `sessionChangee`, pendant la relecture du compte, les requêtes attendent
  la fin de la relecture (au plus 10 s) au lieu de partir sans identifiant ; relecture échouée : rien ne part. Rejeu
  après un 401 décidé après la relecture (même compte : rejeu, comme avant).
- **PrestigePOS** : la borne et son administration n'ont ni Pointage BL, ni contrôle réception, ni contrôle des
  livraisons : aucune quantité n'y est gardée, aucune confirmation ne s'y affiche, aucun de ses écrans ne change.
  Au changement de serveur dans l'administration, le coffre des quantités (vide sur la borne) est effacé comme celui
  des explications. Aucune route, requête ni paramètre modifié. Borne, panier, paiement, ticket et impression
  inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.40.0+67
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.40.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.27.0+81 (REFERENCE_MOBILE =
  `fa899d6fa277f0eeeac86a9f63e95461ad612a01`).
- `test/prestigepos/pos_version_test.dart` : 1.40.0+67.
- Chiffres : voir le message du commit de fusion.
