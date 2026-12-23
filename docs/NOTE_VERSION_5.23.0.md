# Prestige Mobile V3 5.23.0+77 : explications d'écart du pointage BL gardées sur le serveur (demande 89)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.22.0+76. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : contrat définitif du serveur du 23/12/2026 (`docs/serveur/CONTRAT_SERVEUR_2026-12-23_demande89.md`), relu
sur `integration/recette-2026-10-29` (tête 1410420ca, fusion de `PRES-/demande-89-2212`, migration
`V9.0.3__explication_ecart_bl.sql`) dans le code Java, en lecture seule : `ReceptionMobileRessource`,
`ReceptionMobileService`, `ExplicationEcart`, `controle/ExplicationsBl`, `CommentairesInventaire`,
`MobileClientRefService`, `Droits`.

**Règle d'or : avec un serveur qui n'annonce pas `explicationsEcartsV2` (serveur ancien, ou serveur 5.22 actuel),
l'application se comporte exactement comme la 5.22.0** : aucune requête vers les explications, stockage chiffré sur le
terminal, troncature du commentaire à 200, mêmes écrans et même PDF (tests et aperçus au pixel près, § E).

## A. Bascule

- Le serveur garde les explications **seulement** si `GET v1/reception/parametres` renvoie
  `"explicationsEcartsV2": true` (`ControleBlServeur.explicationsEcarts` / `explicationsEcartsV2`).
- Le nom de départ `explicationsEcarts` **n'active plus rien** (le serveur ne l'annonce pas ; test
  `explications_v2_5230_integration_test`). Les versions 5.19 à 5.22 lisent `explicationsEcarts` : elles ne basculent
  jamais, même sur le nouveau serveur.

## B. Alignement sur le contrat

- `GET v1/reception/{blId}/explications` : `data` liste. `PUT …/{detailId}` (+ `X-Client-Ref`, corps
  `{motif, detailConfonduId?, commentaire, appareil}`) : `data` objet. `DELETE …/{detailId}?appareil=…` (+ clé, sans
  corps) : 200 même sans explication — l'application l'envoie donc pour toute explication affichée, même une entrée
  encore en attente (peut-être reçue par le serveur malgré une réponse perdue).
