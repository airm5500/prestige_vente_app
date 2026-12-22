# Prestige Mobile V3 5.18.0+72 : quantités vendue et entrée dans le PDF du pointage BL

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.17.0+71. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle (route de la demande 81, déjà utilisée par
l'écran depuis la 5.10.0). Prestige Pointage reste en 1.5.3+13 (elle n'ouvre ni le pointage BL ni son rapport).

Demande du pharmacien : retrouver dans le **PDF du rapport de pointage BL** les quantités vendue et entrée par ligne,
déjà affichées à l'écran du pointage depuis la 5.10.0 (« -5 » vendu en rouge, « +3 » entré en vert, à côté de la
saisie).

## Ce qui change dans le PDF

`lib/services/pdf_service.dart` (`construireRapportBl` / `generateAndPrintBlReport`) :

- deux colonnes **« Vendu »** et **« Entré »**, placées **après « Écart »** : les colonnes d'avant gardent leur place
  et l'écart se lit à côté de ce qui l'explique (un écart de -5 à côté d'une vente de 5) ;
- **mêmes valeurs et même référence que l'écran** : celles de GET v1/commande/bon/{blId}/mouvements avec le paramètre
  « Comparaison » du terminal, ou celui imposé par le serveur (contrôle centralisé) ;
- rendu **signé, comme à l'écran** : « -5 » (vendu) et « +3 » (entré), en noir, sans couleur ; **cellule vide** quand
  la quantité est nulle ou inconnue ; séparateur des milliers comme les autres nombres (« -1 250 ») ;
- légende sous la synthèse, selon la référence :
  « Vendu / Entré : depuis la création de la ligne (stock théorique) : « -5 » = 5 vendus, « +3 » = 3 entrés ; vide :
  aucun mouvement. » ou « Vendu / Entré : depuis la lecture du stock (stock machine) : … ».

Pourquoi le signe plutôt qu'un nombre simple : c'est ce que le pharmacien voit à l'écran pendant le pointage (même
lecture sur papier) ; le signe distingue sans couleur une vente d'une entrée, et distingue aussi la colonne « Entré »
(mouvements du stock) de la colonne « Entrée » déjà présente (reçu + UG du BL), qui reste un nombre simple. Sur une
ligne, « Écart -5 · Vendu -5 » se lit directement.

## Quand les colonnes apparaissent

- Seulement si le serveur annonce la route (`mouvementsPointageBl: true`), que la **relecture avant l'édition** a
  réussi **et** qu'au moins une ligne imprimée (après filtre) a une quantité vendue ou entrée non nulle.
- Sinon le PDF est **identique à celui de la 5.17.0** (serveur sans la capacité, route devenue absente 404 / 405 / 501,
  aucune ligne avec mouvement).
- Relecture impossible (hors ligne, réseau, réponse illisible, erreur) : l'édition **n'est pas bloquée** ; le PDF est
  celui de la 5.17.0 avec une mention discrète sous la synthèse : « Quantités vendues/entrées indisponibles. ».

## Mouvements à jour avant l'édition

`lib/screens/bl_control/bl_report_screen.dart` : « Imprimer la liste affichée » appelle d'abord
`BlControlProvider.mouvementsPourRapport` (`lib/providers/bl_control_provider.dart`), qui relit les quantités de
**toutes** les lignes du BL (même appel que l'ouverture du pointage, délai de réception de 8 s), met à jour les
indicateurs de l'écran au passage et remet le résultat au PDF. `chargerMouvements` renvoie maintenant `true` / `false`
(lecture réussie ou non) ; son comportement à l'écran est inchangé. Rien n'est journalisé.

## Largeur et mise en page

- Avec les colonnes, les colonnes de nombres sont resserrées (marge intérieure 4 pt au lieu de 5, largeurs ajustées à
  chaque en-tête, aucun en-tête abrégé ni coupé, vérifié par les tests avec la police réelle) : CIP 70 + nombres 260 =
  330 pt, la désignation garde 201 pt en portrait (minimum 200 pt).
- Un rapport **en portrait le reste** (filtre d'un emplacement ; mode groupé sans écart). Un rapport avec la colonne
  **Zone** (mode liste ; partie « Écarts · toutes zones » du mode groupé) était déjà en paysage en 5.17.0 (désignation
  trop étroite en portrait avec Zone) : il reste en paysage, avec Zone, Vendu et Entré.
- Règle de la 5.15.1 inchangée : un intertitre reste avec la ligne de titres et au moins deux lignes (testé de 1 à 80
  lignes, groupé et liste, avec les colonnes) ; mêmes lignes, même ordre.
- Noir et gris seulement (aucune couleur des indicateurs de l'écran).

## Contrôle réserve

Le contrôle réserve affiche aussi ces quantités à l'écran (5.10.0) mais **n'a pas de rapport PDF** : rien à y ajouter.
Les rapports PDF de contrôle de réception et des produits périmés ne sont pas concernés (inchangés).

## Tests

- `test/pdf_mouvements_5180_test.dart` (unitaires) : PDF identique sans capacité / sans mouvement / mouvement hors
  filtre ; mention « indisponibles » ; colonnes après « Écart », valeurs « -n » / « +n », cellules vides ; références
  théorique et machine ; mode groupé avec Zone ; noir et gris ; en-têtes entiers (police réelle) ; portrait gardé ;
  sauts de page de 1 à 80 lignes.
- `test/mouvements_pdf_5180_ecrans_test.dart` (écrans) : relecture de toutes les lignes avant l'édition, même
  référence que l'écran (terminal, serveur), échec ou erreur non bloquants, route absente, serveur sans capacité.
- `test/garde_5180_test.dart` (non-régression) ; gardes de version « puis 5.18.0+72 », `v501_version_gradle`,
  `ios_mobile_testflight_garde`.

Aperçus (données fictives) : sans mouvements, avec mouvements en mode liste, en mode groupé, filtre d'emplacement en
référence machine (portrait), lecture impossible.
