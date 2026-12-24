# PrestigePOS 1.39.0 (versionCode 66)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.26.0+80** (code partagé, fusion de `a6de77d` ; détail :
`docs/NOTE_VERSION_5.26.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.26.0)

- Prestige Mobile : la puce « Contient » / « Début » est retirée des champs de recherche (champ produit des ventes,
  recherche de l'accueil) ; le mode se choisit seulement dans les Réglages (Apparence › Recherche, interrupteur
  « Recherche : contient »), avec la même préférence qu'avant (`recherche_mode_v1`).
- **PrestigePOS** : vérifié, la borne n'utilise pas la puce. Sa recherche (`lib/borne/`) n'a jamais affiché de puce
  et ses réglages d'administration (`lib/prestigepos/pos_admin.dart`, `pos_reglages.dart`) n'ont pas de choix de
  mode : **rien n'est ajouté ni modifié dans PrestigePOS**. La borne lit toujours la même préférence au démarrage
  (`SearchModePrefs.load()` dans `lib/main_pos.dart`, « contient » par défaut) et ses catégories cherchent toujours
  « contient » : comportement de la 1.38.0. Aucune route, requête ni paramètre modifié. Borne, panier, paiement,
  ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.39.0+66
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.39.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.26.0+80 (REFERENCE_MOBILE =
  `a6de77df2f3d7ed8b80195f80630f8cb8e03388c`).
- `test/prestigepos/pos_version_test.dart` : 1.39.0+66.
- Chiffres : voir le message du commit de fusion.
