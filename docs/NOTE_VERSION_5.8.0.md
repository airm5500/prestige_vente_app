# Prestige Mobile V3 5.8.0+60 : contrôle d'une suggestion de réserve par pointage (plan du serveur du 03/12)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.7.1+59. Aucune nouvelle
permission, aucune bibliothèque ajoutée. Avec Prestige Pointage 1.5.0+10 (appareil autorisé et demandes RH, voir
`docs/prestigepointage/NOTE_VERSION_1.5.0.md`), dont une partie du code est partagée (§ 2).

Serveur : notice `NOTICE_SERVEUR_2026-12-03_MOBILE_CONTROLE_SUGGESTION_RESERVE.md` (plan du 03/12, point 2), code sur
`plan/03122026` (lot A `PRES-/plan0312-lot-a-reserve-de99d1` fusionné par `7fb75dc9` ; commits `b8898d03` et
`ecdcbfd1`, migration V8.1.1), **pas encore dans l'intégration**. Code relu (`SuggestionReserveRessource.pointage` /
`controler`, `SuggestionReserveServiceImpl.pointage` / `controler`, `PointageControle`) ; là où il diffère de la
notice, l'application suit le code (§ 3).

## 1. Contrôle par pointage (menu Réserve › « Contrôler les suggestions traitées »)

Jusqu'ici, contrôler une suggestion traitée revenait à confirmer « le déplacement a bien été réalisé » avec une
observation. Le contrôle devient un **pointage produit par produit**. Droits inchangés (voir : `P_RESERVE_SUGGESTION` ;
contrôler : `P_TRAITER_RESERVE` ou `P_SM_RESERVE`) ; la liste des suggestions à contrôler est inchangée.

**À l'ouverture d'une suggestion**, `GET v1/suggestion-reserve/{id}/pointage` est relu (une vente depuis l'ouverture
de la liste change le stock théorique). Suggestion traitée, non contrôlée :

- en-tête : référence, sens en clair (« Réserve → Rayon : regarnir le rayon… »), « **Comptez en rayon** » (ou « en
  réserve » pour « Rayon → Réserve » : la destination des boîtes) ;
- une carte par produit déplacé : nom, CIP, « Sorti : 4 », « Théorique rayon : 9 » en petit gris (information), champ
  **« Réel compté »** grand, clavier numérique, vide au départ, sélectionné quand la carte s'ouvre ; dès la saisie,
  l'écart en couleur : `Écart 0 ✓` vert, `+n` bleu, `−n` rouge (réel − théorique) ;
- « Suivant » du clavier : produit suivant ; **CIP scanné** : la carte du produit s'ouvre (champ « Aller au produit
  (scan ou CIP) » toujours en haut, appareil photo ; la douchette Sunmi qui saisit dans « Réel compté » est reconnue :
  la saisie d'avant est rendue et la carte du produit scanné s'ouvre ; produit hors de la suggestion : message) ;
- **barre du bas toujours visible**, au-dessus du clavier (en-tête réduit à une ligne clavier ouvert) : « Pointés 3 / 5
  · écarts 1 » et le bouton **« Valider (2 à saisir) »** inactif tant qu'un produit n'est pas pointé (saisie
  invalide : « Nombre entier attendu », « Au plus 999 999 ») ;
