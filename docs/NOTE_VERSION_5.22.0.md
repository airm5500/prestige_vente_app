# Prestige Mobile V3 5.22.0+76 : intégration des demandes serveur 86, 87 et 88

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.21.0+75. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : réponse du serveur du 22/12/2026, `docs/notices/TRANSMISSION_MOBILE_2026-12-22_demandes86-87-88.md`, relue
sur `integration/recette-2026-10-29` (tête 1410420ca ; demandes 86 à 88 fusionnées par 2da87acef ; migration
`V9.0.0__reservation_bl.sql`). Chaque route et chaque champ ont été vérifiés dans le code Java (`ReceptionMobileRessource`,
`ReceptionMobileService`, `ReservationBl`, `CommandeRessource`, `AddCheckedQuantity`, `MessageInterneService`,
`MessagesInternes`, `SalesServiceImpl`, `ClientServiceImpl`, `RechercheClient`, `OrderServiceImpl`), en lecture seule.

**Règle d'or : avec un serveur plus ancien (capacités absentes, routes 404 / 405), l'application se comporte
exactement comme la 5.21.0** : mêmes requêtes, mêmes corps, mêmes écrans (tests et aperçus au pixel près, § E). Les
officines n'ont pas encore ce serveur.

## A. Demande 88 : un BL ouvert en pointage sur un seul terminal

Activée **seulement** si `GET v1/reception/parametres` renvoie `"reservationBl": true` (lecture déjà faite à l'ouverture
de l'écran du BL ; l'écran attend sa fin avant la première vérification, sans requête de plus ; une lecture déjà en
cours est partagée).

- **Ouverture du BL, puis toutes les 20 s** (premier plan) : `POST v1/reception/{blId}/reservation`
  `{"appareil": "…", "detailId": "…"}` (ligne en cours facultative) au lieu de `POST` + `GET …/presence`.
  - 200 : saisie possible ; la réservation est prolongée par chaque signal.
  - 409 `BL_OCCUPE` à l'ouverture : écran de refus de la 5.17 (« Réessayer », « Retour », aucune case), avec le
    **message du serveur tel quel** (« Ce BL est déjà ouvert par X sur l'appareil Y depuis HH:MM. », ou « sur un autre
    appareil » quand l'appareil n'a pas de nom). Le terminal refusé ne signale plus (un refus n'enregistre rien côté
    serveur) ; « Réessayer » redemande.
  - 409 plus tard (signal perdu plus de 120 s et BL pris ailleurs) : fenêtre « BL ouvert sur un autre terminal » puis
    lecture seule, comme la course de la 5.17.
  - 404 `BL_INCONNU`, 400, 5xx, réseau, hors ligne : pointage non bloqué, avis discret « Vérification des autres
    terminaux impossible » (comme la 5.17).
  - Annonce présente mais route absente (404 de route, 405, 501) : règle 5.17 pour ce BL.
- **En quittant l'écran du BL** (Retour, rapport, déconnexion) : `DELETE v1/reception/{blId}/presence?appareil=…`,
  **sans corps** (Payara refuse en 400 tout `DELETE` qui en porte un), seulement si ce terminal a tenu la réservation.
  Un 401 (déconnexion en cours) ne déclenche aucune reconnexion ; en cas d'échec, l'expiration de 120 s du serveur
  prend le relais. Un écran quitté pendant la demande rend aussitôt la réservation accordée.
- **Quantités pointées** : `appareil` (le même que celui de la réservation) ajouté au corps de
  `POST v1/commande/bon/items/checked-quantities`, **seulement avec l'annonce** (sinon l'appel d'avant, corps
  inchangé : un serveur ancien qui refuserait un champ inconnu n'est jamais exposé). 409 `BL_OCCUPE` : rien n'est
  écrit ; la quantité reste « non enregistrée » (« Réessayer » comme pour une coupure), le message du serveur
  s'affiche en rouge, la fenêtre d'avertissement s'ouvre et le BL passe en lecture seule sur ce terminal.
