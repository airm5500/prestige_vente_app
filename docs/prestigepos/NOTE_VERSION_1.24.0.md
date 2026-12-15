# PrestigePOS 1.24.0 (versionCode 50)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.11.0+64** (code partagé, fusion de `67cf36b` ; détail :
`docs/NOTE_VERSION_5.11.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.11.0)

- Menu Réserve de Prestige Mobile : collecte au terminal d'une suggestion de réappro (après une quantité, la fenêtre
  passe d'elle-même au produit suivant non saisi ; « Passer » ; douchette ; « n / total ») ; bouton « Valider la
  sortie » (Réserve → Rayon) / « Valider l'entrée » (Rayon → Réserve), « Traiter » si le sens est inconnu.
- Recherche produit des ventes de Prestige Mobile (prévente, assurance, carnet) : le nom ou le code complet tapé
  pendant une recherche en cours est de nouveau cherché ; la réponse périmée n'est plus affichée.
- La borne n'utilise ni le menu Réserve ni la barre de recherche des ventes : rien ne change pour elle.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.24.0+50
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.24.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.11.0+64 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.24.0+50.
