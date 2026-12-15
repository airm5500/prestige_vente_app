# Prestige Mobile V3 5.10.0+63 : quantités vendue et entrée au pointage, total sur le ticket de prévente assurance

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.9.0+62. Aucune nouvelle
permission, aucune bibliothèque ajoutée. Prestige Pointage reste en 1.5.3+13 (non concernée).

Source : retours du pharmacien du 15/12/2026 :

> « Mobile pointage BL et contrôle réserve : ajoute qté entrée et qté vendue par ligne s'il y en a eu, de façon
> dynamique. Exemple : je traite un produit, je dois saisir le stock du pointage qui est différent du théorique,
> j'aurai à côté -5 en rouge et +3 en vert. - = vente et + = entrée pour aider dans les indications. Et on lui
> applique le paramètre du stock réel ou théorique. »
>
> « Ticket de prévente assurance : on n'a pas le total de la vente, on en a besoin sur le ticket. »

## 1. Pointage BL et contrôle réserve : « -5 » rouge, « +3 » vert

Écrans : **Pointage BL** (`lib/screens/bl_control/bl_detail_screen.dart`, les trois présentations) et **contrôle
d'une suggestion de réserve par pointage** (`lib/reserve/reserve_pointage_screen.dart`). Code commun :
`lib/reception/mouvements_pointage.dart`.

- À côté de la case de saisie du stock pointé : la quantité **vendue** sur le produit (« -5 », rouge) et la quantité
  **entrée** (« +3 », vert), l'une sous l'autre. Rien n'est affiché pour un mouvement nul.
- Mise à jour : à l'ouverture (toutes les lignes) puis pour la ligne **traitée** (quantité enregistrée au pointage BL,
  « Suivant » au contrôle réserve) ; à chaque relecture du pointage réserve.
- **Période** :
  - pointage BL, paramètre « Comparaison » **Théorique** (Stock_Init + reçu + UG) : depuis l'instant où le serveur a
    figé `Stock_Init` (création de la ligne du BL), l'entrée de ce BL exclue ;
  - pointage BL, paramètre **Machine** (stock actuel) : depuis la lecture des lignes par l'application (le stock
    machine est relu avec elles) ;
  - contrôle réserve : depuis la lecture du théorique de la destination (`dt_LECTURE` du serveur), c'est-à-dire
    pendant le comptage. Il n'y a pas de paramètre théorique / machine pour la réserve.
- **Paramètre stock réel / théorique** : lu comme avant (`SettingsProvider.blStockComparisonMode` : réglage du
  terminal, ou paramètre du serveur quand le contrôle des BL est centralisé, demande 75). Il fixe la période envoyée au
  serveur ; le stock de référence, l'écart et la confirmation « Quantité inhabituelle » ne changent pas.
- **Serveur** : aucune route existante ne donne ces quantités depuis un instant précis (routes du serveur à la
  journée, qui compteraient l'entrée du BL lui-même). Demande 81 (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`) :
  `GET v1/commande/bon/{blId}/mouvements` (capacité `mouvementsPointageBl` dans `GET v1/reception/parametres`) et
  `GET v1/suggestion-reserve/{id}/mouvements` (`mouvements` et `dt_LECTURE` dans l'entête du pointage).
- **Tolérance** : sans la capacité (serveur actuel), aucune requête nouvelle et aucun indicateur : écrans de la 5.9.0.
  Route absente (404 / 405 / 501) : plus demandée ; panne, 401, réponse illisible : indicateurs masqués, jamais de
  reconnexion. Hors ligne : rien. Lecture seule, rien n'est journalisé.

## 2. Ticket de prévente assurance : le total de la vente

Le ticket de prévente était dessiné par le serveur (route image `prevente`, depuis la 4.14.0). Sa mise en page
(`ConversionTicket.prevente`) ne garde, pour une vente assurance ou carnet, que la part client (« NET À PAYER ») et la
part de l'organisme : le total de la vente n'y figure pas (même ticket à la caisse web).

Depuis la 5.10.0, le ticket de prévente **assurance / carnet** est composé par le gabarit de l'application (Sunmi 58 et
80 mm, aperçu du mode test), qui imprime **Total Brut** (montant total de la vente), **Part Assurance** et
**PART CLIENT**, avec le bénéficiaire, le matricule, le QR (ou code-barres) de la référence et le vendeur ; mise en page
inchangée (`test/ticket_prevente_reference.json`). Quand le serveur dessinera ce total et l'annoncera
(`ticketPreventeTotal: true` dans `GET v1/app-vente/capacites`, demande 81 point C), l'image du serveur sera reprise
automatiquement. La prévente comptant, les tickets de vente et la borne ne changent pas.

## Tests

Nouveaux : `mouvements_5100` (unitaires : lecture tolérante, paramètre THEORIQUE / MACHINE, paramètre imposé par le
serveur, capacités), `mouvements_5100_integration` (vrais clients HTTP contre un faux serveur : paramètres envoyés,
404 / 500 / 401, réserve), `mouvements_5100_ecrans` (pointage BL et contrôle réserve : -N rouge / +N vert, rien pour
0, capacité ou route absente, ligne traitée relue, 360 × 640, texte × 1 et × 1,3), `ticket_prevente_assurance_5100`
(total sur le ticket, 58 / 80 mm, carnet, Sunmi et aperçu, capacité du serveur, comptant inchangé), `garde_5100`
(non-régression). Adaptés : gardes de version (`v501_version_gradle`, `v3_identite`, `garde_580`, `garde_581`,
`garde_590`, gardes de Prestige Pointage, `ios_mobile_testflight_garde`).
