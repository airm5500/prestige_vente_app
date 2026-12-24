# Prestige Mobile V3 5.26.0+80 : mode de recherche dans les Réglages, puce « Contient » retirée des champs

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.25.0+79. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle, **aucune route, requête ni paramètre
modifié**. Prestige Pointage reste en 1.5.3+13.

## Ce qui change

Demande de l'utilisateur : sur l'écran Vente, la puce « Contient » (bascule « Contient » / « Début ») placée dans le
champ « Scanner ou rechercher (nom, CIP) » cachait le texte tapé ; le choix doit se faire dans les Réglages.

- **Puce retirée** des champs de recherche où elle était affichée. Le composant (`SearchModeChip`) n'était utilisé
  qu'à deux endroits, tous deux retirés :
  - le champ produit commun des ventes (`lib/ventes/common/vente_product_search.dart`), présent dans la **vente**
    (comptant / prévente), la **vente à crédit** (carnet, étape produits) et la **vente assurance** (étape produits),
    dans les deux présentations (champ blanc sur en-tête bleu, champ clair) ;
  - la **recherche de l'accueil** (`lib/accueil/recherche_globale_screen.dart`).
  Le suffixe du champ de la vente ne contient plus que « Effacer » (celui de l'accueil : « Effacer » et le scan) : le
  texte tapé retrouve toute la largeur (environ 48 à 60 dp de plus à 360 dp).
- **Réglage unique** dans l'écran Réglages existant, rubrique **Apparence › Recherche** (à la place de l'ancien choix
  segmenté « Commence par / Contient », qui réglait déjà la même chose) :

  | Élément | Texte exact |
  | --- | --- |
  | Interrupteur | « Recherche : contient » |
  | Aide | « Activé : trouve les produits, clients et tiers payants dont le nom contient le texte saisi. Désactivé : commence par. » |

  La recherche des réglages trouve toujours la rubrique avec « recherche », « contient » ou « commence par ».

Écrans qui suivent le réglage (inchangés, ils le lisaient déjà) : champ produit des ventes (vente, vente à crédit,
assurance), clients de la vente à crédit (carnet) et de la vente assurance, tiers payants, recherche de l'accueil,
Recherche Article, Évaluation Vente et les autres menus de recherche produit (`PagedProductSearch`), liste des
produits de la vente, copie locale hors ligne.

Les listes filtrées sur l'appareil (Pointage BL, Réception BL, Contrôle Livraison) **n'avaient pas de puce** : elles
cherchent toujours « contient » (règle de la 5.13.0, `lib/services/recherche_contient.dart`) et ne dépendent pas du
réglage ; elles ne sont pas modifiées. C'est pourquoi l'aide parle des produits, clients et tiers payants, et pas des
BL. La recherche de client de la vente comptant (`client-vente-recherche`) et la recherche des ordonnances n'ont jamais
eu de puce ni de mode : inchangées.

## Valeur par défaut et reprise du choix existant

- La puce et les Réglages partageaient **déjà une seule préférence** sur l'appareil : `SharedPreferences`, clé
  `recherche_mode_v1`, valeurs `commencePar` / `contient` (`SearchModePrefs`). Il n'y avait donc pas de préférences
  distinctes par écran à réconcilier.
- L'interrupteur lit et écrit **cette même clé avec les mêmes valeurs** : aucune migration, aucune nouvelle clé. Un
  appareil où « Début » (commence par) avait été choisi avec la puce ou dans les Réglages garde « commence par »
  (interrupteur désactivé) ; un appareil réglé sur « Contient » le garde (activé).
- Appareil sans choix enregistré : **activé** (« contient »), exactement le comportement de la puce au premier
  lancement depuis la 5.13.0 (`SearchModePrefs.parDefaut`, appliqué au démarrage par `SearchModePrefs.load()`).

## Appels réseau

Aucun appel nouveau. Pour une même valeur du réglage, le texte envoyé est identique à la 5.25 : « commence par » →
`query=texte` ; « contient » (dès 3 caractères) → `query=%mot1%mot2` (`GET v1/vente/search`), et pour
`GET v1/client/all` le même `query` avec `mode=contient` (numéro : chiffres seuls). Les codes scannés ou tapés
cherchent toujours le produit exact. Seule différence de comportement : la puce relançait aussitôt la recherche en
cours ; le réglage s'applique à la recherche suivante (le champ de la vente se redessine quand le réglage change).

## PrestigePOS (borne)

La borne n'affiche pas la puce (recherche de la borne : `lib/borne/`, catégories en « contient ») et ses réglages
d'administration n'ont pas de choix de mode : rien à ajouter côté PrestigePOS, qui reçoit cette version par fusion.

## Tests

- `recherche_reglage_5260_test` (écrans) : réglage par défaut (appareil vierge : activé, rien écrit), reprise de la
  préférence existante (`commencePar` → désactivé, `contient` → activé, aucune autre clé, bascule sur la même clé) ;
  chaque écran suit le réglage (champ produit des ventes dans les deux présentations, recherche de l'accueil,
  `PagedProductSearch`, clients du carnet et de l'assurance avec les paramètres de `client/all`, listes BL /
  réception / livraison toujours « contient ») ; puce absente (écrans, code) ; 360 × 640, texte × 1,3 : aucun
  débordement, le texte garde la largeur ; Réglages sans débordement. Données fictives.
- `garde_5260_test` (non-régression).
- Adaptés :
  - `recherche_mode_test` : le test « Apparence : choix « Contient » » touche maintenant l'interrupteur
    « Recherche : contient » (même clé, même valeur enregistrée) ; le groupe « puce de bascule » devient « réglage
    suivi par les écrans (sans puce) » : le mode est changé par le réglage, puis la même saisie est refaite (mêmes
    requêtes attendues qu'avant : `zz 9` puis `%zz%9`, `doli 1000` puis `%doli%1000`) et l'absence de puce est vérifiée ;
  - `non_regression_test` (ANO-02, zone tactile de la puce ≥ 48 dp) : porte désormais sur l'interrupteur des Réglages
    (zone ≥ 48 dp, bascule en touchant le texte, recommandation Android des zones tactiles) ;
  - `responsive_test` (« 360 × 800 : rendu identique », vente / assurance / carnet × 3 présentations) : référence
    `test/responsive_reference_360.json` régénérée ; seules différences : les 9 entrées « Début » (la puce) disparaissent
    et le texte d'aide du champ s'élargit (« Scanner ou rechercher (nom, CIP) » 91,8 → 162,0 dp ; « Rechercher (nom /
    CIP, 3 car. min.) » 39,2 → 109,4 dp), positions inchangées, rien d'autre ne bouge ;
  - gardes de version (« puis 5.26.0+80 »), `v501_version_gradle`, `ios_mobile_testflight_garde`, `garde_5250_test`
    (titre et version attendue).

## Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.25.0+79) 402 fichiers, 4633 tests,
  4602 réussis, 31 sautés, 0 échec ; après (5.26.0+80) 404 fichiers, 4661 tests, 4630 réussis, 31 sautés, 0 échec.
  Par catégorie (après) : unitaires 78 / 1142, écrans 88 / 1383, intégration 49 / 453, bout en bout 44 / 296,
  non-régression 52 / 327, ergonomie 28 / 778, performance 28 / 100, réseau 37 / 182.
- Sans la modification (code de la 5.25.0), 11 des 23 tests de `recherche_reglage_5260_test` échouent ; les 12 autres
  vérifient que la logique des recherches ne change pas.
- `flutter analyze` : 120 remarques avant, 120 après (aucune erreur, aucune nouvelle remarque).
