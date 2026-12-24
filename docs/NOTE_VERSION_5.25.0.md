# Prestige Mobile V3 5.25.0+79 : une écriture saisie par un utilisateur ne part jamais sous la session d'un autre

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.24.0+78. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle, **aucune route, requête ni corps de requête
modifié**. Prestige Pointage reste en 1.5.3+13.

## Ce qui est corrigé

La note de la 5.24.0 (§ B) signalait quatre cas où une écriture de Paul pouvait partir sous la session de Marie
(changement de compte sur un téléphone partagé). Règle appliquée partout : **une écriture saisie par un utilisateur ne
part jamais sous la session d'un autre utilisateur, et rien n'est perdu.**

- Chaque écriture en attente porte l'**identifiant local de son auteur** (`UtilisateurSession.id` au moment de la
  saisie) : quantité « non enregistrée » du pointage BL, explication d'écart en attente, quantité en cours enregistrée
  à la fermeture de l'écran du BL. Cet identifiant reste sur le téléphone (en mémoire pour les quantités, dans le
  coffre chiffré du terminal pour les explications) : il n'est ajouté à aucune requête et n'est jamais journalisé.
- Une écriture en attente ne part (envoi automatique ou « Réessayer ») que si l'utilisateur connecté **au moment de
  l'envoi** est son auteur. La vérification est faite avant l'envoi, puis une seconde fois quand la requête part
  (`UtilisateurSession.sousAuteur` : l'intercepteur de l'en-tête refuse la requête sur le téléphone, sans réseau, si
  l'utilisateur a changé entre-temps). Sinon l'écriture est gardée, non envoyée, et repart quand l'auteur se
  reconnecte.

1. **Quantité en cours à la fermeture de l'écran du BL** : l'écran retient l'utilisateur qui l'a ouvert ; la quantité
   en cours n'est envoyée que s'il est encore connecté. Après la connexion de Marie, un 409 `sessionChangee`, une
   expiration ou une déconnexion déjà terminée, rien n'est envoyé : la quantité reste « non enregistrée » de Paul.
2. **Quantités « non enregistrées »** (bandeau et fenêtre de sortie) : « Réessayer » n'envoie que les quantités de
   l'utilisateur connecté. Celles d'un autre restent (rien n'est effacé) et repartent par « Réessayer » quand leur
   auteur est de nouveau connecté. Même règle pour le contrôle réception et le contrôle des livraisons, qui partagent
   ce mécanisme (`QuantitySync`).
3. **Explications d'écart en attente** (`lib/reception/explications_ecarts.dart`) : à l'ouverture du BL, seules les
   entrées de l'utilisateur connecté sont reprises et envoyées. Les entrées d'un autre utilisateur restent sur le
   terminal. Les **entrées sans auteur** (écrites par la 5.24 ou avant) ne partent plus jamais automatiquement :
   l'utilisateur peut les envoyer à la main après une confirmation explicite ; rien n'est effacé sans action.
4. **`IntercepteurSession`** : une requête refusée en 401 n'est rejouée après la reconnexion **que si l'utilisateur
   de la nouvelle session est celui de la requête d'origine** (comparaison locale). Sinon, pas de rejeu et pas de retour
   à l'écran de connexion (la nouvelle session est valide) : l'appel échoue comme un refus de session et l'appelant
   garde l'écriture selon les règles ci-dessus.

## A. Ce qui change pour l'utilisateur (textes affichés)

| Où | Texte |
| --- | --- |
| Bandeau du pointage BL (et réception, livraisons), quantités d'un autre seulement | « 1 quantité saisie par un autre utilisateur : non envoyée. » / « N quantités saisies par un autre utilisateur : non envoyées. » (sans bouton « Réessayer ») |
| Bandeau, quantités de l'utilisateur connecté et d'un autre | « N quantité(s) non enregistrée(s) sur le serveur. » suivi de « 1 autre saisie par un autre utilisateur : non envoyée. » / « N autres saisies par un autre utilisateur : non envoyées. » ; « Réessayer » n'envoie que les siennes |
| Marque de la ligne (icône « personne barrée », infobulle) | « Saisie par un autre utilisateur : non envoyée » |
| Sous le motif d'une explication d'un autre utilisateur | « Saisie par un autre utilisateur : non envoyée » |
| Sous le motif d'une explication sans auteur | « Auteur inconnu : non envoyée » + bouton « Envoyer… » |
| Fenêtre de « Envoyer… » | Titre « Envoyer sous votre nom ? », texte « Cette explication a été gardée sur ce terminal sans indication de la personne qui l'a saisie. Si vous l'envoyez, le serveur l'enregistrera à votre nom. », boutons « Annuler » / « Envoyer sous mon nom » |

Aucun nom n'est jamais affiché. La fenêtre de sortie (« Quantités non enregistrées ») ne compte plus que les
quantités de l'utilisateur connecté : celles d'un autre ne sont pas perdues en quittant (elles restent gardées par
l'application jusqu'à son arrêt, comme en 5.24).

## B. Ce qui change dans les appels réseau

Requêtes, routes et corps identiques à la 5.24 ; seul change **quand** une requête part (ou ne part pas).

| Situation | 5.24.0 | 5.25.0 |
| --- | --- | --- |
| Quantité en cours à la fermeture de l'écran après un 409 `sessionChangee` | POST `commande/bon/items/checked-quantities` sous la session et avec l'en-tête de Marie | aucun POST ; gardée « non enregistrée » de Paul |
| Même chose après la connexion de Marie, une expiration ou une déconnexion terminée | POST sous la session suivante (ou 401) | aucun POST ; gardée pour Paul |
| Même chose pendant la libération du BL (session de Paul encore ouverte) ou sans changement de compte | POST sous la session de Paul | inchangé |
| « Réessayer » de Marie avec des quantités de Paul | POST des quantités de Paul sous la session de Marie | aucun POST pour celles de Paul ; celles de Marie partent |
| « Réessayer » de Paul revenu | — | POST de ses quantités sous sa session (même corps) |
| Ouverture du BL par Marie, explication en attente de Paul | PUT / DELETE `reception/{bl}/explications/{ligne}` au nom de Marie | aucun ; gardée |
| Ouverture du BL par Paul revenu | — | PUT / DELETE comme en 5.24 (même clé `X-Client-Ref`) |
| Explication en attente sans auteur (5.24 ou avant) | envoyée automatiquement au nom de l'utilisateur connecté | jamais automatiquement ; PUT / DELETE seulement après « Envoyer sous votre nom ? » (même clé) |
| Reprise des explications créées sur le terminal avant le serveur V2 (5.19 à 5.22, sans auteur) | lecture, puis envoi automatique (ou effacement si le serveur a déjà la ligne) | rien d'automatique ; après confirmation : reprise de la 5.23 (le serveur fait foi) |
| Requête refusée en 401, nouvelle session d'un autre utilisateur | rejouée une fois avec la session et l'en-tête de Marie | pas de rejeu ; la réponse 401 est rendue à l'appelant ; pas de retour à la connexion |
| Requête refusée en 401, même utilisateur reconnecté (reconnexion silencieuse ou nouvelle connexion) | rejouée une fois | inchangé |
| Écriture en attente dont l'auteur n'est plus connecté au moment où la requête part | partait | refusée sur le téléphone (aucun octet envoyé) |

## C. Écritures qui passent par l'intercepteur de session

`IntercepteurSession` est branché sur les deux clients de la session : le client Dio de l'application
(`DioClient.session`, utilisé par `ApiService` et par les modules qui prennent `api.dio`) et `ClientPrestige`. La
règle du rejeu s'applique donc, **sans autre changement de comportement**, à toutes leurs écritures :

- ventes (prévente, vente au comptoir, dépôt, assurance, carnet, remise, devis, clôture, suppression, terminer la
  prévente) et billetage / caisse (`ApiService`, `DioVenteGateway`) ;
- pointage BL (quantités, explications, réservation et présence : la libération du BL ne se rejoue jamais, inchangé),
  contrôle réception et contrôle des livraisons (quantités), réception BL (`reception_gateway`), retours fournisseur
  (`retour_gateway`), périmés, ajouts de lot, mise à jour produit (emplacement, EAN) ;
- Réserve, Analyse posologie, Fiche client et ordonnances (`ClientPrestige`) ;
- paiements mobiles, pointage RH par la session, nom de l'appareil, lecture des droits et réglages GS1 ;
- files hors ligne envoyées par le client de la session (ventes hors ligne, **file du stock**) : un 401 sans rejeu y
  est déjà traité comme une interruption (rien n'est marqué refusé, l'opération est renvoyée au prochain envoi). La
  file hors ligne du stock (`lib/horsligne/stock/`) reste non liée au compte (choix déjà fait) : elle n'est pas
  modifiée.

Les clients à jeton (téléphones `v1/mobile/…`, borne de pointage) et les clients Dio propres (sans
`IntercepteurSession`) ne sont pas concernés. `EtatLocalVente` n'est pas modifié.

## D. Points d'attention (constatés, non modifiés)

- Les quantités non enregistrées restent en mémoire (comme en 5.24) : elles sont perdues si l'application est arrêtée.
- Une nouvelle saisie de Marie sur la même ligne remplace la quantité gardée de Paul (règle d'avant : la dernière
  saisie de la ligne décide).
- Pendant la relecture du compte après un 409 `sessionChangee`, l'identifiant de la session est vide un court
  instant : une requête sans en-tête lancée à ce moment et refusée en 401 n'est plus rejouée sous le compte relu.
- À 360 × 640 dp et texte × 1,3, l'écran du BL déborde déjà en 5.24 quand un bandeau de quantités s'affiche (bandeau
  orange : 158 px) ; non corrigé ici.

## E. Tests

- `ecritures_auteur_5250_integration_test` (vrai `AuthProvider`, vrai client de la session, faux serveur HTTP) :
  quantité « non enregistrée » de Paul et « Réessayer » de Marie (rien), puis de Paul (envoyée sous sa session, corps
  inchangé) ; quantité en cours à la fermeture après la connexion de Marie, après un 409 `sessionChangee`, après la
  déconnexion (rien) ; même utilisateur (comme en 5.24) ; explication en attente de Paul (rien sous Marie, envoyée au
  retour de Paul) ; explication sans auteur (rien d'automatique, envoyée après confirmation) ; intercepteur : 401 après
  la connexion de Marie (pas de rejeu), même utilisateur reconnecté (rejeu), suppression de vente (même règle) ;
  utilisateur changé juste avant la requête (refusée sans réseau) ; rien dans le journal.
- `ecritures_auteur_5250_ecrans_test` (écran du BL, 360 × 640) : fermeture après un changement de compte, bandeau et
  marque « autre utilisateur », « Réessayer » de Paul revenu ; même utilisateur ; « Auteur inconnu », « Envoyer… »,
  « Envoyer sous votre nom ? » (Annuler : rien ; confirmation : envoyée), explication d'un autre sans bouton.
- `garde_5250_test`. Sans la correction (vérifications d'auteur et de rejeu retirées), 12 des 15 nouveaux tests
  échouent ; les 3 autres vérifient que rien ne change pour un même utilisateur.
- Adaptés : gardes de version (« puis 5.25.0+79 »), `v501_version_gradle`, `ios_mobile_testflight_garde`,
  `garde_5240_test` (titre et version attendue).

## F. Sécurité

Aucun texte de quantité, commentaire, explication, nom d'utilisateur ni identifiant (compte, appareil) n'est journalisé
(vérifié par les tests, console espionnée, et par `garde_5250_test`). L'identifiant local de l'auteur n'est envoyé dans
aucune requête. Données fictives dans les tests.

## G. Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.24.0+78) 399 fichiers, 4611 tests,
  4580 réussis, 31 sautés, 0 échec ; après (5.25.0+79) 402 fichiers, 4633 tests,
  4602 réussis, 31 sautés, 0 échec. Par catégorie (après) : unitaires 78 / 1142, écrans 87 / 1360, intégration
  49 / 453, bout en bout 44 / 296, non-régression 51 / 322, ergonomie 28 / 778, performance 28 / 100, réseau 37 / 182.
- `flutter analyze` : 120 remarques avant, 120 après (aucune erreur, aucune nouvelle remarque).
