# Prestige Mobile V3 5.27.0+81 : quantités non enregistrées gardées sur le téléphone, confirmation avant de remplacer la saisie d'un autre

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.26.0+80. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle, **aucune route ni corps de requête
modifié**. Prestige Pointage reste en 1.5.3+13.

## Ce qui est corrigé

Les quatre points laissés ouverts par la note de la 5.25.0 (§ D) :

1. **Quantités non enregistrées perdues à l'arrêt de l'application.** Elles sont maintenant gardées sur le téléphone,
   avec leur auteur (identifiant local), dans le **même coffre chiffré que les explications d'écart**
   (flutter_secure_storage, Keystore Android) et selon le même schéma : une entrée par ligne, clé
   `pointage_quantite_v1.` + écran + empreintes SHA-256 de serveur + officine + bon, puis de la ligne (aucun identifiant
   lisible dans la clé). Elles sont restaurées à l'ouverture du bon (pointage BL, contrôle réception, contrôle des
   livraisons), avec la règle d'auteur de la 5.25 (« Saisie par un autre utilisateur : non envoyée » ; elles repartent
   quand l'auteur revient). Elles **ne partent jamais automatiquement au démarrage** : même déclenchement qu'avant
   (« Réessayer » du bandeau à la réouverture du bon, ou fenêtre de sortie). Effacées dès qu'elles sont enregistrées
   (200) ou remplacées par une autre saisie de la ligne, au changement de serveur, et à la lecture si elles sont
   illisibles, d'un autre serveur ou d'une autre officine. **Limite** : la même que les explications, déjà présente
   dans le code (`dureeConservationExplications`, 60 jours) ; aucune nouvelle limite inventée. Stockage sûr indisponible
   : gardées en mémoire seulement (comme avant), comme les explications.
2. **Une saisie de Marie remplaçait sans prévenir une saisie non envoyée de Paul.** Quand l'utilisateur connecté valide
   une quantité sur une ligne qui a une saisie non envoyée d'un autre utilisateur (ou d'auteur inconnu), une
   confirmation s'affiche d'abord. « Annuler » : rien ne change (la case reprend la valeur gardée). « Remplacer » :
   comportement d'avant (la saisie part sous la session de Marie et remplace celle de Paul, aussi sur le téléphone).
   Sa propre saisie non envoyée : aucune confirmation. Écran en cours de fermeture (aucune confirmation possible) :
   rien n'est remplacé. Pointage BL, contrôle réception et contrôle des livraisons (case de la ligne et fenêtre de
   saisie rapide).
3. **Fenêtre après un 409 `sessionChangee`.** Pendant la relecture du compte (identifiant vide), plus aucune décision :
   une requête lancée pendant la relecture **attend sa fin** (au plus `UtilisateurSession.delaiRelecture`, 10 s : même
   valeur que le délai de réponse du client de la session) puis part avec l'utilisateur relu ; relecture échouée ou
   trop longue : la requête est refusée sur le téléphone, rien n'est envoyé. **Aucune requête ne part avec un
   identifiant vide** (seule la lecture du compte elle-même part sans en-tête, comme avant). De même, l'intercepteur de
   session attend la fin de la relecture avant de décider d'un rejeu après un 401 : même utilisateur → rejeu ; autre
   → pas de rejeu ; relecture échouée → pas de rejeu. Les quantités en attente appliquent leur règle d'auteur après la
   relecture.
4. **Débordement de l'écran du BL à 360 × 640 dp, texte × 1,3.** Le bandeau des quantités est compact (marges et
   icône réduites) ; son texte peut tenir sur plusieurs lignes mais sa hauteur est limitée (13 % de la hauteur de
   l'écran, et au plus un quart de la place laissée par l'en-tête) : au-delà, le texte défile dans le bandeau et
   « Réessayer » reste visible. Sur un petit écran en texte agrandi (hauteur < 700 dp, texte > × 1,15), les trois
   indicateurs de l'en-tête (pointés / restants / emplacements) sont masqués comme en paysage : la barre « x/y lignes »
   reste. Vérifié à 360 × 640, 360 × 800 et 411 × 891, texte × 1 et × 1,3.

## A. Ce qui change pour l'utilisateur (textes affichés)

