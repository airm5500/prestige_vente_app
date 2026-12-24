# Prestige Mobile V3 5.24.0+78 : libération du BL sous la bonne session au changement d'utilisateur

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.23.0+77. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle, aucun écran ni texte modifié. Prestige
Pointage reste en 1.5.3+13.

## Demande 90 : réponse du serveur

Le serveur (demande 90, lue dans son code, non reproduite sur un serveur réel) libère, sur
`DELETE v1/reception/{blId}/presence?appareil=…`, la réservation de l'**utilisateur connecté** (compte de la session
qui porte la requête) sur l'appareil indiqué ; avec la demande 90, la réservation d'un appareil passe au nouvel
utilisateur de ce même appareil. Il nous a signalé un défaut de l'application, que nous confirmons :

- jusqu'à la 5.23, au changement d'utilisateur (déconnexion, connexion d'un autre compte par badge / connexion rapide /
  après expiration, 409 `sessionChangee`), les écrans étaient fermés par la navigation (`popUntil`,
  `pushAndRemoveUntil`) et le DELETE partait du `dispose` de l'écran du BL, sans être attendu ;
- ce DELETE pouvait donc partir **après** la fermeture de la session de Paul (il était alors refusé en 401 : la
  réservation de Paul restait jusqu'à 120 s, le BL paraissait occupé), ou pire **sous la session de Marie** (409
  `sessionChangee` : la session est déjà la sienne ; écran fermé après la fin de l'animation) : le serveur retirait
  alors la réservation de **Marie** sur ce BL (environ 20 s sans réservation : un autre terminal pouvait prendre le BL
  et Marie recevait 409 `BL_OCCUPE`).

Correction (validée par le pharmacien le 24/12, message de la session joint à la réponse) :

1. **Avant de fermer ou de remplacer la session** (`AuthProvider.logout`, `AuthProvider.login` d'un compte) : si ce
   terminal détient un BL (réservation accordée, `GardePresenceBl.detenteur`), le DELETE est envoyé **sous la session
   de Paul encore ouverte** (son cookie, son en-tête `X-Prestige-Utilisateur`) et sa réponse est **attendue au plus
   2,5 s** (`delaiLiberationChangementSession`, testé entre 2 et 3 s ; requête annulée au-delà). Le minuteur des
   signaux est arrêté au même moment. Une demande de réservation encore en vol est attendue dans le même délai, puis
   rendue si elle a été accordée.
2. **Sans réponse dans ce délai** (erreur réseau, 5xx, délai dépassé) : la session est fermée quand même et **rien
   n'est renvoyé**, ni sous la session de Paul ni sous la suivante ; la réservation expire seule (120 s).
3. **Session de Paul déjà fermée** : expiration sans reconnexion (`AuthProvider.sessionExpiree`, chemin « après
   expiration »), 409 `sessionChangee` (`AuthProvider.relireSessionChangee`), ou 401 déjà reçu par la garde : **aucun
   DELETE**.
4. **L'écran qui se ferme ensuite n'envoie plus rien** (garde marquée fermée par la session). Garde-fou général :
   aucun DELETE de présence ne part si l'utilisateur de la session au moment de l'envoi n'est pas celui qui a obtenu la
   réservation (comparaison locale de `UtilisateurSession.id` ; l'identifiant n'est ajouté à aucune requête de présence
   et n'est jamais journalisé). Ce garde-fou couvre aussi le retour normal et la réservation accordée après le départ.
5. Une connexion qui suit aussitôt une déconnexion (Marie badge pendant que la déconnexion de Paul attend la réponse du
   DELETE) attend cette déconnexion (au plus 4,5 s : délai de la libération + 2 s) : POST `v1/user/logout` de Paul ne
   croise plus POST `v1/user/auth` de Marie (sinon la déconnexion de Paul pouvait fermer la session toute neuve de
   Marie).

Pour la note de version, merci de nous indiquer la version du serveur qui applique la demande 90.

## A. Ce qui change dans les appels réseau

Avec un serveur qui annonce `reservationBl` (demande 88, avec ou sans la demande 90), terminal détenteur du BL :

| Moment | 5.23.0 | 5.24.0 |
| --- | --- | --- |
| Déconnexion | POST `v1/user/logout` aussitôt ; DELETE …/presence au `dispose` de l'écran, sans attendre (avant ou après le logout, au hasard) | DELETE …/presence d'abord, sous la session de Paul, réponse attendue ≤ 2,5 s ; puis POST `v1/user/logout` |
| Connexion d'un autre compte (badge, connexion rapide) | POST `v1/user/auth` ; DELETE au `dispose`, parfois avec le cookie de Marie | DELETE sous la session de Paul (≤ 2,5 s), puis POST `v1/user/auth` ; plus jamais de DELETE avec le cookie de Marie |
| Déconnexion puis connexion aussitôt | logout, auth et DELETE mêlés | DELETE, puis logout, puis auth |
| Session expirée (sans reconnexion) | DELETE au `dispose` (401) | aucun DELETE |
| 409 `sessionChangee` | DELETE au `dispose`, sous la session de Marie (retirait sa réservation) | aucun DELETE |
| DELETE sans réponse en 2,5 s | — | requête annulée, jamais renvoyée |
| Écran du BL quitté normalement (retour) | DELETE au `dispose` | inchangé (DELETE au `dispose`, même requête) |
| Terminal non détenteur | aucun DELETE | aucun DELETE |

La requête elle-même est inchangée : `DELETE v1/reception/{blId}/presence?appareil=<empreinte>`, sans corps, 401 sans
reconnexion (`cleRejouee`).

**Serveur sans réservation (sans demande 88, donc sans demande 90)** : la règle 5.17 ne fait jamais de DELETE ;
requêtes identiques à la 5.23. Seul l'ordre change : le signal de présence (POST puis GET …/presence) s'arrête au
**début** de la fermeture de session au lieu de la fermeture de l'écran (au plus un signal de moins), et la connexion
qui suit une déconnexion attend la fin de celle-ci (quelques millisecondes en pratique). Aucune requête n'est ajoutée.

## B. Point 5 : écritures d'écran en vol au changement d'utilisateur (vérifié, non modifié)

Constats, signalés sans élargir le périmètre (rien n'est changé pour ces écritures dans cette version) :

1. **Quantité en cours de saisie enregistrée au `dispose`** (`bl_detail_screen.dart`, `_commitField` pendant la
   fermeture) : à la déconnexion d'un terminal qui tient le BL, elle part maintenant pendant l'attente du DELETE, donc
   sous la session de Paul ; sinon (terminal non détenteur, serveur sans réservation), comme en 5.23, elle peut
   arriver après POST `v1/user/logout` et rester « non enregistrée » (401). Après un **409 `sessionChangee`**, l'écran est fermé après l'animation de retour, alors que la session
   du serveur est déjà celle de Marie et que `UtilisateurSession.id` est vidé puis devient celui de Marie : cette
   quantité peut être **écrite au nom de Marie** (l'en-tête de Paul, seul garde-fou du serveur, n'est plus présent).
   Après une **expiration**, elle est refusée (401) et reste « non enregistrée ».
2. **Quantités « non enregistrées »** (`QuantitySync`, fournisseur `BlControlProvider` commun à l'application) : elles
   ne sont pas effacées au changement de compte ; si Marie ouvre ensuite le même BL et touche « Réessayer » (bandeau
   ou fenêtre de sortie), les quantités de Paul partent **sous la session de Marie**.
3. **Explications d'écart en attente** (demande 89, V2) : gardées par serveur + officine, pas par utilisateur, et
   renvoyées automatiquement à l'ouverture suivante du BL (`ExplicationsEcarts.charger` → `envoyerEnAttente`) : une
   explication saisie par Paul et restée en attente est enregistrée **au nom de l'utilisateur connecté** à ce moment
   (auteur affiché = Marie).
4. **Requête rejouée par l'intercepteur de session** (`IntercepteurSession`) : une écriture de Paul partie avant la
   connexion de Marie et refusée en 401 après celle-ci (numéro de session plus ancien) est **rejouée avec la session et
   l'en-tête de Marie** (l'en-tête est recalculé à l'envoi). Fenêtre étroite (réponse 401 arrivée après la connexion
   complète de Marie), mais possible sur un réseau lent.
5. Le DELETE de présence n'est concerné par aucun de ces cas (requête marquée `cleRejouee`, garde-fou d'utilisateur).

## C. Tests

- `liberation_bl_5240_integration_test` (vrai `AuthProvider`, vrai client de la session, faux serveur dont le DELETE
  agit pour le compte du cookie reçu) : Paul tient le BL et Marie se connecte (DELETE avec le cookie et l'en-tête de
  Paul, avant POST `v1/user/auth` de Marie, aucun avec le cookie de Marie, réservation de Marie intacte quand l'écran de
  Paul se ferme) ; déconnexion simple ; déconnexion puis connexion aussitôt (DELETE, logout, auth ; session de Marie
  gardée) ; DELETE lent (4 s) : déconnexion au bout du délai, aucun renvoi ; session expirée et 409
  `sessionChangee` : aucun DELETE ; terminal non détenteur : aucun DELETE ; retour normal : DELETE de la 5.23 ; rien
  dans le journal (ni nom, ni compte, ni appareil). Sans la correction d'`AuthProvider`, 4 de ces 8 tests échouent.
- `liberation_bl_5240_test` (client en mémoire, temps simulé) : délai nommé, signal arrêté, délai respecté, aucun
  renvoi, réservation en vol, 401 reçu, garde-fou d'utilisateur, règle 5.17 sans DELETE.
- `garde_5240_test` ; adaptés : gardes « puis 5.24.0+78 », `v501_version_gradle`, `ios_mobile_testflight_garde`,
  `garde_5170_test` (l'utilisateur de la session est lu par `presence_bl.dart` pour la comparaison locale ; aucun
  identifiant de personne n'est envoyé), faux client `outils/presence_bl_fictive.dart` (`libererSousDelai`).

## D. Sécurité

Rien n'est journalisé (ni nom d'utilisateur, ni identifiant de compte, ni identifiant d'appareil) : vérifié par les
tests (console espionnée) et par `garde_5240_test`. Données fictives dans les tests.

## E. Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.23.0+77) 396 fichiers, 4588 tests,
  4556 réussis, 31 sautés, 1 échec intermittent (`ventes_core_test` « Passerelle panne : échec explicite », panne
  classée « unknown » sous la charge de la suite complète ; réussi seul juste après, référence de la 5.23 : 4557 / 0) ;
  après (5.24.0+78) 399 fichiers, 4611 tests, 4580 réussis, 31 sautés, 0 échec. Par catégorie (après) : unitaires
  78 / 1142, écrans 86 / 1356, intégration 48 / 442, bout en bout 44 / 296, non-régression 50 / 315, ergonomie
  28 / 778, performance 28 / 100, réseau 37 / 182.
- `flutter analyze` : 120 remarques avant, 120 après (aucune erreur, aucune nouvelle remarque).
