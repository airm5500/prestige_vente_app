# Prestige Mobile V3 5.13.0+66 : recherche « contient », message du serveur à la mise à jour d'emplacement

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.12.0+65. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Sources :

- retour du pharmacien du 18/12/2026 : « menu pointage BL permettre la recherche des BL par "contient" comme ça on
  peut saisir une partie du code ou nom » ;
- ajout du pharmacien, même jour : « ajoute aussi contient dans la recherche de client à la vente à crédit, recherche
  de produit, réception BL, livraison » ;
- suite de la demande serveur 84 (17/12) : afficher le message du serveur quand la mise à jour d'emplacement est
  refusée.

## 1. Mise à jour Emplacement : message du serveur affiché

**Avant.** En mode « Par emplacement », toute réponse en erreur donnait « Refusé par le serveur (HTTP n). » ; en mode
« Produit → emplacement » (et dans Mise à jour EAN, même route), « Échec de la mise à jour de l'emplacement. » (ou
« … EAN. »), même quand le serveur expliquait pourquoi.

**Maintenant.** `POST v1/fichearticle/produit/update-lite-info` : quand le corps de la réponse porte un message, il
est affiché tel quel, pour **tout** code d'erreur (400, 403, 404, 409, 500…) et pour un 200 `success:false`. Ordre de
lecture (`lib/api/message_serveur.dart`) : `msg`, `message`, `errors` (liste ou objet), `error` (texte ou objet) ;
corps JSON (objet ou texte JSON) ou texte brut court (une phrase ; jamais une page HTML). Le texte est nettoyé
(balises, caractères de contrôle) et coupé à 200 caractères. Sans message : le texte d'avant.

- « Par emplacement » : `ApiService.majEmplacementProduit` rend le message, affiché sur la ligne en erreur.
- « Produit → emplacement » et « Mise à jour EAN » : `ApiService.updateLiteInfo` garde son résultat `bool` (ses
  appelants et les tests qui le remplacent ne changent pas) et laisse le message du serveur dans
  `ApiService.messageServeurLiteInfo` (remis à `null` à chaque appel) ; `ProductUpdateProvider.updateEmplacement` et
  `updateEAN` l'affichent, sinon leur texte d'avant.
- Envoi différé (hors ligne, `StockSender._emplacement`) : même lecture du message pour le motif de la ligne refusée.
- **401** (et 403 texte « Veuillez vous connecter » du filtre) : traitement de session existant (reconnexion
  silencieuse), le corps n'est pas lu, texte d'avant.
- **Journal** : jamais le corps ; `journalErreur` n'écrit que le type de l'erreur, le statut et le chemin.

Les messages attendus de la demande 84 : 403 « Vous n'avez pas le droit de modifier l'emplacement des produits. »,
404 « Ce produit n'existe plus. », 400 « Emplacement inconnu. ».

## 2. Recherche « contient »

Règle commune des listes filtrées sur l'appareil (`lib/services/recherche_contient.dart`) : **chaque mot tapé** doit se
trouver **quelque part** dans la ligne, dans n'importe quel ordre, **sans tenir compte de la casse ni des accents**
(« etoile fictif » trouve « GROSSISTE ÉTOILE FICTIF », « creme 50 » trouve « CRÈME … 50ML ») ; `%` et `_` comptent
comme des espaces. Le numéro identique à la saisie (scan) passe en tête, puis ceux qui commencent par elle ; sinon
l'ordre d'origine est gardé. Rien n'est journalisé.

