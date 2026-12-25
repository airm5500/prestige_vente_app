# Prestige Mobile V3 5.28.0+82 : prix de référence à la caisse, réponse du serveur du 25/12/2026

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.27.0+81. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle, **aucune route ni corps de requête nouveau** :
un POST `…/ligne/{detailId}/parts` de plus après un passage en premier (point 3), et des POST `…/parts` en moins
(points 1 et 2). Prestige Pointage reste en 1.5.3+13. Les paramètres `KEY_PRIX_REF_CAISSE`,
`KEY_PRISE_EN_CHARGE_TOTALE` et `KEY_PRIX_REF_BASE_PAR_TP` gouvernent toujours l'affichage. Le téléphone ne calcule
toujours aucune part.

## Réponse du serveur du 25/12/2026

Le serveur a répondu à nos 7 remarques sur les routes `v1/prix-reference/vente/…` (5.20 / 5.21) :

1. **L'aperçu `POST …/parts` montrait un passage en premier que `…/premier` refuse** (autre assurance déjà en premier) :
   le serveur propose que l'aperçu rende le même refus (400, même motif). **Correction proposée, pas encore livrée.**
2. **L'aperçu ignore `valeur` et `taux`** (il calcule avec les références enregistrées) : voulu ; l'application pose la
   question sans montants tant qu'un prix modifié n'est pas enregistré.
3. **`PUT …/premier` ne renvoie pas `parts`** : le serveur propose de les renvoyer. **Correction proposée, pas encore
   livrée.** En attendant, l'application relit la répartition par `POST …/parts`.
4. **`plafonne` porte sur toute la vente** : confirmé, c'est un indicateur de VENTE (la part de cette assurance sur
   l'ensemble de la vente sera réduite par un plafond), pas un indicateur de ligne.
5. **Réponse 200 sans `net` ni `msgNet`** : voulu quand `tierspayants` est vide ; en cas d'exception du calcul, le
   serveur propose de renvoyer `msgNet`. **Correction proposée, pas encore livrée.** En attendant, l'application
   considère le net en échec quand `tierspayants` a été envoyé.
6. **Pas de contrôle de la vente tenue par un autre poste** : déjà respecté côté application (écriture seulement sur la
   vente ouverte à l'écran).
7. **`referencesTp` rempli sur les lignes au comptant** : déjà respecté côté application (aucune saisie si
   `comptant: true`).

Les corrections serveur 1, 3 et 5 sont **proposées, pas encore livrées** : l'application les reconnaîtra seule le jour
où elles arriveront (400 sur `…/parts` → motif affiché ; `parts` dans `…/premier` → utilisé sans appel de plus ; `msgNet`
→ affiché comme aujourd'hui).

## A. Ce qui change pour l'utilisateur (textes affichés)

| Où | Texte |
| --- | --- |
| Panneau « Prise en charge », taux mis à 100 % alors qu'une AUTRE assurance passe déjà en premier sur la ligne (point 1) | « ASSUREUR A passe déjà en premier sur cette ligne. » (nom de l'organisme tel que rendu par `libelle`). Plus de question ni de bouton « Confirmer » ; rien n'est envoyé, la saisie reste dans les champs. En 5.27 : question « … paiera 100 % … », puis refus du serveur après « Confirmer ». |
| Même panneau, le jour où `POST …/parts` répond 400 (correction 1) | Motif du serveur tel quel, sans montants ; la question est retirée. |
| Question « passe en premier » quand un prix ou un taux de référence vient d'être modifié sans avoir été enregistré (point 2) | « MUTUELLE B paiera 100 % de sa base sur cette ligne, avant les autres assurances (cette vente seulement). Les montants seront affichés une fois le prix enregistré. » (aucun tableau « avant → après ») |
| Après un passage en premier réussi (point 3) | « Répartition enregistrée » dans le panneau et la répartition sous la ligne du panier, avec les montants `avant` rendus par `POST …/parts` (en 5.27 : rien). |
| Répartition (sous la ligne et dans le panneau) quand `plafonne` (point 4) | « 800 demandé, 200 pris en charge · avant son plafond » (en 5.27 : « · plafonné »). Jamais « la ligne est plafonnée ». Les plafonds de taux à 100 % du ticket et du pied de vente (autre sujet) ne changent pas. |
| Saisie enregistrée, réponse sans `net` ni `msgNet`, net relu par le chemin habituel en échec (point 5) | Dans le panneau : « Prise en charge enregistrée, mais le net à payer n'a pas été recalculé. Encaissement impossible tant qu'il n'est pas à jour : touchez « Réessayer ». » ; sous le panier, bandeau « Net à payer non calculé : … » avec « Réessayer » ; ENCAISSER / VALIDER et PRÉVENTE désactivés tant qu'un net valide n'est pas reçu. Net relu avec succès : aucun message. |

## B. Ce qui change dans les appels réseau

| Situation | 5.27.0 | 5.28.0 |
| --- | --- | --- |
| Taux à 100 % (KEY_PRISE_EN_CHARGE_TOTALE = 1), autre assurance déjà en premier sur la ligne relue | aucun POST `…/parts` ; « Confirmer » → `PUT …/premier` → 400 | aucun POST `…/parts`, aucun `PUT` (refus sur le téléphone) |
| Taux à 100 %, prix ou taux d'une assurance de la ligne modifié dans le même enregistrement | aucun POST `…/parts` si le prix de l'assurance choisie avait changé ; POST si seul le taux d'une autre assurance avait changé | aucun POST `…/parts` dès qu'une référence doit d'abord être enregistrée |
| Taux à 100 %, rien d'autre de modifié | POST `…/parts` (aperçu) | inchangé ; 400 → motif affiché |
| « Confirmer » réussi, réponse de `…/premier` sans `parts` | `PUT …/premier` seul | `PUT …/premier` puis **un** `POST …/parts` (même corps, lecture seule) après la relecture des lignes |
| Même chose, `parts` dans la réponse de `…/premier` (correction 3) | — | `PUT …/premier` seul ; `parts` affiché |
| Saisie : 200 sans `net` ni `msgNet` | POST `vente/net/assurance` (déjà) | inchangé ; en plus message et encaissement bloqué si ce POST échoue aussi |
| Vente clôturée, ligne au comptant, fonction inactive, hors ligne | aucun appel | aucun appel (aussi pour `…/parts`) |

Ventes au comptant, à crédit, carnet, borne : non touchées (le blocage ne vit que dans la saisie de prise en charge de la
vente assurance ; une vente assurance sans prix de référence se termine comme avant).

## Tests

- `prix_reference_5280_integration_test` (vrai client HTTP, vraie passerelle `DioVenteGateway`, faux serveur Prestige sur
  un port local, contrôleur réel de la vente assurance, données fictives) : les sept points (§ Réponse du serveur), dont
  les requêtes exactes reçues par le faux serveur et les corps de `…/premier` et `…/parts` (identiques).
- `prix_reference_5280_ecrans_test` (écran réel de la vente assurance, serveur fictif en mémoire) : textes exacts des
  points 1 à 5, boutons (« Confirmer » absent, ENCAISSER désactivé puis réactivé par « Réessayer »).
- `garde_5280_test` (non-régression) : version, note, textes, aucune part calculée, rien dans le journal, `plafonné`
  absent des écrans de la répartition, fonction confinée à la vente assurance.
- Sans la correction : 19 des 34 nouveaux tests échouent (§ Chiffres). Le test du point 6 montre aussi qu'en 5.27 le
  contrôleur pouvait demander l'aperçu `POST …/parts` après la clôture (jamais proposé à l'écran) : garde ajoutée.
