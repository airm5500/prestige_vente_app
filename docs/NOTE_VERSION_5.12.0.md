# Prestige Mobile V3 5.12.0+65 : Mise à jour Emplacement par emplacement, champ emplacement corrigé

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.11.0+64. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : demande du pharmacien du 17/12/2026 :

> « nouveau menu mise a jour Emplacement sur mobile. Nouveau mode : Sélectionne un emplacement, et ensuite on scanne
> les produits ou recherche manuellement par le clavier pr l'ajouter. Les produits scannés, à la validation il met à
> jour un à un les emplacements des produits scannés.
> Défaut de l'existant : quand je scanne un produit, que je l'ajoute, le produit suivant je ne peux pas saisir pr
> rechercher l'emplacement »

## 1. Défaut corrigé : le champ « Nouvel Emplacement » du produit suivant refusait la saisie

Écran : `lib/screens/product_update/emplacement_update_screen.dart` (mode « Produit → emplacement », l'existant).

**Cause.** Le champ « Nouvel Emplacement » est un `DropdownMenu` auquel l'écran passe **son** `FocusNode`, gardé d'un
produit à l'autre. Pendant l'envoi, le champ est désactivé (`enabled: false`) ; le `TextField` interne écrit alors
`canRequestFocus = false` sur ce `FocusNode`. Or `DropdownMenu` déduit de `focusNode.canRequestFocus` le mode du champ :
`canRequestFocus: false` et **`readOnly: true`**. Le `FocusNode` n'était jamais réarmé : après le premier produit mis à
jour (ou un échec d'envoi), le champ du produit suivant ne prenait plus le focus et n'acceptait plus aucune frappe ; seule
la flèche de la liste restait utilisable. Le défaut n'apparaît que si l'écran se redessine pendant l'envoi (toujours le
cas sur le réseau), d'où un test qui fait répondre le faux serveur après une image.

**Correction.** Le `FocusNode` est réarmé (`canRequestFocus = true`) à l'ouverture de chaque produit et avant chaque
construction du champ hors envoi (`_rearmerChampEmplacement`). Rien d'autre ne change (confirmation avant remplacement,
pas de double envoi, liste du serveur).

Au passage : le pseudo-emplacement « Tous » (`id = ALL`) que `GET v1/common/rayons` ajoute pour les filtres
(`CommonRessource.loadRayons`) n'est plus proposé ni accepté : envoyé à `update-lite-info`, il aurait **vidé**
l'emplacement du produit (`em.find(TZoneGeographique, "ALL")` rend `null`).

## 2. Nouveau mode « Par emplacement »

Même menu « Mise à jour Emplacement », mêmes droits. En tête d'écran, un choix à deux pastilles :
**« Produit → emplacement »** (l'existant, par défaut) et **« Par emplacement »**. Le dernier mode utilisé est retenu
sur l'appareil. Le choix est masqué pendant la saisie de l'emplacement d'un produit (mode existant) et bloqué pendant
un envoi. La liste en cours n'est pas perdue en changeant de mode.

Fichiers : `lib/screens/product_update/emplacement_lot.dart` (règles, liste, envoi un par un, sans écran),
`lib/screens/product_update/emplacement_lot_view.dart` (écran), `ProductUpdateProvider.majEmplacementLot` et
`ApiService.majEmplacementProduit`.

1. **Emplacement cible** : liste du serveur (même chargement que l'existant, « Réessayer » en cas d'échec), champ de
   recherche au clavier qui a le focus d'emblée (« contient », sans tenir compte des accents ; ceux qui commencent par la
   saisie d'abord). Toucher un emplacement, ou Entrée quand un seul correspond. Bouton « Changer d'emplacement » ensuite.
2. **Produits** : un seul champ, qui garde le focus après chaque ajout (on scanne ou on tape le suivant sans toucher
   l'écran ; Entrée de la douchette ne retire pas le focus) :
   - **douchette** : CIP, EAN 13, DataMatrix GS1 (séparateur GS gardé), même recherche produit que les autres menus
     (`PagedProductSearch` / `ProductLookup.byCode` : produit exact avec ses variantes EAN 13 → CIP7). Le code est mis en
     file et le champ vidé aussitôt : des scans rapides ne perdent aucun produit. Douchette sans touche Entrée : ajouté
     après la courte pause ;
   - **appareil photo** : bouton dans le champ ;
   - **clavier** (lettres et chiffres) : la liste des produits trouvés s'affiche (par pages, « 50 sur 120 ») ; toucher
     un produit l'ajoute ; Entrée sur un seul résultat l'ajoute ;
   - **doublon** : non ajouté, bandeau « Déjà dans la liste : … » ;
   - chaque ligne : nom, CIP, emplacement actuel (« Actuel : … », « Emplacement actuel inconnu », « Déjà dans cet
     emplacement »), bouton « Retirer ». Le dernier ajouté est en tête.
3. **Valider (N)** : confirmation « Mettre N produits dans <emplacement> ? », puis mise à jour **un produit à la fois**
   avec la route existante. Progression « 3 / 10 », statut par ligne (en cours, mis à jour, erreur avec son motif :
   « Refusé par le serveur (HTTP 500). », message du serveur, « Serveur injoignable. Vérifiez la connexion. »). Une
   erreur n'arrête pas les suivants. À la fin, un résumé (« 8 produits mis à jour dans FRIGO. 2 produits en erreur :
   ils restent dans la liste pour réessayer. ») ; les lignes réussies quittent la liste, celles en erreur restent.
   Pas de double envoi : bouton désactivé dès la confirmation et pendant l'envoi ; ajout, retrait, changement
   d'emplacement ou de mode bloqués pendant l'envoi. Quitter l'écran avec une liste non validée demande confirmation.
   Hors ligne : chaque produit est enregistré sur l'appareil (même file que l'existant) et envoyé au retour du serveur.

