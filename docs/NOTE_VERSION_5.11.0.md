# Prestige Mobile V3 5.11.0+64 : collecte au terminal des suggestions de réserve, recherche produit des ventes fiabilisée

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.10.0+63. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : retours du pharmacien du 15/12/2026 :

> « Menu réserve : je souhaite que quand on ouvre une suggestion de réappro réserve/rayon le traitement soit facile et
> ergonomique ; après la 1ère quantité on passe au produit suivant automatiquement. Après avoir créé la suggestion on
> va collecter avec le terminal et on valide le traitement avec le bouton traiter. Remplacer traiter par "valider la
> sortie" si on est en suggestion réserve -> rayon, "valider l'entrée" si on est en suggestion rayon -> réserve. »
>
> « Saisie vente/prévente : certains produits ne figurent pas dans la liste quand on recherche alors qu'ils sont bien
> visibles quand on recherche sur analyse article ou sur la fiche article ou écran de vente de l'application web. »
> Précision : « quand on saisit le nom complet correct ou même le code, il ne s'affiche pas ».

## 1. Réserve : collecte au terminal et « Valider la sortie / l'entrée »

Écran : traitement d'une suggestion (`lib/reserve/reserve_traitement_screen.dart`) ; règles pures et libellés :
`lib/reserve/reserve_regles.dart` (`TextesValidation`, `prochaineACollecter`, `progressionCollecte`) ; fenêtre de
saisie : `lib/reserve/reserve_widgets.dart` (`demanderQuantiteCollecte`).

- **Collecte** : bouton « 0 / 12 » à gauche du bouton de validation (premier produit non saisi), ou toucher la quantité
  d'une ligne. La fenêtre affiche « Produit 3 / 12 », le nom, le CIP, le stock d'où partent les boîtes et son
  emplacement, et un grand champ numérique où la quantité proposée est déjà sélectionnée : **Entrée** (clavier,
  douchette, « Suivant ») la confirme, une frappe la remplace.
- **Produit suivant automatique** : après chaque quantité (enregistrée dans Prestige, aucun stock ne bouge), la
  fenêtre du produit suivant non saisi s'ouvre d'elle-même et la ligne est amenée à l'écran ; à la fin de la liste on
  reprend les produits passés ; quand tout est saisi : « Toutes les quantités sont saisies : appuyez sur « Valider la
  sortie » ». **Passer** laisse un produit pour plus tard, **Arrêter** ferme la fenêtre.
- **Douchette / scan** : un CIP, un EAN 13 ou un DataMatrix scanné dans le champ quantité (7 caractères ou plus : une
  quantité en a 5 au plus) ouvre la fenêtre de CE produit ; code hors de la suggestion : « Ce produit n'est pas dans
  cette suggestion », on reste sur le produit. Bouton scanner (appareil photo) dans l'en-tête.
- **Progression** : « n / total » sur le bouton de collecte (vert quand tout est saisi), badge « Saisie » et bande verte
  sur les lignes saisies. Mémoire de l'écran seulement (rien n'est écrit sur l'appareil).
- **Libellé du bouton** selon le sens envoyé par le serveur (`str_CATEGORIE` de l'entête, vérifié dans
  `SuggestionReserveServiceImpl` : `RESERVE` = réappro réserve = Rayon → Réserve, `RAYON` = réappro rayon = Réserve →
  Rayon) :
  - Réserve → Rayon (`RAYON`) : **« Valider la sortie : 3 ligne(s), 12 boîte(s) »**, confirmation « Valider la
    sortie ? » / « Oui, valider la sortie », compte rendu « Sortie validée » (« … en partie » si des lignes sont
    refusées) ;
  - Rayon → Réserve (`RESERVE`) : **« Valider l'entrée »**, « Valider l'entrée ? », « Oui, valider l'entrée »,
    « Entrée validée » ;
  - catégorie absente ou inconnue : **« Traiter »**, « Déplacer le stock ? », « Oui, déplacer », comme avant (le
    mouvement lui-même suit toujours la lecture du serveur).