- Adaptés (comportement voulu par la réponse du serveur) :
  - `repartition_5210_integration_test` « prix puis « premier » » : la répartition relue par `POST …/parts` est
    maintenant attendue (avant : aucune) ;
  - `repartition_5210_ecrans_test` : « · avant son plafond » au lieu de « · plafonné » (deux tests, dont les quatre
    tailles d'ergonomie, toujours deux lignes au plus) ; après « Confirmer », deux POST `…/parts` (aperçu puis relecture)
    et la répartition sous la ligne ; « autre assurance déjà en premier » : refus local, plus de « Confirmer » ;
  - `prix_reference_5200_integration_test` « 100 % sur une 2ᵉ assurance » : le plan est refusé sur le téléphone ; le
    refus du serveur reste vérifié en envoyant l'étape « premier » telle quelle ;
  - `garde_5210_test` : le POST est dans `apercuPremier` (`partsSiPremier` en reprend la répartition) ; la condition
    « prix inchangé » devient « aucune référence à enregistrer » ;
  - gardes de version (« puis 5.28.0+82 »), `v501_version_gradle`, `ios_mobile_testflight_garde`, `v3_identite`,
    gardes Pointage ;
  - `test/outils/prix_reference_fictif.dart` : deux accesseurs ajoutés (`lignesJson`, `partsDe`) pour le faux serveur
    HTTP, sans changement de comportement.

## Sécurité

Aucun montant, aucune `parts`, aucun nom de patient ni numéro de bon dans les journaux ni dans un cache : la
répartition reste en mémoire le temps de l'écran (comme en 5.21). Le nom affiché au point 1 est celui de l'organisme
(tiers-payant), pas celui d'un patient. Données et assurances fictives dans les tests et les captures.

## Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.27.0+81) 407 fichiers, 4696 tests,
  4665 réussis, 31 sautés, 0 échec (un seuil de performance dépassé sous charge, réussi relancé seul) ; après
  (5.28.0+82) 410 fichiers, 4730 tests, 4699 réussis, 31 sautés, 0 échec (trois seuils de performance dépassés
  pendant que la suite PrestigePOS tournait en même temps, réussis relancés seuls ; « aller au 200e produit par son
  CIP » oscille autour de son seuil de 3 s sur cette machine, 5.27 comprise).
  Nouveaux : 3 fichiers, 34 tests. Sans la correction (API ajoutées en bouchons au comportement de la 5.27), 19 des 34
  échouent ; les 15 qui passent vérifient ce qui ne change pas (net relu avec succès, `msgNet`, vente sans prix de
  référence, ligne au comptant, 100 % sans KEY_PRISE_EN_CHARGE_TOTALE, aperçu quand rien d'autre n'a changé, …).
- `flutter analyze` : 120 remarques avant, 120 après (aucune erreur, aucune nouvelle remarque).
