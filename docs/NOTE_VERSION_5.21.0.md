# Prestige Mobile V3 5.21.0+75 : répartition entre assurances (prix de référence)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.20.0+74. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : transmission du serveur du 22/12/2026, § 7 « Parts de chaque assurance sur la ligne : livré le 22/12 au soir »
(note `docs/notices/TRANSMISSION_MOBILE_2026-12-22_prix-de-reference.md`, commit serveur 2a7e7dedb), code relu sur
`integration/recette-2026-10-29` après la fusion 3032e0de8 (`PrixReferenceRessource`, `PartsDeLaLigne`,
`SalesNetComputingServiceImpl.partsDeLaLigne`). Règle d'or tenue : le téléphone **ne calcule aucune part** ; il range
les montants rendus par le serveur dans l'ordre des assurances affichées et les met en forme.

## A. Ce qui change à l'écran (vente assurance, fonction prix de référence active)

- **Rien** pour une vente sans prix de référence, pour une officine dont le serveur ne renvoie pas `parts` (non mise
  à jour), si `parts` est vide, ou si `POST …/parts` est absent / refusé / en échec / hors ligne : panier, panneau et
  confirmation exactement ceux de la 5.20.0 (aperçus au pixel près, voir D).
- **Après un enregistrement** (PUT de saisie qui rend `parts`) :
  - **sous la ligne du panier** (présentations A, B et C), sous la petite ligne de la 5.20.0, pour chaque assurance
    son nom (une ligne) puis « 800 demandé, 200 pris en charge · plafonné » (« plafonné » en orange quand `plafonne`
    est vrai ; deux lignes au plus, un nom long ne coupe jamais les montants) ; petit texte gris ;
  - **dans le panneau** « Prise en charge » (resté ouvert sur l'avertissement de la 5.20.0, ou rouvert plus tard) :
    bloc « Répartition enregistrée », par assurance le nom puis « 800 demandé, 200 pris en charge · plafonné ».
  - La répartition reste affichée tant que rien n'a bougé sur la vente (même vente, aucune autre modification,
    mêmes références relues sur la ligne). Après toute modification (quantité, produit ajouté ou retiré, assurance,
    saisie faite ailleurs, nouvelle vente), elle **disparaît** : elle n'est jamais recalculée sur le téléphone.
  - Après un « passe en premier » (route `…/premier`, qui ne rend pas `parts`) ou une réponse perdue : aucune
    répartition (rien d'inventé, jamais celle d'avant).
- **Confirmation « passe en premier »** (taux mis à 100, KEY_PRISE_EN_CHARGE_TOTALE = 1) : en plus du message de la
  5.20.0, un petit tableau « Part | avant | après » avec une ligne par assurance (« ASSUREUR A | 800 | 0 »,
  « MUTUELLE B | 200 | 1 000 »), montants de `POST …/parts` (`avant`, puis `parts`). Rien n'est envoyé avant
  « Confirmer » ; le délai de 0,7 s avant d'accepter un appui est inchangé ; pendant la lecture (8 s au plus), en cas
  d'échec, de 400, 403, 404 ou hors ligne : confirmation exactement celle de la 5.20.0, sans blocage ni message.
  Une réponse arrivée après « Annuler », une nouvelle saisie ou « Confirmer » est ignorée.
  Le tableau vient en premier dans le bandeau. Clavier ouvert ou grande police : tableau et message limités à 45 % de
  la hauteur visible, ils défilent au-delà ; « Confirmer » reste visible au-dessus du clavier.
- Aperçu **non demandé** (confirmation de la 5.20.0) quand le prix de référence a aussi changé, ou quand une autre
  assurance passe déjà en premier sur la ligne (voir E.1 et E.6).

## B. Réseau

- `PUT v1/prix-reference/vente/{venteId}/ligne/{detailId}` : `parts : [{tiersPayantId, demande, part, plafonne}]` lu
  (lecture tolérante, déjà en place en 5.20.0) ; absent → affichage simple ; `[]` → affichage simple. Aucun appel de
  plus après une saisie.
- `POST v1/prix-reference/vente/{venteId}/ligne/{detailId}/parts` : appelé une seule fois par demande de
  confirmation, corps du § 3.3 (`tiersPayantId`, `valeur`, `taux: 100`, `remiseId: null`, toutes les assurances de la
  vente) ; **lecture seule** côté serveur (vérifié : aucun `merge`, aucune écriture dans `partsDeLaLigne`) et côté
  téléphone (jamais de file d'attente, jamais de renvoi, jamais de confirmation, aucun compteur de modifications
  touché). Réponse `{success, avant, parts}` ; tout le reste → rien.

## C. Données

