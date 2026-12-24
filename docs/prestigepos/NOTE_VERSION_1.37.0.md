# PrestigePOS 1.37.0 (versionCode 64)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.24.0+78** (code partagé, fusion de `22042b8` ; détail :
`docs/NOTE_VERSION_5.24.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.24.0)

- Prestige Mobile, **Pointage BL** (demande 90 : le serveur libère la réservation de l'utilisateur connecté) : à la
  déconnexion et à la connexion d'un autre compte, le BL tenu par le terminal est rendu AVANT la fermeture de la
  session (réponse attendue 2,5 s au plus, jamais renvoyée sous la session suivante) ; session déjà expirée ou changée
  (409 `sessionChangee`) : rien n'est envoyé ; l'écran qui se ferme ensuite n'envoie plus rien.
- `AuthProvider` (partagé) : la déconnexion et la connexion passent par cette libération ; une connexion attend une
  déconnexion encore en cours (au plus 4,5 s).
- **PrestigePOS n'a pas le Pointage BL** (borne libre-service et son administration seulement) : aucune garde de BL
  n'y est jamais ouverte, la libération ne trouve rien à rendre : aucun `DELETE v1/reception/{blId}/presence`, aucune
  attente à la déconnexion ; requêtes de connexion et de déconnexion identiques à la 1.36.0. Borne, panier,
  paiement, ticket et impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.37.0+64
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.37.0.apk`.

## Contrôles

- `test/prestigepos/pos_presence_bl_test.dart` : aucune garde de BL dans PrestigePOS, libération avant fermeture de
  session sans rien à rendre ni à attendre.
- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.24.0+78 (REFERENCE_MOBILE =
  `22042b8084249c4d4a185e96620af653d16dce8d`).
- `test/prestigepos/pos_version_test.dart` : 1.37.0+64.
- Chiffres : voir le message du commit de fusion.
