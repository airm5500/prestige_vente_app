# PrestigePOS 1.32.0 (versionCode 59)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.19.0+73** (code partagé, fusion de `b8c9ce0` ; détail :
`docs/NOTE_VERSION_5.19.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.19.0)

- Prestige Mobile, **Pointage BL** : pastilles « Vendu n » (rouge) / « Entré n » (verte) sous la quantité comptée ;
  écarts qui se compensent peut-être (« Peut-être confondu avec B (+1) », section du PDF) ; « Expliquer l'écart »
  (motif, produit confondu, commentaire 120 caractères ; gardé chiffré sur le terminal, ou sur le serveur quand il
  annonce la demande 89) ; bouton « Rapport » dans la barre du haut, visible clavier ouvert.
- **PrestigePOS n'a pas le Pointage BL** (borne libre-service et son administration seulement) : aucun de ses écrans ne
  l'ouvre ; les routes de la demande 89 (`v1/reception/{blId}/explications`) n'y sont jamais branchées
  (`activerExplicationsEcarts()` n'est appelé que par `lib/main.dart`). Au changement de serveur, l'effacement des
  explications du terminal ne trouve rien à effacer. Borne, panier, paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.32.0+59
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.32.0.apk`.

## Contrôles

- `test/prestigepos/pos_pointage_ecarts_test.dart` (nouveau) : pointage BL, explications des écarts et routes de la
  demande 89 jamais ouverts par PrestigePOS.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.19.0+73 (REFERENCE_MOBILE =
  `b8c9ce0a049256776490229091b04e34bf96e7d3`).
- `test/prestigepos/pos_version_test.dart` : 1.32.0+59.