- **Affichage du texte RENDU par le serveur** (commentaire nettoyé : retours à la ligne, espaces répétées, émojis
  retirés), de l'**auteur** (prénom nom de la session) et de l'**heure** (`le`, heure du serveur) : sous la ligne
  (« Par AGENT · 22/12 21:05 ») et dans le PDF (« Remarques du pointage », colonnes « Par » et « Heure », déjà
  présentes). Sans V2 : affichage de la 5.22 (pas de ligne « Par … » à l'écran).
- **Commentaire** : avec V2, plus de troncature locale ; la saisie reste limitée à 200 (compteur « n/200 ») ; un
  400 `COMMENTAIRE` affiche le `msg` du serveur (« Commentaire trop long : 200 caractères au plus. », « Les émojis et
  symboles spéciaux ne sont pas acceptés dans le commentaire. »). Sans V2 : troncature à 200 comme avant.
- **Refus** (`msg` affiché tel quel) : 401 `SESSION` → traitement de session existant (reconnexion silencieuse et
  requête rejouée une fois par l'intercepteur), puis entrée en attente ; 403 → refus du droit ; 404 `BL_INCONNU` /
  `LIGNE_INCONNUE` → refus ; 400 `MOTIF` / `LIGNE_CONFONDUE` / `COMMENTAIRE` / `JSON` / `CLIENT_REF` → refus ;
  409 `BL_OCCUPE` → refus, rien effacé (message du serveur, ou celui de la 5.20 s'il n'en donne pas) ; 409 `CLIENT_REF`
  → refus, rien effacé (nouvelle issue `cleClient`) ; 500 (`ECHEC` ou sans code) → entrée en attente, renvoyée plus
  tard avec la **même** clé.
- **La copie du terminal n'est effacée que sur un 200.** Une entrée en attente refusée pour de bon au renvoi (400,
  403, 404, 409 `CLIENT_REF`) reste sur le terminal, marquée refusée avec le message du serveur, et n'est plus
  renvoyée automatiquement (la même clé échouerait toujours) : sous la ligne, « Non enregistrée sur le serveur :
  <message> » ; « Modifier l'explication » renvoie avec une clé neuve, « Supprimer » l'efface (DELETE, 200). Elle
  n'est pas imprimée dans le PDF. 409 `BL_OCCUPE` au renvoi : l'entrée reste en attente. Purge des 60 jours inchangée.
- **BL_CLOS** n'est jamais envoyé (absent du code du serveur) : son traitement est gardé tel quel, sans effet ; avec
  V2, aucun effacement global n'est déclenché par autre chose qu'un 409 `BL_CLOS` explicite (le statut CLOS /
  CLOTURE / VALIDE du BL, qui effaçait par prudence, est ignoré avec V2 ; sans V2 : 5.22).
- **Clé `X-Client-Ref`** : « BLE- » + UUID v4 = 40 caractères (le serveur en accepte 64) ; neuve à chaque
  modification ou suppression, la même à chaque renvoi.
- **« Expliquer l'écart » sur un BL entré en stock** : permis avec le droit de modifier le pointage et si le BL n'est
  pas réservé par un autre terminal (règle déjà en place depuis 5.19 / 5.22, vérifiée par un test d'écran sur un BL
  « TERMINE » entièrement pointé ; sans le droit : bouton absent, lecture permise).
- `appareil` : même source que la réservation (`PresencePointageBl.appareil`, identifiant de la 5.17).

## C. Reprise des explications créées sur le terminal avant la bascule (5.19 à 5.22)

À la première ouverture du BL avec V2 : lecture du serveur d'abord, puis, pour chaque explication du terminal :

- **la ligne a déjà une explication sur le serveur → le serveur fait foi** : celle du serveur est gardée et affichée,
  la copie du terminal est effacée. Choix : l'explication du serveur a pu être saisie ailleurs (web, autre terminal)
  et plus récemment ; écraser une saisie d'un autre utilisateur serait pire que perdre une copie locale ancienne, et
  la règle reste la même que celle du serveur (une explication par ligne) ;
- sinon → envoyée par `PUT` avec une **clé neuve par entrée**, gardée sur le terminal pour les renvois (500, réseau :
  même clé, de nouveau comparée au serveur à l'ouverture suivante) ; effacée au 200. L'auteur et l'heure deviennent
  ceux du serveur (utilisateur de la session qui envoie, heure de l'envoi).

Lecture du serveur impossible : rien n'est envoyé, les copies restent et sont affichées comme avant.

## D. Écarts relevés entre le contrat et le code du serveur (signalés, non contournés)

1. **Comptage des 200 caractères** : le serveur compte des points de code après nettoyage ; le compteur de saisie
   (Flutter) compte des caractères visibles. Un texte avec des caractères décomposés (lettre + accent combinant) ou
   des émojis peut tenir dans le compteur et être refusé (400 `COMMENTAIRE`, message affiché) ou rendu plus court
   (émojis retirés). Aucun contournement local : le texte rendu par le serveur est affiché.
2. **`X-Appareil`** : le serveur lit aussi un en-tête `X-Appareil` en repli de `appareil` (corps du PUT, paramètre du
   DELETE) ; non décrit par le contrat ; l'application ne l'envoie pas pour ces routes (corps / paramètre seulement).
3. **Idempotence conditionnelle** : la clé n'est gardée que si la table `mobile_client_ref` existe (migration
   V6.9.132.1) ; sans elle, `X-Client-Ref` est ignoré (pas de rejeu, pas de 409 `CLIENT_REF`). Non dit par le
   contrat ; sans effet sur l'application (un renvoi réécrit la même explication).
4. **Envoi simultané de la même clé** : la seconde requête peut recevoir 500 `ECHEC` (« Création en cours… ») au lieu
   de la réponse de la première ; l'application la garde en attente et la renvoie (même clé), ce qui rend la bonne
   réponse.
5. **Heure `le`** : heure de la base (`NOW()`, `DATE_FORMAT` sans fuseau) ; l'application l'affiche telle quelle
   (heure locale du terminal supposée identique à celle du serveur, comme pour les autres heures du serveur).
6. Ordre des contrôles (conforme au contrat, précisé) : session → droit → clé > 64 → JSON → clé déjà prise (409
   `CLIENT_REF`) → BL / ligne (404) → motif / ligne confondue / commentaire (400) → réservation (409 `BL_OCCUPE`).
7. Aucun écart de route ni de champ : `explicationsEcartsV2` seul annoncé (pas `explicationsEcarts`), formes des
   réponses, codes et messages, DELETE 200 sans explication, `commentaire` "" s'il est vide, auteur / heure ignorés
   s'ils sont envoyés, `detailConfonduId` lu seulement avec `CONFUSION`, aucun `BL_CLOS` ni `pointageClos`.

## D bis. Demandes serveur : demande 90 transmise (documentaire)

Demande 90, validée par le pharmacien le 23/12 (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`, section
« Demande 90 » et ligne `| 90 |` du récapitulatif, P2, Mobile et PrestigePOS) : **réservation d'un BL, un même
terminal ne se bloque jamais lui-même** (détenteur = appareil quand l'`appareil` reçu est celui de la réservation
vivante ; même règle pour les quantités pointées et les explications d'écart ; sans appareil comparable : règle
actuelle). Elle répond à l'écart n° 1 relevé en 5.22.0 (§ D de sa note). **L'application n'a rien à changer** : elle
envoie déjà le même `appareil` (corps, `?appareil=`) pour la réservation, les quantités pointées et les explications,
et affiche le message du serveur ; aucune capacité nouvelle n'est attendue. Aucun changement de code dans cette version
pour la demande 90.

## E. Non-régression avec un serveur sans V2

- Tests : `explications_v2_5230_integration_test` (vrai client HTTP : `explicationsEcarts` seul → aucune requête ;
  paramètres sans V2 puis route des paramètres absente → aucune requête d'explication, troncature à 200, suppression
  locale), `explications_v2_5230_test` (chemin du terminal inchangé, effacement par le statut sans V2),
  `garde_5230_test` ; les tests 5.19 / 5.20 / 5.22 du terminal passent sans changement. Tests adaptés (changements
  voulus du chemin serveur) : `explications_89_5200_test` (409 `BL_OCCUPE` : `msg` du serveur tel quel),
  `explications_ecarts_5190_integration_test` (capacité `explicationsEcartsV2`), `garde_5190_test`,
  `garde_5220_test` (« 89 non intégrée » → la réservation reste indépendante de la demande 89).
- Aperçus (deviceScaleFactor 2) avec un serveur sans V2, pris sur 5.22.0+76 et sur 5.23.0+77
  (`test/outils/captures_5230_ancien_test.dart`, hors CI, API de la 5.22 seulement) : lignes en écart, fenêtre
  « Expliquer l'écart », motif sous la ligne (× 1 et × 1,3), modification, et PDF du rapport rastérisé —
  **identiques au pixel près**. Aperçus des nouveaux affichages : `test/outils/captures_5230_test.dart` (auteur et
  heure × 1 et × 1,3, refus 400 `COMMENTAIRE` et 409 `BL_OCCUPE`, en attente, refusée au renvoi, PDF).

## F. Sécurité

Le commentaire, le nom de l'auteur, le message de refus et l'identifiant d'appareil ne sont jamais journalisés (ni
`debugPrint`, ni journal du terminal, ni `toString`) ; vérifié par les tests (journal et console espionnés) et par
`garde_5230_test`. Données fictives dans les tests ; aucun secret.

## G. Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.22.0+76) 392 fichiers, 4545 tests,
  4514 réussis, 31 sautés, 0 échec ; après (5.23.0+77) 396 fichiers, 4588 tests, 4557 réussis, 31 sautés, 0 échec.
  Par catégorie (après) : unitaires 77 / 1132, écrans 86 / 1356, intégration 47 / 434, bout en bout 44 / 296,
  non-régression 49 / 310, ergonomie 28 / 778, performance 28 / 100, réseau 37 / 182.
- `flutter analyze` : 120 remarques avant, 120 après (aucune erreur).
- Aperçus avec un serveur sans V2 (deviceScaleFactor 2) : 7 sur 7 identiques au pixel près entre 5.22.0+76 et
  5.23.0+77 (5 écrans et les 2 pages du PDF rastérisées) ; et les 9 aperçus de la 5.22 (Pointage BL réservé, messagerie)
  repris sur 5.23.0+77 : 9 sur 9 identiques.