| Écran | Avant | Maintenant | Où |
|---|---|---|---|
| **Pointage BL** (liste des BL) | texte envoyé au serveur : début du n° de BL seulement (`LIKE 'x%'`), jamais le grossiste | partie du n° de BL, du grossiste, du n° de commande ou de la date ; plusieurs mots ; filtre à chaque frappe | application (liste de la période lue en entier) |
| **Réception BL** — commandes et BL | « contient » d'un seul bloc de texte, accents comptés | règle commune (n° de BL, de commande, grossiste) | application (listes lues en entier, 200 au plus par liste, comme avant) |
| **Réception BL** — lignes d'un BL (champ de scan, saisie au clavier) | texte envoyé au serveur : début du CIP, de l'EAN ou du nom | **nom** tapé (au moins une lettre) : partie du nom ou du code ; **codes** (douchette, DataMatrix, CIP / EAN tapé) : comme avant ; partie de code de 1 à 6 chiffres non trouvée : « contient » | application (lignes du BL lues en entier) ; codes : serveur, inchangé |
| **Contrôle Livraison** — commandes | « contient » d'un seul bloc (n° ou grossiste), accents comptés | règle commune (n°, grossiste, date) | application |
| **Contrôle Livraison** — produits d'une commande | « contient » d'un seul bloc (nom ou CIP), accents comptés | règle commune ; scan du CIP inchangé (une seule ligne → saisie rapide) | application |
| **Produits** (ventes : `GET v1/vente/search`, et tous les menus de recherche produit) | réglage « Commence par » par défaut | réglage « **Contient** » par défaut (`%doli%1000`) ; choix enregistré gardé | serveur (joker déjà accepté) |
| **Clients de la vente à crédit** (assurance, carnet : `GET v1/client/all`) | réglage « Commence par » par défaut ; en « Contient », un numéro de téléphone n'était pas cherché | « **Contient** » par défaut ; `mode=contient` envoyé ; un numéro part sans joker | serveur (`mode` déjà lu) |

### Pointage BL : pourquoi sur l'appareil, et la pagination

`GET v1/commande/list-bons` (`CommandeRessource.getListBons` → `OrderServiceImpl.getListBonsPredicats`) ne cherche que
`str_REF_LIVRAISON LIKE 'x%'` (début du n° de BL) ; ni le grossiste, ni le n° de commande. En revanche l'écran demande
déjà **toute la période** (`start=0`, `limit=9999`, statut `is_Closed`) : la liste reçue est complète. L'écran lit donc
la période **sans texte** et la saisie filtre la liste chargée, à chaque frappe, sans réseau : aucune page manquante,
aucune demande au serveur pour cet écran. Entrée (ou la douchette) relit la période, comme le bouton « Rechercher » ;
le scan du n° de BL trouve le BL et le met en tête. Hors ligne : même filtre sur la copie locale. Pour élargir, on
change la période (comme avant : le serveur filtrait aussi par période).

Réponse périmée : `BlControlProvider.fetchBonsLivraison` numérote ses lectures ; la réponse d'une lecture plus
ancienne (accueil et écran lancés en même temps, période changée) n'écrase plus la liste demandée en dernier.

### Produits et clients : réglage « Contient » par défaut

Les listes de produits et de clients sont paginées par le serveur et trop grandes pour être lues en entier : la
recherche reste faite par le serveur, qui sait déjà « contient » :

- produits : `SalesServiceImpl.buildSearchProduitPredicats` cherche `query + '%'` sur le CIP, le code article, le nom,
  l'EAN fabricant et l'EAN 13 ; l'application envoie `%mot1%mot2` (réglage existant « Contient », dès 3 caractères) ;
- clients : `ClientServiceImpl.findClientAssurance` lit `mode=contient` (`util.RechercheClient`, retours du 13/10) :
  matricule, prénom, nom, nom complet, code interne et téléphone (numéro sans séparateurs). L'application envoie
  désormais `mode=contient` en plus du texte ; un numéro (au moins 3 chiffres) part sans joker ni séparateur
  (`parametresRechercheClient`), sinon le serveur ne compare pas le téléphone. Un serveur sans `mode` cherche alors le
  début du numéro, comme avant.

Le réglage (Réglages > Apparence, puce « Début / Contient » de la vente) passe à **« Contient » par défaut** au
démarrage (`SearchModePrefs.load`) ; un appareil où « Commence par » a été choisi le garde. Moins de 3 caractères :
toujours « commence par ». Les codes scannés ne passent jamais par ce réglage (produit exact, inchangé). Le résumé de
la rubrique Apparence ne mentionne la recherche que si elle n'est pas celle par défaut.

Menus de recherche produit concernés (tous par `PagedProductSearch` / `ProductPager` / la recherche des ventes) :
Pré-vente, Pré-vente assurance, Vente carnet, Vente dépôt, Proforma / Devis, Recherche article, Analyse article,
Évaluation vente, Mise à jour EAN, Mise à jour Emplacement (deux modes), Mise à jour péremption, Gestion périmés,
Ajustement stock, recherche globale de l'accueil, borne (déjà « contient »).

Réponse ancienne : la recherche des produits des ventes l'écarte depuis la 5.11.0 ; la recherche du **client**
(assurance et carnet) l'écarte maintenant aussi : la réponse d'une recherche partie avant la dernière frappe n'est
jamais affichée sur la saisie courante.

