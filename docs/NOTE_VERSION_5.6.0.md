# Prestige Mobile V3 5.6.0+56 : retours du pharmacien du 29/11 (QR du mobile money, réserve)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.5.0+55. Aucune nouvelle
permission, aucune bibliothèque ajoutée. Prestige Pointage inchangée (1.2.0+3). Serveur : aucune route nouvelle ;
demande 74 (emplacement de la réserve dans les routes du mobile), l'application fonctionne déjà sans elle.

## 1. Vente avec mobile money : le QR configuré est de nouveau visible

Retour : « on ne voit plus le QR code après avoir sélectionné un mobile money pourtant configuré ».

**Cause.** Depuis l'encaissement sur une page (`804693a`, « Ventes étape 2 », nouvelle version des ventes), le QR
statique du mode n'est plus montré dans une fenêtre après le choix du mode : il est placé SOUS la grille des modes.
Avec les modes d'une officine (8 modes = 4 rangées), sur un Sunmi 360 dp avec les barres d'Android, il tombait sous la
barre « PAIEMENT REÇU — VALIDER » (QR à 483–618 dp, barre à partir de 582 dp sur 360 × 640) : rien ne le signalait, il
fallait penser à faire défiler. De plus, les nouveaux écrans ne lisaient QUE leur propre `GET v1/modereglement/all` :
si cette lecture échouait (ou si un mode du même type sans image précédait celui qui a le QR), aucun QR, alors que les
anciens écrans prenaient la liste lue à la connexion.

**Ce que voit l'utilisateur.** Dès qu'un mode autre qu'Espèces est touché, la page amène son QR à l'écran, entier,
au-dessus du bouton, avec « Faites scanner ce QR au client » et « ORANGE MONEY · 4 125 F ». Pareil pour la part d'un
autre mode du paiement en deux modes, pour la part client Assurance et dans les trois présentations. Agrégateur mobile
money (« Proposer le paiement par QR mobile money ») désactivé ou sans opérateur : le QR configuré s'affiche comme
avant ; disponible : le bouton « Payer par QR / lien … » s'ajoute sous le QR configuré, il ne le remplace jamais.

**Robustesse.** QR lu par type de règlement puis par identifiant du mode, celui qui a une image d'abord ; lecture de la
vente en échec → QR lu à la connexion ; octets signés, base64 ou data URI acceptés, un QR illisible ne fait plus perdre
les autres ; les modes s'affichent après 6 s au plus même si les images tardent (le QR apparaît dès son arrivée) ;
tuiles des modes : plus hautes seulement si le libellé agrandi ne tient pas. Jamais d'image de QR dans les journaux.

## 2. Réserve

**a. Emplacement de la réserve (code géographique).** Panier (Réserve → Rayon et Rayon → Réserve), produits proposés,
traitement, compte rendu et contrôle affichent les emplacements dans l'ordre du mouvement :
« Réserve : R-03 → Rayon : A12 » (Réserve → Rayon), « Rayon : A12 → Réserve : R-03 » (Rayon → Réserve), le lieu
d'où partent les boîtes mis en avant ; champ envoyé mais vide : « Réserve : non renseigné ». Le serveur ne renvoie pas
encore ce champ (`t_famille.str_CODE_GEO_ARTICLE_RESERVE`, V6.9.78) : **demande 74**. Tant qu'elle n'est pas livrée,
l'écran reste celui d'avant (emplacement du rayon seul).

**b. Contrôle des suggestions (comme l'onglet Suggestions du web).** Menu Réserve, section « Contrôle » : « Contrôler
les suggestions traitées ». Liste « À contrôler » / « Contrôlées », filtre « Tous les sens » / sens ; détail en lecture
(quantités déplacées, état des lignes, emplacements) ; « Confirmer le contrôle » → « Vous confirmez que le déplacement
de la suggestion SR-… a bien été réalisé (rayon et réserve vérifiés sur place). », « Observation (facultative) » ;
puis « Contrôle enregistré par X le JJ/MM/AAAA HH:MM. » et « Contrôlée par X le … — observation ». Un contrôle n'est
jamais remplacé. Droits du web : voir les suggestions (P_RESERVE_SUGGESTION) et traiter la réserve
(P_TRAITER_RESERVE ou P_SM_RESERVE) ; refus du serveur affiché tel quel. Routes existantes : `GET
suggestion-reserve/liste?statut=TRAITEE&controle=N|O`, `GET suggestion-reserve/{id}`, `PUT {id}/controler`.

## Tests

`qr_statique` (unitaires), `qr_statique_ecrans`, `qr_statique_integration`, `qr_statique_e2e`, `qr_statique_garde`,
`qr_statique_ergonomie`, `performance/qr_statique_perf`, `reseau/qr_statique_reseau` ; `reserve_560` (unitaires),
`reserve_560_ecrans`, `reserve_560_integration`, `reserve_560_ergonomie`, `performance/reserve_560_perf`,
`reseau/reserve_560_reseau`. Outil hors CI : `outils/captures_560`.
