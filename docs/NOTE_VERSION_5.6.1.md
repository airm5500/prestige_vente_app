# Prestige Mobile V3 5.6.1+57 : demandes 73 et 74 livrées par le serveur

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.6.0+56. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route nouvelle. Prestige Pointage 1.2.1+4 (même message du refus 423,
voir `docs/prestigepointage/NOTE_VERSION_1.2.1.md`). Serveur : branche `integration/recette-2026-10-29`, commit
`936be80`.

## 1. Heure du serveur fausse : message propre aux applications (demande 73)

Le refus HTTP 423 porte désormais, à côté du `msg` écrit pour le poste Windows (« Faites « Mettre à jour »… »), un
champ `msgAppli` :

```json
{"success":false,"horlogeBloquee":true,"msg":"… Faites « Mettre à jour » …","msgAppli":"Opération refusée : l'heure du serveur Prestige est fausse. Demandez à l'administrateur de la remettre à l'heure."}
```

- Partout où le refus est lu (`lib/serveur/horloge_serveur.dart`, `horlogeBloqueeDe` et `messageHorlogeDuCorps`) :
  `msgAppli` affiché s'il est présent et non vide, sinon `msg` comme en 5.5.0 (serveur antérieur, ou champ vide).
- Lecteurs concernés : modules (`ClientPrestige`), ventes et file des ventes hors ligne, clôture, paiement mobile
  money, panier et suppression de l'ancienne interface, réception (lot du BL, retour des manquants), photos des
  produits, stock en file, pointages du terminal, du téléphone (`v1/mobile/connexion`, pointage de la session) et de
  la borne, enrôlement de la borne (`messageRh`), retour fournisseur (`DioRetourGateway`), lecture avancée de
  l'ordonnance.
- Rien d'autre ne change : refus (jamais une panne), opération gardée dans sa file, aucune relance, journal du
  terminal par la catégorie seulement. Lecture avancée : le motif du journal était le message du serveur ; il est
  désormais la catégorie (`motifJournalHorloge`), comme ailleurs.

## 2. Réserve : emplacements livrés (demande 74)

La 5.6.0 lisait déjà ces champs de façon tolérante ; noms et formes vérifiés contre le serveur livré, aucun écart :

- `GET v1/reserve/articles` (liste, REAPPRO, REASSORT_RAYON) : `str_CODE_GEO_ARTICLE_RESERVE` (trim, `""` si vide) ;
- lignes de `GET v1/suggestion-reserve/{id}`, `PUT {id}/ouvrir`, `PUT {id}/traiter`, `PUT {id}/reessayer` :
  `str_CODE_GEO_ARTICLE_RESERVE` et `lg_ZONE_GEO_ID` (libellé de la zone du rayon, `""` si aucune : rien
  d'affiché) ; `GET {id}/compte-rendu` n'est pas lue par l'application ;
- affichage inchangé : présent → « Réserve : R-03 » / « Rayon : A12 » ; réserve `""` → « Réserve : non renseigné » ;
  absent → rien.

## Tests

- `horloge_msg_appli` (unitaires), `horloge_msg_appli_integration` (intégration, faux serveur en vrai HTTP),
  `prestigepointage/horloge_borne_msg_appli` (borne) : `msgAppli` présent, `""` et absent sur chaque écriture déjà
  couverte en 5.5.0 ; journal sans le `msg` ni le `msgAppli`.
- `reserve_561_integration` (les deux familles de routes, formes exactes), `reserve_561_ecrans` (traitement, deux
  sens, 360 dp).