- **Pas de bouton « Reprendre »** (88.5 non retenue par le serveur).
- Pas de `GET …/presence` ni de `v1/appareil/nom` dans ce mode : le 409 porte le détenteur et le nom de son appareil.
- Rien n'est journalisé : ni nom d'utilisateur, ni identifiant d'appareil, ni corps de réponse.

Écran de refus, cas particulier : si le détenteur est **ce même terminal sous un autre compte** (session précédente
arrêtée sans libérer le BL), une ligne explique : « Il s'agit d'une session précédente sur ce terminal : le serveur
libère le BL au plus tard 2 minutes après son dernier signal. Touchez « Réessayer » ensuite. » (voir § D, point 1).

## B. Demande 87 : messagerie

- `extrait` de `GET v1/messages-internes/conversations` (80 premiers points de code du dernier message, envoyé ou
  reçu, « … » si plus long) : affiché sous le nom dans la liste (E1, une ligne) et dans le bandeau « Awa : … » du mode
  compatible — l'application le lisait déjà s'il était présent ; vide ou absent : « 2 messages » comme avant.
- `destinataires` de `GET v1/messages-internes/destinataires` (groupes) : « part à 2 personnes » dans « Nouveau
  message » (E3) ; **0 : « aucun destinataire »** (le serveur refuserait l'envoi) ; absent : « 3 membres » comme avant.
- Le lot S1 n'est pas livré (pas de `version` au profil) : la messagerie reste en **mode compatible** (pas de
  `a-signaler`, conversations interrogées toutes les 15 s au premier plan, fil limité aux 500 derniers, pas de renvoi
  automatique). Le mode complet ne s'activera que si le serveur l'annonce.
- Le texte des messages n'est jamais journalisé.

## C. Demande 86 : recherche « contient »

Aucun changement d'appel : l'application envoie depuis la 5.13.0 `query=%mot%mot` (produits, `GET v1/vente/search`) et
`mode=contient` (clients, `GET v1/client/all` ; un numéro part sans joker ni séparateur). Le serveur cherche
maintenant chaque mot dans n'importe quel ordre (casse et accents ignorés) et passe le texte en paramètre dans
`v1/commande/list`, `…/list/passees` et `v1/commande/bon/items/{id}` (« L'OREAL »). Rien à basculer, aucune capacité.
Le client d'une vente comptant (`GET v1/client/lambda`) reste cherché par son début (l'application n'y envoie pas
`mode=contient`, inchangé).

## D. Écarts relevés entre le contrat, le code du serveur et l'application (signalés, non contournés)

