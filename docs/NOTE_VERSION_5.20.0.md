# Prestige Mobile V3 5.20.0+74 : prix et taux de référence en vente assurance

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.19.0+73. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune demande serveur nouvelle (les routes existent sur
`integration/recette-2026-10-29`, `PrixReferenceRessource`). Prestige Pointage reste en 1.5.3+13.

Source : transmission du serveur du 22/12/2026 « prix et taux de référence en vente assurance ». Règle d'or tenue : le
téléphone **ne calcule aucune part** ; il contrôle la saisie, choisit les routes et affiche les montants rendus.

## A. Ce qui change à l'écran (vente assurance seulement)

- **Rien** tant que la fonction n'est pas active : KEY_PRIX_REF_CAISSE à 0, serveur ancien, vente comptant, carnet,
  dépôt, borne. Captures avant / après au pixel près (voir E).
- Ligne aux valeurs par défaut : **rien de plus** sur la ligne.
- Ligne avec une vraie référence : petite ligne sous le produit « ASSUREUR A 80 % sur 800 » ; une assurance qui passe
  en premier : « MUTUELLE B passe en premier ». Ligne au comptant (« C ») : ni petite ligne, ni action.
- Entrée par l'action qui existe déjà : la fenêtre **« Modifier »** de la ligne (crayon, ou toucher la ligne en
  présentation B) porte un bouton « Prise en charge ». Aucun bouton permanent, aucun onglet, aucun menu.
  Hors ligne : bouton désactivé, « Connexion nécessaire » ; rien n'est mis en file d'attente.
- Panneau « Prise en charge » (monte du bas) : produit, prix de vente, quantité ; une ligne par assurance (nom sur
  toute la largeur, noms longs sur deux lignes), « Prix de référence » et « Taux % » (clavier numérique, valeur
  sélectionnée au toucher, champs de 52 px) ; valeurs par défaut en gris, vraies références et valeurs changées en
  bleu ; message (refus en rouge, avertissement en orange, confirmation en bleu) ; « Fermer » / « Enregistrer ».
  Clavier ouvert : en-tête et assurances défilent, message et boutons restent au-dessus du clavier.
- « Enregistrer » inactif sans changement et pendant l'envoi. Seules les assurances modifiées partent, l'une après
  l'autre ; au premier refus : arrêt, `msg` du serveur, saisie gardée. Succès : panneau fermé, lignes relues, net du
  serveur affiché, liste à la même place.
- Taux mis à 100 avec KEY_PRISE_EN_CHARGE_TOTALE = 1 (assurance qui ne passe pas déjà en premier) : **pas de
  fenêtre** ; le bouton devient « Confirmer : MUTUELLE B passe en premier », « Fermer » devient « Annuler ». Rien
  n'est envoyé avant la confirmation ; « Confirmer » n'accepte un appui qu'après 0,7 s (un double appui rapide ne
  confirme pas). Prix changé aussi : prix d'abord par la route de saisie avec le taux D'AVANT, puis `premier` ; 100
  n'est jamais envoyé par la route de saisie dans ce cas. Réglage à 0 : 100 est un taux ordinaire.

## B. Règles et réseau

- Bornes contrôlées sur le téléphone (mêmes textes que le serveur) : prix entier de 5 au prix de vente de la ligne,
  taux entier de 5 à 100, champs obligatoires. Valeur et taux inchangés : rien n'est envoyé. Taux jamais additionnés.
- Réglages KEY_PRIX_REF_CAISSE, KEY_PRISE_EN_CHARGE_TOTALE, KEY_PRIX_REF_BASE_PAR_TP lus par
  `GET v1/app-params/value/{clé}`, **une fois par ouverture de l'écran**, sans cache durable, et seulement quand une
  ligne porte `referencesTp` (le serveur ne l'envoie qu'avec KEY_PRIX_REF_CAISSE = 1 en vente assurance) : fonction
  inactive → **aucun appel de plus**. Lecture impossible = inactive. KEY_PRIX_REF_BASE_PAR_TP lu, jamais utilisé
  pour calculer.
- Références lues dans `referencesTp` des lignes (`GET v1/vente/deatails`, aucun appel de plus), jamais copiées.
- Écritures : `PUT v1/prix-reference/vente/{venteId}/ligne/{detailId}` et `…/premier`, corps
  `{tiersPayantId, valeur, taux, remiseId: null, tierspayants: [toutes les assurances de la vente]}` ; `net` rendu
  affiché tel quel (pas de second calcul) puis lignes relues ; `msgNet` affiché puis net par le chemin habituel ;
  net absent : chemin habituel. 400 : motif affiché ; 403 / 404 : fonction masquée pour l'écran, sans message ; 401 :
  traitement de session existant.
- Net périmé : après une écriture, « Prévente », « Encaisser » et la clôture restent bloqués jusqu'au nouveau net ;
  une page d'encaissement ouverte avant est refusée (« La vente a changé »).
- Pas de réponse : jamais d'échec supposé, relecture des lignes et comparaison ; saisie retrouvée → suite ; sinon
  message, l'utilisateur recommence (renvoyer est sans danger). Jamais de renvoi automatique.
