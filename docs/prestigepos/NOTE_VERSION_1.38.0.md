# PrestigePOS 1.38.0 (versionCode 65)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.25.0+79** (code partagé, fusion de `da91066` ; détail :
`docs/NOTE_VERSION_5.25.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.25.0)

- Règle de la 5.25.0 : **une écriture saisie par un utilisateur ne part jamais sous la session d'un autre
  utilisateur**. Les écritures en attente (quantités « non enregistrées », quantité en cours à la fermeture de l'écran
  du BL, explications d'écart en attente) portent l'identifiant local de leur auteur et ne partent que s'il est
  connecté ; sinon « Saisie par un autre utilisateur : non envoyée ». Explication sans auteur : « Auteur inconnu : non
  envoyée », envoi après « Envoyer sous votre nom ? ».
- `IntercepteurSession` (partagé, branché sur le client de la session et sur `ClientPrestige`) : une requête refusée
  en 401 n'est rejouée après la reconnexion que si l'utilisateur de la nouvelle session est celui de la requête
  d'origine ; sinon la réponse 401 est rendue, sans retour à l'écran de connexion.
- **PrestigePOS** : aucun Pointage BL, aucun contrôle réception ni livraison (écrans jamais ouverts). La reconnexion
  silencieuse ne reconnecte que le même compte (règle d'avant) : une requête refusée en 401 est rejouée comme en
  1.37.0 ; seul change le cas où un AUTRE compte s'est connecté entre l'envoi et le refus (pas de rejeu, refus rendu).
  Aucune route, requête ni corps modifié. Borne, panier, paiement, ticket et
  impression inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change. Identité inchangée : `com.dici.prestigepos`, « PrestigePOS »,
  `PosActivity`, icône de `src/pos`, aucune nouvelle permission, aucune bibliothèque ajoutée, version 1.38.0+65
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.38.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.25.0+79 (REFERENCE_MOBILE =
  `da9106670a3059de2df2c3b77e943159e950922c`).
- `test/prestigepos/pos_version_test.dart` : 1.38.0+65.
- Chiffres : voir le message du commit de fusion.
