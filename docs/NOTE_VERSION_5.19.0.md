# Prestige Mobile V3 5.19.0+73 : Pointage BL — pastilles, écarts qui se compensent, explication des écarts, « Rapport » en haut

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.18.0+72. Aucune nouvelle
permission, aucune bibliothèque ajoutée (`flutter_secure_storage`, `crypto` et `uuid` étaient déjà là). Une demande
serveur nouvelle : **demande 89** (explication des écarts gardée sur le serveur), l'application fonctionne sans elle.
Prestige Pointage reste en 1.5.3+13 (elle n'ouvre pas le pointage BL).

Quatre demandes du pharmacien sur l'écran du pointage BL (`lib/screens/bl_control/bl_detail_screen.dart`).

## A. Pastilles « Vendu » / « Entré » (« l'affichage est trop simple »)

- Avant : « -5 » rouge et « +3 » vert à côté de la case de quantité (5.10.0, demande 81).
- Maintenant : **pastilles arrondies sous la quantité comptée**, alignées sur elle à droite :
  **rouge « Vendu 5 »** avec l'icône de vente (caisse), **verte « Entré 3 »** avec l'icône d'entrée en stock (entrées et
  ajustements positifs, `qteEntree` du serveur). Texte et icône blancs sur fond rouge foncé `#B91C1C` / vert foncé
  `#0B6B45` : contraste d'environ 6,5:1 (WCAG AA ≥ 4,5:1, vérifié par les tests). Lecture d'écran : « 5 vendus, 3 entrés ».
- **Aucune pastille sans mouvement** (ou si le serveur ne donne pas les quantités). Mêmes valeurs, même référence
  (paramètre « Comparaison »), mêmes relectures qu'avant.
- Lisibles en 360 × 640 et en paysage (640 × 360), texte × 1 et × 1,3 : les pastilles passent à la ligne plutôt que de
  déborder (`BadgesMouvements`, `lib/reception/mouvements_pointage.dart`).
- Le PDF (5.18.0 : colonnes « Vendu » / « Entré » en noir et gris) ne change pas. Le contrôle réserve garde son
  affichage de la 5.10.0 (« -n » / « +n » à côté du « Réel compté »).

## B. Écarts qui se compensent peut-être (automatique)

Une confusion à la vente ou à l'entrée donne -1 sur A et +1 sur B. Règle pure, testée : `lib/reception/ecarts_compenses.dart`.

- Paires de lignes du BL **contrôlées en écart, de même valeur absolue et de signe opposé**.
- Classement par vraisemblance : même racine de désignation (premier mot du nom) **+4** — « même produit, autre
  dosage » (chiffres, unités), « autre forme » (CPR, GEL, SIROP…), les deux, ou « même nom, présentation différente » ;
  sinon 5 premières lettres communes **+2** « noms proches » ; même emplacement **+2**, emplacement voisin (« RAYON A1 » /
  « RAYON A2 ») **+1** ; prix de vente à 15 % près **+1** ; quantité vendue ou entrée non nulle sur l'une des lignes
  **+1** dans le sens d'une confusion (vente sur la ligne en plus, entrée sur la ligne en moins), **+0,5** sinon.
  Proposée à partir de 2 points (deux écarts opposés sans aucun indice ne sont pas rapprochés).
- Appariement **glouton par score décroissant** (à égalité : plus grand écart, puis ordre des lignes) : une ligne n'est
  jamais utilisée deux fois.
- Écran : sous chacune des deux lignes, « **Peut-être confondu avec B (+1)** · à vérifier » ; le toucher **fait
  défiler jusqu'à B** (mise en évidence 2 s ; si B est masqué par l'emplacement choisi ou la recherche, retour à
  « Tous (Groupés) » sans recherche d'abord). Une ligne déjà expliquée montre son motif à la place.
- PDF : section « **Écarts qui se compensent peut-être (n)** » juste après « Écarts » : « A -1 ↔ B +1 · même produit,
  autre dosage » (flèche dessinée, la police standard n'a pas « ↔ »), la plus probable d'abord, légende « à vérifier.
  Aucune quantité n'est corrigée. » Paire imprimée si au moins une des deux lignes l'est. Absente s'il n'y a aucune
  paire (PDF identique à la 5.18.0). Noir et gris, intertitre jamais seul en bas de page (`PdfStyle.blocTableau`).
- **Jamais de correction automatique.**

## C. « Expliquer l'écart »

- Sur une ligne **en écart**, action « Expliquer l'écart » (puis « Modifier l'explication »), seulement si la saisie
  est possible : droit de modifier le pointage, BL non tenu par un autre terminal (verrou de la 5.17.0 : rien en
  lecture seule ni pendant la vérification).
- Motif : Confusion avec un autre produit (choix d'une autre ligne du BL : la suggestion B en tête, puis les lignes en
  écart, recherche par nom ou CIP ; produit obligatoire), Erreur à la vente, Erreur de livraison / réception, Casse ou
  périmé, Autre. Commentaire court facultatif : **120 caractères**, indication « Facultatif · pas de nom de patient »,
  sans retour à la ligne. Modifiable, supprimable.