- **confirmation dans le bouton** : premier appui, il devient rouge « Confirmer : valider le contrôle ? » pendant
  5 s ; second appui : envoi (un seul, bouton bloqué pendant l'envoi). Aucune fenêtre ;
- observation facultative repliée sous « Ajouter une observation » (500 caractères) ;
- quitter sans valider : rien n'est enregistré (rappel en bas de la liste).

`PUT v1/suggestion-reserve/{id}/controler {observation, lignes: [{lg_SUGGESTION_RESERVE_DETAIL_ID, int_STOCK_REEL}]}`
: stocks réels en NOMBRES ; le théorique n'est jamais envoyé (le serveur le relit et le fige à la validation). Succès :
message du serveur affiché tel quel (« Contrôle enregistré : 5 produit(s), 3 conforme(s), 2 en écart (écart total -2,
stock non ajusté). »), puis le rapport est relu. Refus (`{success:false, message}`) affichés tels quels ; la
suggestion est relue (contrôlée entre-temps sur un autre poste : son rapport s'affiche), les saisies restent.

**Rapport** (suggestion contrôlée) : « Contrôlée par … le … », bilan (« 5 produits : 3 conformes, 2 en écart, total
−2 »), observation, rappel **« Le stock n'a pas été ajusté. »**, puis par produit : sorti, théorique (figé), réel,
écart, verdict (Conforme / Écart). Contrôle d'avant le 03/12 (`bl_POINTAGE` faux) : contrôleur, date et observation
seulement (« Contrôle enregistré avant le pointage par produit : pas de rapport détaillé. »).

**Serveur sans la route** (`GET {id}/pointage` 404, page HTML de Payara comprise, Prestige déployé) : l'ancien
contrôle de la 5.6.0 (détail en lecture, « Confirmer le contrôle » avec observation), inchangé. Suggestion traitée
sans produit déplacé (rien à pointer : le serveur refuserait le pointage) : ancien contrôle aussi.

Grosses suggestions : liste construite au fil du défilement (200 produits : ouverture < 3 s en test, une saisie
< 250 ms) ; aller à un produit lointain par son CIP construit sa carte puis l'ouvre.

## 2. Code partagé avec Prestige Pointage 1.5.0 : « Mon pointage » sous la session

Plan du serveur du 03/12, point 21 (`PRES-/plan0312-lot-f-facture-ca-500136`, pas encore fusionnée) : un appareil
doit être **autorisé par l'officine** pour pointer. `lib/rh/mobile_api.dart` ajoute à chaque appel `v1/rh/moi*` les
en-têtes `X-Appareil` (dans Prestige Mobile : l'identifiant du terminal, la même valeur que l'« appareil » déjà envoyé
à `v1/mobile/connexion`, comme le demande la notice) et `X-Appareil-Nom` (marque et modèle, en ASCII) ; nulle part
ailleurs. « Mon pointage » montre le message du serveur tel quel au-dessus des boutons tant que le téléphone n'est pas
autorisé, et le refus du pointage s'affiche tel quel (comme tout refus). Serveur sans l'objet `appareil` : rien ne
change. Sans ces en-têtes, le nouveau serveur refuserait tout pointage de « Mon pointage » (« Appareil non
enregistré »).

## 3. Écarts entre la notice et le code du serveur (l'application suit le code)

- Un `int_STOCK_REEL` envoyé en texte (« 9 ») n'est pas lu : refus « Stock réel non saisi » (et non « non entier ») :
  l'application envoie des nombres.
- Refus non cité par la notice : « Aucun produit deplace : rien a pointer. » (avec `lignes`, sans ligne à pointer) :
  l'application garde alors l'ancien contrôle.
- « Stock reel non entier : … » est écrit sans accent ; le refus d'un réel manquant, négatif ou démesuré porte
  « Produit <CIP> <nom>. » et `lg_SUGGESTION_RESERVE_DETAIL_ID`.
- Message de succès : « (écart total …, stock non ajusté) » seulement s'il y a des écarts ; le total y est écrit avec
  un tiret simple (« -2 »). Le `bilan` de la validation ne porte que `lignes`, `conformes`, `ecarts`, `total_ecart`.
- `GET {id}/pointage` ne vérifie pas le statut : l'application ne propose le pointage que pour une suggestion
  TRAITÉE ; `str_DESTINATION` vaut « rayon » ou « réserve » (accentué).

## Tests

Nouveaux : `reserve_580` (unitaires), `reserve_580_ecrans`, `reserve_580_integration` (vrai HTTP, serveur simulé
d'après le code), `reserve_580_ergonomie`, `performance/reserve_580_perf`, `reseau/reserve_580_reseau`, `garde_580`,
`mobile_pointage_580_e2e` (code partagé) ; outil hors CI `outils/captures_580`. Adaptés : `outils/reserve_560_fictive`
(serveur d'avant le 03/12 : 404, l'ancien contrôle reste vérifié par les tests 5.6.0), gardes de version
(`v501_version_gradle`, `v3_identite`, gardes de Prestige Pointage), `reponse_serveur_1910` (signature du transport).
