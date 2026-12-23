# PrestigePOS 1.35.0 (versionCode 62)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.22.0+76** (code partagé, fusion de `6102fc7` ; détail :
`docs/NOTE_VERSION_5.22.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.22.0)

- Prestige Mobile, **Pointage BL** (demande 88) : réservation du BL à un seul terminal par le serveur quand il annonce
  `reservationBl` (`POST v1/reception/{blId}/reservation`, `DELETE …/presence?appareil=…`, `appareil` dans le corps
  des quantités pointées, 409 `BL_OCCUPE` → lecture seule) ; serveur ancien : comportement de la 5.21.0.
- Prestige Mobile, **messagerie** (demande 87) : extrait du dernier message et « part à N personnes » quand le serveur
  les envoie ; mode compatible gardé.
- Recherche « contient » (demande 86) : aucun changement d'appel.
- **PrestigePOS n'a ni Pointage BL, ni messagerie, ni caisse** (borne libre-service et son administration seulement) :
  aucun de ses écrans n'ouvre ces fonctions ; la vérification de présence n'y est jamais branchée, donc aucune
  réservation, aucune libération, aucun appareil joint à une écriture, même si le serveur annonce `reservationBl`.
  Borne, panier de la borne, paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.35.0+62
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.35.0.apk`.

## Contrôles

- `test/prestigepos/pos_presence_bl_test.dart` : réservation du BL (5.22.0) jamais ouverte par PrestigePOS, même avec
  l'annonce du serveur.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.22.0+76 (REFERENCE_MOBILE =
  `6102fc79e1d65e09308f7a01e18228445b9f575b`).
- `test/prestigepos/pos_version_test.dart` : 1.35.0+62.
