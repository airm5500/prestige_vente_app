# PrestigePOS 1.25.0 (versionCode 51)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.12.0+65** (code partagé, fusion de `1a77a7d` ; détail :
`docs/NOTE_VERSION_5.12.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.12.0)

- Menu « Mise à jour Emplacement » de Prestige Mobile : nouveau mode « Par emplacement » (choisir l'emplacement cible,
  scanner ou chercher au clavier les produits, « Valider » : mise à jour un par un par la route existante, erreurs
  gardées pour réessayer, pas de double envoi) à côté du mode existant « Produit → emplacement ».
- Mode existant corrigé : après un produit mis à jour, le champ « Nouvel Emplacement » du produit suivant accepte de
  nouveau la saisie ; le pseudo-emplacement « Tous » n'est plus proposé.
- La borne n'utilise pas ce menu : rien ne change pour elle.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.25.0+51
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.25.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.12.0+65 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.25.0+51.