- Confirmation : si la collecte est commencée mais incomplète, « N produit(s) non saisi(s) : la quantité proposée sera
  déplacée. ». Verrou, relecture avant validation, refus et compte rendu inchangés. Le panier manuel (création) ne
  change pas.

## 2. Vente / prévente : le produit cherché n'apparaissait pas

**Comparaison des requêtes** (serveur `integration/recette-2026-10-29` du 14/12) :

| Écran | Route | Conditions |
|---|---|---|
| Vente / prévente de l'app | `GET v1/vente/search?query=&start=&limit=50` | `SalesServiceImpl.produits` : statut `enable`, stock de l'emplacement de l'utilisateur, jointure `t_famille_grossiste`, nom / CIP / code article / EAN / EAN fabricant « commence par » |
| Écran de vente du web (`VenteVNO.js`) | `GET v1/vente/search?query=&limit=15&kits=true` | les mêmes (`kits` ajoute seulement les kits en tête) |
| Analyse article et fiche article de l'app | `GET v1/vente/search` (liste), puis `GET v1/info` (détail) | les mêmes pour la liste |

Mêmes route, conditions et session : le serveur rend le produit à l'app comme au web, et l'Analyse article de l'app
le trouve avec la même requête. La différence est dans l'écran de vente de l'application.

**Cause** (`lib/ventes/common/vente_product_search.dart`) : la recherche partait après une pause de frappe d'une
demi-seconde (« DOL », ou les premiers chiffres d'un code). Si le vendeur continuait à taper pendant que le serveur
répondait, le nom complet ou le code complet **n'était jamais cherché** (la recherche suivante était ignorée tant que la
première était en cours). Puis la liste de « DOL » (les 50 premiers produits par ordre alphabétique) s'ouvrait. Le
produit voulu n'y était pas, alors que le champ contenait son nom exact. L'Analyse article, la fiche article
(`PagedProductSearch` : la saisie suivante annule la précédente) et le web (la liste se recharge à chaque frappe)
cherchent toujours la dernière saisie. Exemple fictif : « DOLIPRANE 1000 » tapé avec une pause après « DOL » ; ou le
code « 9199999 » tapé avec une pause après « 919 ».

**Correction** :
- la réponse d'une recherche dont le texte a changé depuis son départ est **écartée** (aucune liste ni fenêtre
  périmée) et la recherche est **relancée sur la saisie actuelle** ; seule la dernière saisie est affichée ;
- champ vidé pendant la recherche : rien ne s'ouvre ; douchette et scan rapide inchangés (file des scans) ;
- le champ de recherche part tel qu'il est tapé : ni correction automatique du clavier, ni apostrophe ou tiret
  typographique que le serveur ne retrouverait pas.

Hors ligne (copie locale), pagination, réglage « Masquer les RV », recherche par code et « Contient » : inchangés.
Aucune requête de plus quand la saisie ne change pas pendant la recherche. Aucune demande au serveur.

## Tests

Nouveaux : `recherche_vente_5110` (écrans : nom puis code complets tapés pendant une recherche lente ; ces tests
échouent sur le code de la 5.10.0 : dernière requête « DOL » ; saisie inchangée, champ vidé, clavier sans correction),
`reserve_collecte_5110` (règles et écrans 360 dp : produit suivant automatique, Passer, reprise, douchette, libellés
selon le sens avec repli « Traiter », confirmation et compte rendu, texte × 1,3), `garde_5110` (non-régression).
Adaptés : `reserve_test` (libellés « Valider la sortie » de la catégorie RAYON, fenêtre du produit suivant), gardes de
version (`v501_version_gradle`, `v3_identite`, `garde_580`, `garde_581`, `garde_590`, `garde_5100`, gardes de
Prestige Pointage, `ios_mobile_testflight_garde`).