Limite connue (demande 85.1 et 85.2) : côté serveur, `%mot1%mot2` exige les mots **dans l'ordre tapé**.

## 3. Serveur (branche `integration/recette-2026-10-29`, `98617e36`, lecture seule)

| Usage | Route | Requête lue |
|---|---|---|
| Emplacement / EAN d'un produit | `POST v1/fichearticle/produit/update-lite-info` | `FicheArticleRessource.updateProduit` → 202 `{success, conflits, msg}` ; erreurs selon la demande 84 |
| Pointage BL | `GET v1/commande/list-bons` | `OrderServiceImpl.getListBonsPredicats` : `str_STATUT = statut`, `str_REF_LIVRAISON LIKE 'x%'`, `dt_UPDATED` dans la période ; `limit` respecté |
| Lignes d'un BL | `GET v1/commande/bon/items/{id}` | `OrderServiceImpl.fetchListBonsDetails` : `intCIP`, `intEAN13`, `strDESCRIPTION` `LIKE 'x%'` (texte collé dans la requête JPQL) |
| Commandes (Contrôle Livraison, Réception BL) | `GET v1/commande/list`, `list/passees` | `OrderServiceImpl.buildQuery` : `str_REF_ORDER`, `int_CIP`, `str_NAME` `LIKE 'x%'` (texte collé dans la requête SQL) ; l'application filtre sur l'appareil |
| Produits | `GET v1/vente/search` | `SalesServiceImpl.buildSearchProduitPredicats` : `LIKE query + '%'`, joker accepté |
| Clients assurance / carnet | `GET v1/client/all` | `ClientServiceImpl.findClientAssurance` : `mode=contient` → `%x%` (`util.RechercheClient`) ; 100 clients au plus |

**Demande au serveur : 85** (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`, § « Demande 85 ») : 85.1 et 85.2,
mots dans n'importe quel ordre pour les produits et les clients (même paramètre, P3) ; 85.3, sécurité : passer le
texte de recherche en paramètre lié dans `fetchListBonsDetails` / `getListBonsDetailsCount` et `buildQuery` (P2).
L'application fonctionne sans : elle garde le comportement décrit ci-dessus avec les serveurs actuels. La demande 84
(§ « Côté application ») indique que 5.13.0 affiche le `msg`.

## Tests

Nouveaux :
- `message_serveur_5130` (intégration, serveur HTTP local) : lecture du message (msg, message, errors, error, texte,
  HTML écarté), mode « Par emplacement » (403, 404, 400, 409, 500), mode « Produit → emplacement » et Mise à jour EAN
  (`errorMessage`), 401 ; **échoue sur la 5.12.0** (« Refusé par le serveur (HTTP 403). ») ;
- `recherche_contient_5130` (écrans) : règle commune, Pointage BL (grossiste sans accents, plusieurs mots, partie du
  n°, période lue sans texte, réponse périmée), Contrôle Livraison (commandes, produits), Réception BL (commandes,
  lignes : nom, code scanné, DataMatrix, partie de code) ; **échoue sur la 5.12.0** ;
- `recherche_clients_produits_5130` (intégration, serveur HTTP local) : « Contient » par défaut et choix gardé,
  paramètres de `client/all` (texte, numéro, « commence par ») ; **échoue sur la 5.12.0** ;
- `ventes_assurance_ui` et `ventes_carnet_ui` : réponse ancienne de la recherche client jamais affichée (**échoue sur
  la 5.12.0** pour l'assurance et le carnet) ;
- `garde_5130` (non-régression).

Adaptés : `recherche_mode` (défaut « Contient », résumé de la rubrique Apparence), `emplacement_lot_5120_integration`
(corps 500 sans message : avec un message, il est désormais affiché), faux serveur de `responsive` (joker `%` de tête
compris, comme le serveur), outils e2e (`app_e2e` : les parcours existants, écrits pour « Commence par », gardent ce
choix enregistré ; `parcours_vente` et `analyse_fictive` : `GET v1/vente/search` traite « % » comme un joker, comme
le serveur ; le premier lancement d'un appareil vierge passe, lui, en « Contient »), gardes de version (`v501_version_gradle`, `v3_identite`, `garde_580`, `garde_581`,
`garde_590`, `garde_5100`, `garde_5110`, `garde_5120`, gardes de Prestige Pointage, `ios_mobile_testflight_garde`).
