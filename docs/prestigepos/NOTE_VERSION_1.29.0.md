# PrestigePOS 1.29.0 (versionCode 56)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.16.0+70** (code partagé, fusion de `646c1bc` ; détail :
`docs/NOTE_VERSION_5.16.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.16.0)

- Prestige Mobile reçoit la **messagerie entre collègues** (lot M1 du cahier
  `docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md`, mode compatible avec le serveur actuel) : liste des
  conversations, fil, nouveau message, pastille des non-lus, bandeau des nouveaux messages.
- **PrestigePOS ne contient que la borne libre-service et son administration** : il n'a pas d'écran de caisse de
  Prestige Mobile. La messagerie n'y est **jamais activée** : `activerMessagerie()` n'est appelé que par
  `lib/main.dart` (Prestige Mobile) ; `lib/main_pos.dart` n'importe aucun fichier de `lib/messagerie/` ; l'emplacement
  « Messages » des écrans partagés reste vide. Aucune requête `v1/messages-internes` n'est faite par PrestigePOS.
- **Borne** : seul changement du code partagé, un compteur des bornes ouvertes (`BorneLauncher.bornesOuvertes`) qui
  suspend la messagerie de Prestige Mobile quand la borne y est ouverte ; panier, paiement, ticket et impression ne
  changent pas.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.29.0+56
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.29.0.apk`.

## Contrôles

- `test/prestigepos/pos_messagerie_test.dart` : aucun fichier de la messagerie dans les imports de PrestigePOS, jamais
  activée, emplacement « Messages » vide dans la borne.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.16.0+70 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.29.0+56.