1. **Même terminal, autre utilisateur** : le serveur compte le couple utilisateur + appareil (`ReservationBl.bloquant`) ;
   une réservation (ou un signal de moins de 120 s) laissée par un autre compte sur CE terminal fait refuser la
   réservation (409) pendant 120 s au plus. C'est conforme au contrat, mais contraire à la décision du pharmacien
   appliquée en 5.17 (« la vieille session d'un autre utilisateur sur le même terminal ne bloque pas »), qui reste
   celle du mode sans annonce. L'application ne peut pas libérer la réservation d'un autre couple ; elle l'explique à
   l'écran. Décision à prendre côté serveur (par exemple : même appareil = même détenteur).
2. Le contrat dit la branche « pas encore fusionnée » : elle l'est (2da87acef dans `integration/recette-2026-10-29`).
3. **Limites connues, inchangées par rapport au contrat** : la Réception BL (`reception_provider`) et la file hors
   ligne écrivent les quantités sans `appareil` (comme avant) ; avec la réservation d'un autre utilisateur, le
   serveur répond 409 et la quantité reste « non enregistrée » avec le message du serveur. La saisie des lots
   (`v1/commande/add-lot`) n'est pas contrôlée par le serveur (contrat).
4. Aucun écart de route ni de champ : `reservationBl`, `POST …/reservation` (200 / 409 / 404 `BL_INCONNU` / 400
   `APPAREIL` / 400 `JSON` / 401), `DELETE …/presence?appareil=` (200 toujours), `appareil` de `AddCheckedQuantity`
   (repli sur `X-Appareil` de 64 caractères), `extrait`, `destinataires` sont dans le code comme dans le contrat. Le
   serveur annonce aussi `explicationsEcartsV2` (Demande 89) : **non intégrée** dans cette version (contrat pas
   encore reçu, aucun nom de champ figé) ; l'application lit toujours `explicationsEcarts`, absent.

## E. Non-régression avec un serveur ancien

- Tests : `reservation_bl_5220_test` (garde contre une imitation de `ReservationBl`), `reservation_bl_5220_integration_test`
  (vrai client HTTP : corps, `DELETE` sans corps, 409, 401, et **liste exacte des requêtes** sans l'annonce :
  `GET …/parametres`, `POST …/presence`, `GET …/presence`, aucun `DELETE` ; corps des quantités
  `{"id","checked","checkedQuantity"}` octet pour octet), `reservation_bl_5220_ecrans_test`, `garde_5220_test`.
- Aperçus (deviceScaleFactor 2) avec un serveur ancien, pris sur 5.21.0+75 et sur 5.22.0+76
  (`test/outils/captures_5220_ancien_test.dart`, hors CI) : Pointage BL libre, refus 5.17 (× 1 et × 1,3), course et
  lecture seule, vérification impossible ; messagerie E1, E2, E3 — **identiques au pixel près** (comparaison en § G).

## F. Test E2 de la messagerie indépendant de l'heure (demande du pharmacien)

`messagerie_5160_ecrans_test` (E2) datait ses messages à « maintenant − 30 min » et attendait l'heure seule
(« HH:mm ») : entre 00:00 et ~00:34, le message tombait la veille et s'affichait « jj/mm HH:mm », le test échouait.
L'horloge de la messagerie est maintenant injectable (`horlogeMessagerie`, défaut `DateTime.now`) ; le test la fixe à
14:00 et date ses messages à 13:30, sans rien retirer de ce qu'il vérifie (une attente de plus : « 13:30 »). Preuve :
le test exécuté avec l'horloge du système simulée (libfaketime) à **00:10** et à **23:55** — 5.21.0 : échec à 00:10 ;
5.22.0 : réussi aux deux heures. Les autres tests de `test/` qui datent des données à « maintenant ± … » ont été
relus et la liste de la CI exécutée entière à 00:10 et à 23:55 (§ G).

## G. Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.21.0+75) 388 fichiers, 4502 tests,
  4471 réussis, 31 sautés, 0 échec ; après (5.22.0+76) 392 fichiers, 4545 tests, 4514 réussis, 31 sautés, 0 échec.
  Par catégorie (après) : unitaires 76 / 1114, écrans 85 / 1347, intégration 46 / 424, bout en bout 44 / 296,
  non-régression 48 / 304, ergonomie 28 / 778, performance 28 / 100, réseau 37 / 182.
- `flutter analyze` : 120 remarques avant, 120 après (mêmes remarques, aucune erreur).
- Aperçus avec un serveur ancien : 9 sur 9 identiques au pixel près entre 5.21.0+75 et 5.22.0+76.
- E2 de la messagerie : horloge simulée à 00:10 et à 23:55 (et heure réelle) : réussi ; test de la 5.21.0 avec
  l'horloge de l'appareil simulée à 00:10 : échec (« 23:40 » attendu, « 22/12 23:40 » affiché), réussi à 23:55.
- Autres tests de `test/` qui datent des données à « maintenant ± … » : relus. Aucun autre test de la liste de la CI
  ne dépend de l'heure du jour. Restent seulement sensibles à un passage de minuit **pendant** leur exécution (dates
  au jour près, calculées deux fois) : `reedition_ventes_test` (« Hier »), `presentation_delivery_ean_test` et
  `presentation_pointage_test` (« Aujourd'hui »), `prestigepointage/pointage_141_ergonomie_test` et
  `pointage_employe_141_e2e_test` (aujourd'hui / hier), `horsligne_ventes_test` (rapport de la veille). Hors CI :
  `test/outils/apercus_connexion_test.dart` (outil d'aperçus, données à « maintenant − 2 h » : libellé de la veille
  entre 00:00 et 02:00, sans effet sur la CI).
