# PrestigePOS 1.26.0 (versionCode 52)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.13.0+66** (code partagé, fusion de `aa2a659` ; détail :
`docs/NOTE_VERSION_5.13.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.13.0)

- Recherche « contient » (partie du code ou du nom, sans casse ni accents, plusieurs mots tous présents) dans les
  listes lues en entier : Pointage BL (n° de BL, grossiste, n° de commande, date), Réception BL (commandes, BL, lignes
  d'un BL pour un nom tapé), Contrôle Livraison (commandes, produits d'une commande). Les codes scannés gardent leur
  traitement.
- Réglage de recherche « Contient » par défaut (produits, clients de la vente à crédit) ; un choix « Commence par »
  enregistré sur l'appareil est gardé. `GET v1/client/all` reçoit `mode=contient`.
- Mise à jour Emplacement (deux modes) et Mise à jour EAN : le message du serveur est affiché en cas de refus (demande
  84), sinon le texte d'avant.
- **Borne** : sa recherche tapée suit ce réglage (elle cherchait déjà « contient » pour les catégories). Sur une borne
  où rien n'a été choisi, la recherche tapée passe donc en « Contient » (dès 3 caractères), comme le reste de
  l'application. Panier, paiement, ticket et impression ne changent pas.
- Demande serveur 85 rédigée (mots dans n'importe quel ordre ; texte de recherche en paramètre lié) : PrestigePOS
  fonctionne sans.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, version 1.26.0+52
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.26.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.13.0+66 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.26.0+52.