Affichage : présentations A, B et C ; carte de l'emplacement cible et bandeau défilent avec la liste (rien ne déborde,
même en texte agrandi ou clavier ouvert : en-tête réduit et « Valider » au-dessus du clavier, comme les ventes) ;
vérifié à 360 dp en texte × 1,3, sur Sunmi (360 × 640, texte normal et × 1,3) et sur tablette (800 × 1280).
Aucune donnée n'est journalisée par le nouvel écran (seul le motif technique d'un échec réseau passe par le journal
d'erreurs habituel de `ApiService`, sans identifiant de produit).

## 3. Serveur (branche `integration/recette-2026-10-29`, lecture seule)

| Usage | Route | Contrat vérifié |
|---|---|---|
| Liste des emplacements | `GET v1/common/rayons?query=&page=1&start=0&limit=9999` | `CommonRessource.loadRayons` : `{id, libelle}` des zones géographiques, plus `{"ALL","Tous"}` ajouté pour les filtres (écarté par l'app) |
| Emplacement d'un produit | `POST v1/fichearticle/produit/update-lite-info`, corps `{ "id": lg_FAMILLE_ID, "rayonId": lg_ZONE_GEO_ID }` | `FicheArticleRessource.updateProduit` → `FicheArticleServiceImpl.updateProduitLiteInfo` : `rayonId` non vide → `TZoneGeographique` affectée au produit, modification tracée au nom de l'utilisateur connecté ; réponse **202 Accepted** avec `{success, conflits, msg}` (contrôle des codes géo, sans objet ici : aucun code géo envoyé). Pas de droit propre à cette route ; produit inconnu → erreur 500 |

Aucune route « par lot » n'existe ; la mise à jour un par un est celle demandée. **Aucune demande au serveur.**

## Tests

Nouveaux :
- `emplacement_defaut_5120` (écrans) : le défaut, dans les trois présentations, et après un échec d'envoi ; **échoue sur
  la 5.11.0** (champ en lecture seule, sans focus) ;
- `emplacement_lot_5120` (écrans) : règles (« Tous » écarté, saisie GS, doublon, envoi un par un avec erreur au milieu
  et exception réseau, pas de double envoi), choix du mode et mémorisation, choix de l'emplacement au clavier, ajout par
  douchette (CIP, DataMatrix), appareil photo et clavier avec le focus gardé, doublon, code inconnu, retrait, scans
  rapides en file, validation (confirmation, progression, bouton désactivé, erreur au milieu, résumé, lignes en erreur
  gardées puis réessayées), double toucher, sortie avec liste non validée ; affichage 360 dp × 1,3, Sunmi, Sunmi × 1,3,
  tablette dans les trois présentations ;
- `emplacement_lot_5120_integration` (intégration, serveur HTTP local) : corps `{id, rayonId}`, 202, 500, refus
  métier, serveur coupé, lot avec une erreur au milieu, « Tous » jamais envoyé ;
- `garde_5120` (non-régression).

Adaptés : gardes de version (`v501_version_gradle`, `v3_identite`, `garde_580`, `garde_581`, `garde_590`,
`garde_5100`, `garde_5110`, gardes de Prestige Pointage, `ios_mobile_testflight_garde`).