| Où | Texte |
| --- | --- |
| Confirmation (pointage BL, contrôle réception, contrôle des livraisons) | Titre « Remplacer une saisie non envoyée ? », texte « Un autre utilisateur a saisi une quantité sur cette ligne, elle n'a pas été envoyée. Votre saisie la remplacera. », boutons « Annuler » / « Remplacer ». Jamais de nom ni de quantité de l'autre. |
| Fenêtre « Quantités non enregistrées » (sortie de l'écran) | « 1 quantité n'a pas été enregistrée sur le serveur (réseau ou serveur indisponible). Elle reste gardée sur ce téléphone : « Réessayer » à la réouverture pour l'envoyer. » / « N quantités n'ont pas été enregistrées sur le serveur (réseau ou serveur indisponible). Elles restent gardées sur ce téléphone : « Réessayer » à la réouverture pour les envoyer. » (en 5.26 : « Elle sera perdue si vous quittez sans réessayer. ») ; boutons inchangés |
| Bandeau des quantités | Textes inchangés (5.25) ; bandeau plus compact, texte défilant au-delà de sa hauteur maximale |
| Écran du BL, petit écran en texte agrandi | Indicateurs « pointés / restants / emplacements » masqués ; « x/y lignes » reste |

Après un redémarrage, une quantité non enregistrée réapparaît sur sa ligne (valeur et marque « non enregistrée » ou
« Saisie par un autre utilisateur : non envoyée ») et dans le bandeau dès l'ouverture du bon.

## B. Ce qui change dans les appels réseau

Requêtes, routes et corps identiques à la 5.26 ; seul change **quand** une requête part (ou ne part pas).

| Situation | 5.26.0 | 5.27.0 |
| --- | --- | --- |
| Quantité non enregistrée, application arrêtée puis relancée | perdue : aucun envoi possible | gardée ; aucun envoi au démarrage ni à l'ouverture du bon ; POST `commande/bon/items/checked-quantities` (ou `commande/item/checked-quantities`) au « Réessayer » de son auteur, même corps |
| Même chose, autre utilisateur connecté | — | aucun POST ; envoyée quand l'auteur revient (« Réessayer ») |
| Marie valide une quantité sur une ligne non envoyée de Paul | POST de Marie aussitôt (celle de Paul remplacée sans prévenir) | rien avant la confirmation ; « Annuler » : aucun POST ; « Remplacer » : même POST qu'en 5.26 |
| Requête lancée pendant la relecture du compte (409 `sessionChangee`) | partait aussitôt sans en-tête `X-Prestige-Utilisateur` | attend la fin de la relecture puis part avec l'en-tête du compte relu ; relecture échouée ou > 10 s : refusée sur le téléphone, rien n'est envoyé |
| Requête lancée pendant la relecture puis refusée en 401, même utilisateur | pas de rejeu | rejouée une fois (règle normale) |
| 401 reçu pendant la relecture | décision immédiate contre un identifiant vide (pas de rejeu) | décision après la relecture : même utilisateur → rejeu ; autre → pas de rejeu ; échec → pas de rejeu |
| GET `user/account` de la relecture | sans en-tête | inchangé |

La file hors ligne du stock (`lib/horsligne/stock/`) reste non liée au compte et n'est pas modifiée ; `EtatLocalVente`
n'est pas modifié.

## Demande 90 : état côté serveur

La demande 90 (le détenteur du BL est le terminal) est présente dans le serveur Prestige à partir du build du
23/12/2026 22:35 UTC. Le numéro de version du serveur (2.0.0) ne change pas d'une livraison à l'autre : c'est la date
du build qui identifie la version. Le serveur est installé officine par officine.

- La capacité `reservationBl` vaut `true` depuis la demande 88 : elle ne permet pas de savoir si la demande 90 est
  installée. Sur un serveur qui a la 88 sans la 90, la libération faite à la déconnexion (5.24) règle aussi le cas.
- Une libération qui arrive après le délai de 2,5 s, une fois que le nouvel utilisateur a pris le BL sur le même
  terminal, est sans effet côté serveur.
- Le serveur confirme que le fonctionnement de la 5.24 lui convient. Pas encore essayé ensemble : un essai de
  l'application sur un vrai serveur reste à faire.

Sa remarque sur les quantités de Paul en attente est déjà traitée par la 5.25 : une quantité en attente n'est envoyée
que sous la session de son auteur. La 5.27 (point 2) demande en plus une confirmation avant qu'une saisie de Marie
remplace une saisie non envoyée d'un autre utilisateur.

## PrestigePOS (borne)

La borne n'ouvre ni pointage BL, ni contrôle réception, ni contrôle des livraisons ; elle reçoit cette version par
fusion (relecture du compte et intercepteurs communs compris).

## Tests

- `quantites_gardees_5270_integration_test` (vrai `AuthProvider`, vrai client de la session, faux serveur HTTP,
  données fictives) : quantité de Paul gardée (clé en empreintes, auteur, serveur), restaurée après redémarrage sans
  aucun envoi, « Réessayer » → envoyée (corps inchangé) et effacée ; restaurée sous Marie → « autre utilisateur »,
  rien ne part, Paul revient → envoyée sous sa session ; remplacée (enregistrée → effacée ; refusée → nouvelle valeur)
  ; purge (60 jours, autre serveur, autre officine, entrée illisible) ; stockage sûr réel (préfixe propre, explications
  non touchées) ; contrôle réception et livraisons ; saisie de Marie sur une ligne de Paul ou d'auteur inconnu →
  signalée, « Remplacer » → sous sa session ; relecture : requête lancée pendant la relecture (attend, puis rejouée
  après un 401 si même utilisateur), 401 pendant la relecture (Paul : rejeu ; Marie : pas de rejeu), relecture échouée
  (rien ne part), relecture trop longue (refusée sans réseau) ; rien dans le journal.
- `quantites_5270_ecrans_test` : « Remplacer une saisie non envoyée ? » (textes exacts, jamais de nom ni de quantité
  de l'autre ; Annuler : rien ; Remplacer : envoyée) pour le pointage BL (auteur connu et inconnu), le contrôle
  réception et le contrôle des livraisons ; aucune confirmation pour sa propre saisie ; écran fermé : rien remplacé ;
  bandeau à 360 × 640, 360 × 800, 411 × 891, texte × 1 et × 1,3 (aucun débordement, « Réessayer » visible et actif) ;
  fenêtre de sortie (« gardée sur ce téléphone »).
- `garde_5270_test` (non-régression) : version et note, même coffre et même schéma, textes, relecture, bandeau ;
  aucune quantité, aucun identifiant d'auteur ni d'appareil journalisé (code et exécution) ; identifiant d'auteur
  ajouté à aucune requête ; routes, file du stock et `EtatLocalVente` non touchées.
- Sans la correction (les quatre corrections neutralisées dans le code, mêmes tests), 22 des 26 tests de
  `quantites_gardees_5270_integration_test` et `quantites_5270_ecrans_test` échouent. Les 4 qui passent vérifient ce
  qui ne change pas : sans relecture, un 401 sous Marie n'est pas rejoué (déjà vrai en 5.25), une saisie de Marie
  remplace la valeur gardée quand elle confirme, sa propre saisie ne demande rien, et le texte de la fenêtre de sortie
  (non neutralisé). `ecritures_auteur_5250_ecrans_test` en texte × 1,3 échoue sur la 5.26 (débordement de 17 px).
- Adaptés :
  - `ecritures_auteur_5250_ecrans_test` : le premier test tourne aussi en texte × 1,3 (il était limité au texte × 1
    à cause du débordement) ; avant « Réessayer », le message passager précédent est retiré (en texte × 1,3 il recouvre
    le bas de l'écran) et l'absence de débordement est vérifiée ;
  - `garde_5250_test` : la vérification de l'auteur avant l'envoi lit `if (!relue || auteur != utilisateurConnecte())`
    (même règle, appliquée après une éventuelle relecture) et `onRequest` de l'intercepteur est maintenant asynchrone
    (même vérification) ; titre « puis 5.27.0+81 » ;
  - `garde_5190_test` : l'option de chiffrement du stockage sûr (`encryptedSharedPreferences: true`) est maintenant
    lue dans la constante `CoffreExplicationsSecurise.stockageParDefaut`, partagée avec le coffre des quantités (mêmes
    options qu'avant) ;
  - gardes de version (« puis 5.27.0+81 »), `v501_version_gradle`, `ios_mobile_testflight_garde`, `garde_5260_test` ;
  - `test/flutter_test_config.dart` : coffre des quantités en mémoire, vide, à chaque test (pas de canal natif du
    stockage sûr sous les tests ; aucune quantité ne passe d'un test au suivant).

## Sécurité

Aucune quantité, aucun nom ni identifiant (compte, auteur, appareil) n'est journalisé (tests à console espionnée et
`garde_5270_test`). L'identifiant local de l'auteur reste dans le coffre chiffré du terminal : il n'est ajouté à
aucune requête. Données fictives dans les tests et les captures.

## Chiffres

- Liste de la CI (toutes les catégories), en local avec Flutter 3.32.8 : avant (5.26.0+80) 404 fichiers, 4661 tests,
  4630 réussis, 31 sautés, 0 échec ; après (5.27.0+81) 407 fichiers, 4696 tests, 4665 réussis, 31 sautés, 0 échec.
  Par catégorie (après) : unitaires 78 / 1142, écrans 89 / 1397, intégration 50 / 466, bout en bout 44 / 296,
  non-régression 53 / 335, ergonomie 28 / 778, performance 28 / 100, réseau 37 / 182.
- `flutter analyze` : 120 remarques avant, 120 après (aucune erreur, aucune nouvelle remarque).