- Écran : « Motif : … (avec B) » et le commentaire sous la ligne.
- PDF : colonne **« Motif »** courte (Confusion, Vente, Livraison, Casse/pér., Autre ; seulement si au moins une ligne
  imprimée en écart est expliquée ; le tableau passe alors en paysage par la règle de la 5.14.0) et section
  **« Remarques du pointage »** à la fin (produit, motif, produit confondu, commentaire, auteur, heure).
- Stockage (`lib/reception/explications_ecarts.dart`) :
  - **sur le terminal** tant que le serveur n'a pas la demande 89 : chiffré (`flutter_secure_storage`, Keystore
    Android), une entrée par ligne, clé = empreinte SHA-256 de serveur + officine + BL + ligne (aucun identifiant
    lisible dans la clé) ; effacé après **60 jours**, au **changement de serveur** (réglages) et d'**officine** (à la
    lecture suivante), et quand le BL est **clos** (refus « BL clos » du serveur ; le pointage n'a pas encore de
    statut de clôture côté serveur — `TERMINE` veut dire « toutes les lignes pointées », encore modifiables — la
    demande 89 le demande) ; Keystore indisponible : gardé en mémoire pour la session ;
  - **sur le serveur** dès qu'il annonce `explicationsEcarts: true` dans `GET v1/reception/parametres` :
    `GET v1/reception/{blId}/explications`, `PUT` / `DELETE …/explications/{detailId}` avec `X-Client-Ref` ; hors ligne
    ou réseau en panne : enregistré sur le terminal en secours puis envoyé avec la **même clé** (idempotent) ; route
    absente : retour au terminal. Code prêt, testé contre un faux serveur.
  - Le **commentaire n'est jamais journalisé** (ni journal du terminal, ni console, ni `toString`) — testé.

## D. « Rapport » toujours visible

Le bouton « Rapport » du bas était caché par le clavier. Il est maintenant **dans la barre du haut** (icône + libellé
« Rapport »), visible et touchable clavier ouvert, en portrait comme en paysage, en 360 × 640 avec le texte × 1,3 ;
le bouton du bas est retiré (une seule action). Même action qu'avant : rapport de la liste affichée, avec le filtre et
le mode groupé de l'écran. Clavier ouvert, l'en-tête s'allège pour laisser la place à la saisie : sélecteur
d'emplacement et étapes (présentation C) masqués, comme les chiffres clés l'étaient déjà ; ces chiffres sont aussi
masqués en paysage sur un petit écran (hauteur < 480 dp), où la page débordait.

## Demande serveur 89

`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md` (section « Demande 89 », ligne 89 du récapitulatif) : stockage par
ligne de BL (motif fermé, ligne confondue, commentaire ≤ 120, auteur, date), routes ci-dessus, idempotence, droits du
pointage, figée à la clôture (409 `BL_CLOS`), capacité `explicationsEcarts`, affichage web et rapport. Vérifié sur le
serveur : aucune route semblable ; la plus proche (D13, `v1/reception/anomalies`, table `t_reception_anomalie`) est
reprise comme base proposée. À étudier par le serveur après la fusion des demandes 86 à 88.

## Tests

- `test/ecarts_compenses_5190_test.dart` (unitaires) : désignations, emplacements, prix, mouvements, seuil, glouton,
  ordre déterministe, 300 lignes.
- `test/explications_ecarts_5190_test.dart` (unitaires) : motifs, commentaire, clé, chiffrement par le coffre,
  60 jours, autre serveur / officine, BL clos, changement de serveur, Keystore en panne, serveur 89 (faux serveur en
  mémoire), hors ligne puis envoi avec la même clé, route absente, 409, 403, rien journalisé.
- `test/explications_ecarts_5190_integration_test.dart` (intégration) : vrai client HTTP contre le faux serveur
  Prestige (PUT / GET / DELETE, `X-Client-Ref`, refus, capacité).
- `test/pdf_ecarts_5190_test.dart` (unitaires) : section des paires (place, contenu, absente, filtre, mouvements),
  colonne « Motif » et remarques, PDF identique sans paire ni explication, largeur (police réelle), noir et gris,
  intertitres jamais seuls (1 à 60 lignes).
- `test/pointage_ecarts_5190_ecrans_test.dart` (écrans) : pastilles (contraste, icônes, 360 × 640 / paysage,
  × 1 / × 1,3), suggestion et défilement, explication (saisie, modification, suppression, choix par recherche, droits,
  lecture seule, serveur 89), « Rapport » clavier ouvert (portrait, paysage, présentations A, B, C).
- `test/garde_5190_test.dart` (non-régression) ; adaptés : `mouvements_5100_ecrans` (pastilles), `garde_5100`,
  `garde_5180`, `mouvements_pdf_5180_ecrans` (paramètres ajoutés au PDF), gardes de version « puis 5.19.0+73 »,
  `v501_version_gradle`, `ios_mobile_testflight_garde`.

Aperçus (données fictives) : écran (pastilles, suggestion, motif, Rapport en haut clavier ouvert) et PDF (section des
paires, colonne « Motif », remarques).