- La répartition vit **en mémoire** dans le contrôleur de la vente, le temps de l'écran : jamais écrite sur
  l'appareil (ni préférences, ni vente gardée, ni file hors ligne), jamais journalisée. Aucun nom de patient, aucun
  numéro de bon, aucun montant dans les journaux (`toString` neutres).

## D. Captures (deviceScaleFactor 2, polices Roboto) — `apercus_5210/` du dossier de travail

- Vente **sans prix de référence** (assurance A / B / C, fenêtre « Modifier », panier comptant A / B / C, fenêtre
  commune) : `test/outils/captures_5200_test.dart` exécuté sur 5.20.0+74 et 5.21.0+75 → identiques pixel par pixel.
- Serveur **sans `parts`** (fonction active : panier aux valeurs par défaut A / B / C, petite ligne A / B / C, fenêtre
  « Modifier », panneau, saisie, refus, confirmation inactive puis active, « passe en premier », hors ligne, clavier
  ouvert 320 × 568, nom long × 1,3) : `test/outils/captures_5200_pec_test.dart` exécuté sur les deux versions →
  identiques pixel par pixel.
- Nouveaux affichages : `test/outils/captures_5210_test.dart` (panier A / B / C avec répartition, « plafonné »,
  panneau, confirmation « avant → après », clavier ouvert 320 × 568, nom long × 1,3, panier 320 × 568 × 1,3).

## E. Écarts relevés entre la transmission et le serveur (signalés, non contournés)

1. `POST …/parts` **ignore `valeur` et `taux`** du corps : l'aperçu est établi avec le prix de référence déjà
   enregistré. Quand le prix change en même temps que le passage à 100 %, l'aperçu serait faux : l'application ne
   l'appelle pas et garde la confirmation de la 5.20.0. Demande possible au serveur : tenir compte de `valeur`.
2. `POST …/parts` sans `tierspayants` (ou liste vide), ou si le calcul échoue : **200** `{success:true, avant:[],
   parts:[]}` au lieu d'un refus ; le PUT rend de même `parts: []` (jamais absent sur un serveur à jour).
   L'application traite `[]` comme « rien à montrer ».
3. `POST …/parts` répond aussi **403** quand KEY_PRIX_REF_CAISSE vaut 0, **401** sans session, et **400** quand le
   corps manque (pas seulement sans `tiersPayantId`). Tous traités comme « pas d'aperçu ».
4. `parts` est aussi rendu avec `msgNet` (non écrit) : affiché, le net est redemandé par le chemin habituel.
5. `plafonne` porte sur la **vente** entière pour cette assurance (total avant plafond comparé au montant retenu),
   pas sur la ligne : la part de la ligne peut ne pas être réduite. L'application affiche « plafonné » tel quel, sans
   en déduire de montant.
6. L'hypothèse de `POST …/parts` remplace une autre assurance déjà en premier sur la ligne alors que `…/premier`
   refusera (400) : aperçu non demandé dans ce cas, le refus du serveur est affiché comme en 5.20.0.
7. `…/premier` ne rend toujours pas `parts` (déjà signalé en 5.20.0) : pas de répartition après un passage en premier.
8. L'ordre des éléments de `parts` est celui des comptes de la vente, pas celui du calcul : l'application les range
   dans l'ordre des assurances affichées (appariement par `tiersPayantId` = `tpId`).

## F. Tests

Nouveaux : `repartition_5210_test` (mise en forme, lecture de `parts`, aucun calcul), `repartition_5210_integration_test`
(contrôleur, faux serveur : sans `parts`, `parts` vide, plafonné, quantité 3, deux saisies, premier, refus, réponse
perdue, `msgNet`, disparition après modification, aperçu sans écriture), `repartition_5210_ecrans_test` (A / B / C,
panneau, plafonné, confirmation, 0,7 s, aperçu lent, prix changé, autre assurance en premier, hors ligne, 360 × 640,
320 × 568, × 1,3, clavier ouvert, nom long), `reseau/repartition_5210_reseau_test` (vrai HTTP : forme sérialisée par
le serveur, `[]`, absent, POST et corps, 400 / 403 / 404 / 502 / délai / coupure), `garde_5210_test`. Adaptés : gardes
« puis 5.21.0+75 », `v501_version_gradle`, `ios_mobile_testflight_garde`, `prix_reference_5200_ecrans_test` (la
confirmation affiche « 800 → 0 » au lieu de « ASSUREUR A ne paiera plus rien (800 avant) »), faux serveur
`outils/prix_reference_fictif.dart` (ajouts : `plafonne`, `parts` vide, POST en échec ou lent). Outil d'aperçus hors CI :
`test/outils/captures_5210_test.dart`.