- § 7 (en essai côté serveur) : `parts` lu s'il est renvoyé : « 80 % demandé, soit 800, mais il ne reste que 200 à payer
  sur cette ligne. » (+ « avant son plafond »), saisie gardée ; `POST …/parts` à la confirmation : « ASSUREUR A ne
  paiera plus rien (800 avant) ». Absents ou 404 : affichage simple, sans erreur.
- Journaux : rien n'est journalisé par cette fonction (ni nom, ni bon, ni montant) ; aucun cache.

## C. Commentaire « Expliquer l'écart » : 200 caractères (décision du pharmacien)

Pointage BL (5.19.0) : la limite passe de **120 à 200 caractères** (saisie, compteur, nettoyage local, envoi au
serveur `explicationsEcarts`). Au-delà, troncature à 200 comme avant (201 → 200), jamais de refus. Le PDF (« Remarques
du pointage ») garde un commentaire de 200 caractères entier, passé à la ligne dans sa cellule, sans changer
l'orientation. Demande 89 (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`) : 200 partout.

## D. Demande 89 : contrat préparé (réponse du serveur du 22/12, demande pas encore réalisée)

- Identifiant du terminal : `appareil` dans le corps du `PUT v1/reception/{blId}/explications/{detailId}`, `?appareil=…`
  dans l'URL du `DELETE`, toujours **sans corps** (Payara refuse en 400) ; même identifiant que la présence BL 5.17.0
  (`FingerprintService.empreinteAppareil`) ; renvois en attente compris.
- 409 `BL_OCCUPE` (BL tenu par un autre terminal, champs de la demande 88) : refus affiché « BL ouvert sur un autre
  terminal (utilisateur, appareil) », **rien effacé**, l'entrée en attente reste en attente. 409 sans code reconnu :
  refus sans effacement. Seul un 409 `BL_CLOS` garde l'effacement des copies du BL (le serveur ne l'enverra pas).
- Explication modifiable et effaçable même après l'entrée en stock (pas de `pointageClos`) ; clé `X-Client-Ref` neuve
  par modification, même clé au renvoi ; copie locale effacée dès 200. En-tête du fichier corrigé.
- Doc : « figée à la clôture / 409 BL_CLOS / pointageClos » remplacé par « modifiable et effaçable après entrée en
  stock (décision serveur du 22/12) » ; `GET v1/commande/list-bons` ; 409 `BL_OCCUPE` et `appareil` ajoutés.

## E. Écarts relevés entre la transmission et le serveur (signalés, non contournés)

1. Réponse 200 sans `net` NI `msgNet` possible : si le calcul du net lève une exception, le serveur ne fait que la
   journaliser (`ajouterNet`). L'application redemande alors le net par le chemin habituel.
2. « 403 fonction inactive » : le serveur répond `{interdit:true, msg:"Droit manquant : … (paramètre KEY_…)"}` (format
   d'un droit manquant). L'application traite tout 403 de ces routes comme « fonction inactive » (masquée, sans
   message).
3. `…/premier` répond aussi 403 quand KEY_PRISE_EN_CHARGE_TOTALE vaut 0 (non écrit) ; `POST …/parts` exige aussi ce
   réglage (403 sinon).
4. `parts` et `POST …/parts` n'existent que sur `PRES-/message-reste-assurance-2212` (non fusionnée) ; `parts` n'est
   renvoyé que par la route de saisie, pas par `…/premier`.
5. `referencesTp` est aussi rempli pour une ligne au comptant (« C ») : le serveur ne filtre pas ; l'application masque.
6. Ces routes ne vérifient pas la vente tenue par un autre poste (contrairement à `net/assurance`) : l'application
   n'écrit que sur la vente ouverte sur ce téléphone (règle 9).
7. `remiseId` : l'application envoie `null`, comme son calcul habituel `net/assurance` (le serveur lit alors la remise
   de la vente) : mêmes montants que le chemin habituel.

## F. Tests

Nouveaux : `prix_reference_5200_test` (règles), `prix_reference_5200_integration_test` (contrôleur, faux serveur),
`prix_reference_5200_ecrans_test` (écrans, 320 × 568, × 1,3, clavier ouvert, nom long), `reseau/prix_reference_5200_reseau_test`
(routes réelles en HTTP), `commentaire_200_5200_test`, `explications_89_5200_test`, `garde_5200_test`. Adaptés : gardes
« puis 5.20.0+74 », `v501_version_gradle`, `ios_mobile_testflight_garde`, `explications_ecarts_5190_test`,
`pointage_ecarts_5190_ecrans_test`, `garde_5190_test`. Non exécutables ici (serveur d'essai nécessaire) :
rapprochement téléphone / web / base / ticket, prévente faite sur le téléphone encaissée sur le web, report réel sur
la fiche article à la clôture (simulés par le faux serveur seulement).

Outils d'aperçus hors CI : `test/outils/captures_5200_test.dart` (API d'avant la 5.20.0, exécuté sur 5.19.0+73 et
5.20.0+74, comparaison pixel par pixel : identiques) et `test/outils/captures_5200_pec_test.dart` (panneau, petite
ligne, hors ligne, clavier, PDF du commentaire de 200 caractères).

Remarque (antérieure à la 5.20.0, non modifiée) : sur 320 × 568 avec deux assurances, l'écran de vente déborde déjà
quand un clavier d'environ 45 % de la hauteur est ouvert ; le panneau, lui, reste lisible.
