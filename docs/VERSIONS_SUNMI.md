# Versions publiées sur le magasin Sunmi — Prestige Mobile (V3 depuis 5.0.0)

Ce fichier est **lu par le test** `test/version_sunmi_test.dart` : la ligne `minimum_sunmi:` ci-dessous est la
dernière version publiée sur le magasin Sunmi. Garder son format exact (`minimum_sunmi: X.Y.Z+N`).

minimum_sunmi: 3.3.1+7

## Dernières versions publiées sur Sunmi

| Version | versionCode | Date de publication | Remarque |
|---|---|---|---|
| 3.3.1 | 7 | à compléter | dernière version publiée connue |

Historique de la version en préparation jusqu'à 4.15.2+48 (ancienne application `com.dici.prestige_vente_app`) : 4.0.0+8 (refonte, voir
`docs/NOTE_VERSION_4.0.0.md`) + réglage « Taille de l'écran » (4.0.1+9, voir `docs/NOTE_VERSION_4.0.1.md`) +
corrections ANO-08 et ANO-02 (4.0.2+10, voir `docs/NOTE_VERSION_4.0.2.md`) + Configuration d'origine sans
débordement et recherche par début de CIP (4.0.3+11, voir `docs/NOTE_VERSION_4.0.3.md`) + HTTPS pour l'accès au
serveur par Internet (4.1.0+12, voir `docs/NOTE_VERSION_4.1.0.md`) + réglage « Afficher les produits sur le ticket de
prévente » et noms longs sur deux lignes (4.1.1+13, voir `docs/NOTE_VERSION_4.1.1.md`) + retours d'essais du 15/10 (4.2.0+14, voir
`docs/NOTE_VERSION_4.2.0.md`) + tests de performance et réseau, indicateur de la vente sur serveur lent, douchette
de l'accueil (4.2.1+15, voir `docs/NOTE_VERSION_4.2.1.md`) + EAN fabricant sans contrôle, lectures en double de la
connexion supprimées (ANO-09), intégrations de la réponse du serveur du 15/10 avec repli, message « Ajouté » de la
borne en haut de l'écran (4.3.0+16, voir `docs/NOTE_VERSION_4.3.0.md`) + boîte déjà scannée refusée à la réception
(D18, 4.3.1+17, voir `docs/NOTE_VERSION_4.3.1.md`) + Analyse article et fiche produit de nouveau rapides (mode
hybride, détail immédiat), mise en page compacte de l'Analyse article, « Serveur indisponible, veuillez réessayer »
pendant un redéploiement (4.3.2+18, voir `docs/NOTE_VERSION_4.3.2.md`) + deux messages distincts « Serveur
injoignable » / « Serveur indisponible » partout, replis « serveur ancien » vérifiés par `/officine` (4.3.3+19, voir
`docs/NOTE_VERSION_4.3.3.md`) + retours du pharmacien du 16/10 : bouton de déconnexion rouge, fiche client,
filtre de l'État de Stock, scan de la péremption, menu « Photos produits », pointage (« Mon pointage » lié au
compte, photo du badge prête, droits, réglages mémorisés), empreintes partagées entre terminaux (4.4.0+20, voir
`docs/NOTE_VERSION_4.4.0.md`) ; 4.4.1+22 : contenu identique à la 4.4.0, iOS retiré (versionCode 21 déjà utilisé
par la 4.5.0 retirée, voir `docs/NOTE_VERSION_4.4.1.md`) + Google Play, piste « Test interne » (4.5.0+23, voir
`docs/NOTE_VERSION_4.5.0.md` ; APK Sunmi inchangé : même signature, targetSdk 35) + sécurité des ventes : droits de
vente lus à chaque connexion, boutons de clôture masqués sans le droit, 403 sans déconnexion, un compte par session,
en-tête X-Prestige-Utilisateur, borne (4.5.1+24, voir `docs/NOTE_VERSION_4.5.1.md`) + réponse du serveur du 19/10 :
BL refusé avec la liste des produits, droit de scan des BL, motif différent du retour, « Mon pointage » sous la
session, terminal avec P_RH_POINTER (4.6.0+25, voir `docs/NOTE_VERSION_4.6.0.md`) + suite du serveur du 19/10 : mesure
de la fiche client sans doublon (X-Client-Ref), retour fournisseur sur le bon BL (blId) (4.6.1+26, voir
`docs/NOTE_VERSION_4.6.1.md`) + badges RH imprimés en QR reconnus par le terminal de pointage (4.6.2+27, voir
`docs/NOTE_VERSION_4.6.2.md`) + nom de cet appareil envoyé à Prestige (en-tête X-Poste, « Ventes terminées »)
(4.7.0+28, voir `docs/NOTE_VERSION_4.7.0.md`) + journal de la console sans secret, nom de l'appareil obligatoire
(4.7.1+29, voir `docs/NOTE_VERSION_4.7.1.md`) + nom de l'appareil retrouvé par le serveur après une réinstallation
(demande 56, 4.8.0+30, voir `docs/NOTE_VERSION_4.8.0.md`) + étiquettes GS1 à la vente alignées sur le web
(4.9.0+31, voir `docs/NOTE_VERSION_4.9.0.md`) + lecture GS1 dans les ventes Dépôt et Proforma
(4.9.1+32, voir `docs/NOTE_VERSION_4.9.1.md`) + étiquettes étendues refusées comme le web, même lecture
GS1 inactive (4.9.2+33, voir `docs/NOTE_VERSION_4.9.2.md`) + Dépôt : étiquette étendue jamais refusée, comme
le web (4.9.3+34, voir `docs/NOTE_VERSION_4.9.3.md`) + Dépôt : étiquette étendue sans produit, comme le
web (4.9.4+35, voir `docs/NOTE_VERSION_4.9.4.md`) + bouton « Pointer » et tuile de l'accueil qui ouvrent l'application
Prestige Pointage quand elle est installée (4.10.0+36, voir `docs/NOTE_VERSION_4.10.0.md`) + retours du
pharmacien du 31/10 : tuiles « Catégories » de la borne plus coupées par le bas, date de naissance absente ajoutée
depuis la fiche client (4.10.1+37, voir `docs/NOTE_VERSION_4.10.1.md`) + date de naissance modifiable ou effaçable
(demande 58) et ligne d'état Mobile Money sous l'option (4.10.2+38, voir `docs/NOTE_VERSION_4.10.2.md`) + pause
« Ticket suivant (i/N) » entre les copies du ticket de vente (4.10.3+39, voir `docs/NOTE_VERSION_4.10.3.md`) + plan du
08/11 : réception BL (lignes, saisie enchaînée, péremption sans barres, lot / date comme « Mise à jour péremption »,
BL incomplet), saisie manuelle de la réserve et droit des suggestions, icônes agrandies sur tablette et terminal
(4.11.0+40, voir `docs/NOTE_VERSION_4.11.0.md`) + demandes 59 et 60 livrées par le serveur : clôture « au reçu »
(`AUCUN_RECU`, `X-Client-Ref`), retour en attente des manquants sans sortie de stock, droit « Voir les suggestions de
réserve » sur 403 (4.12.0+41, voir `docs/NOTE_VERSION_4.12.0.md`) + retour des manquants abandonné reproposé, texte selon
le statut du retour, `lignes` / `totalManquant` lus (serveur du 11/11, 4.12.1+42, voir `docs/NOTE_VERSION_4.12.1.md`) +
client facultatif d'une vente comptant (recherche, création rapide, rattachement immédiat) et fin de l'envoi du nom du
mode de règlement comme client (4.13.0+43, voir `docs/NOTE_VERSION_4.13.0.md`) + borne : paiement mobile money proposé
aussi à un utilisateur borne sans droit de clôture, sans clôture automatique (4.13.1+44, voir `docs/NOTE_VERSION_4.13.1.md`) +
ticket de vente comme le serveur (largeur de l'imprimante intégrée imposée, prix jamais coupés, ticket dessiné par le
serveur dès que la route existe) et remise sur les ventes comptant, assurance et carnet (4.14.0+45, voir
`docs/NOTE_VERSION_4.14.0.md`) + demande 62 (droit P_BORNE_PAIEMENT_MOBILE de la borne, ticket « PAYÉE » tant que le
serveur n'a pas terminé la vente, prévente payée terminée au comptoir avec son paiement, sans redemander l'argent ;
actifs seulement quand le serveur les fournit) et remise ouverte aux comptes de prévente (4.15.0+46, voir
`docs/NOTE_VERSION_4.15.0.md`) + réponse du serveur à la demande 63 (ticket du serveur en niveaux de gris converti en
1 bit pour l'imprimante, droit P_REMISE_VENTE, « sans remise » = "0", net rendu par vente/remise ; actifs seulement
quand le serveur les fournit) (4.15.1+47, voir `docs/NOTE_VERSION_4.15.1.md`) + réponse du serveur aux demandes 64
et 65 (borne : paiement mobile money seulement s'il termine la vente, refus « caisse fermée » → payer en caisse, plus
de paiement `cloturer:false` ; comptoir : refus du panier verrouillé affichés tels quels, ancienne interface comprise)
(4.15.2+48, voir `docs/NOTE_VERSION_4.15.2.md`).

## Prestige Mobile V3 (5.0.0) : nouvelle fiche Sunmi

Version en préparation (pas encore publiée) : **5.28.0+82** (`pubspec.yaml`) : prix de référence à la caisse (vente
assurance), suite à la réponse du serveur du 25/12/2026 : plus de question « passe en premier » quand une autre
assurance passe déjà en premier sur la ligne (message avec le nom de l'organisme) ; question sans montants tant qu'un
prix modifié n'est pas enregistré ; répartition enregistrée relue après un passage en premier ; « avant son plafond »
au lieu de « plafonné » ; encaissement bloqué tant que le net n'est pas revenu après une saisie (voir
`docs/NOTE_VERSION_5.28.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande serveur nouvelle, aucune route
ni corps de requête nouveau. Prestige Pointage reste 1.5.3+13.

Avant : **5.27.0+81** (`pubspec.yaml`) : les quantités « non enregistrées »
du pointage BL, du contrôle réception et du contrôle des livraisons sont gardées sur le téléphone avec leur auteur
(coffre chiffré des explications d'écart) et restaurées après un arrêt de l'application, sans envoi automatique ;
confirmation « Remplacer une saisie non envoyée ? » avant qu'une saisie remplace celle, non envoyée, d'un autre
utilisateur ; après un 409 `sessionChangee`, aucune requête ne part pendant la relecture du compte et le rejeu attend sa
fin ; bandeau des quantités compact (écran du BL sans débordement à 360 × 640, texte × 1,3) (voir
`docs/NOTE_VERSION_5.27.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande serveur nouvelle, aucune route
ni corps de requête modifié. Prestige Pointage reste 1.5.3+13.

Avant : **5.26.0+80** (`pubspec.yaml`) : le mode de recherche texte se
choisit seulement dans les Réglages (Apparence › Recherche, interrupteur « Recherche : contient ») ; la puce « Début /
Contient » qui cachait le texte tapé est retirée des champs de recherche (vente, vente à crédit, assurance, recherche de
l'accueil). Défaut inchangé (activé), choix déjà enregistré repris tel quel (même préférence) ; recherches, routes et
paramètres inchangés (voir `docs/NOTE_VERSION_5.26.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande
serveur nouvelle. Prestige Pointage reste 1.5.3+13.

Avant : **5.25.0+79** (`pubspec.yaml`) : une écriture saisie par un
utilisateur ne part jamais sous la session d'un autre — quantité en cours à la fermeture de l'écran du BL, quantités
« non enregistrées » (« Réessayer »), explications d'écart en attente et requête rejouée après un 401 ne partent que si
l'utilisateur connecté est leur auteur ; sinon elles sont gardées, affichées « Saisie par un autre utilisateur : non
envoyée », et repartent quand l'auteur se reconnecte ; explication sans auteur (5.24 ou avant) : « Auteur inconnu : non
envoyée », envoi manuel après « Envoyer sous votre nom ? » (voir `docs/NOTE_VERSION_5.25.0.md`). Aucune permission ni
bibliothèque ajoutée, aucune demande serveur nouvelle, aucune requête modifiée. Prestige Pointage reste 1.5.3+13.

Avant : **5.24.0+78** (`pubspec.yaml`) : libération du BL sous la bonne
session au changement d'utilisateur (demande 90 : le serveur libère la réservation de l'utilisateur connecté) — à la
déconnexion et à la connexion d'un autre compte, le BL tenu par ce terminal est rendu AVANT la fermeture de la session
(réponse attendue 2,5 s au plus, jamais renvoyée sous la session suivante) ; session déjà expirée ou changée : rien
n'est envoyé ; l'écran qui se ferme ensuite n'envoie plus rien. Serveur sans réservation : comportement de la 5.23.0
(voir `docs/NOTE_VERSION_5.24.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande serveur nouvelle.
Prestige Pointage reste 1.5.3+13.

Avant : **5.23.0+77** (`pubspec.yaml`) : explications d'écart du pointage BL
gardées sur le serveur (demande 89, contrat définitif du 23/12/2026) quand il annonce `explicationsEcartsV2` —
commentaire, auteur et heure rendus par le serveur sous la ligne et dans le PDF, refus du serveur affichés tels quels,
copie du terminal effacée seulement après un 200, reprise des explications gardées sur le terminal avant la bascule
(le serveur fait foi). Serveur sans V2 : comportement de la 5.22.0 (voir `docs/NOTE_VERSION_5.23.0.md`). Aucune
permission ni bibliothèque ajoutée, aucune demande serveur nouvelle. Prestige Pointage reste 1.5.3+13.

Avant : **5.22.0+76** (`pubspec.yaml`) : intégration des demandes serveur 86, 87
et 88 (réponse du serveur du 22/12/2026) — Pointage BL réservé à un seul terminal par le serveur quand il annonce
`reservationBl` (réservation à l'ouverture et toutes les 20 s, libération en quittant, `appareil` avec les quantités
pointées, 409 → lecture seule) ; messagerie : extrait du dernier message et « part à N personnes » quand le serveur les
envoie ; recherche « contient » sans changement d'appel. Serveur ancien : comportement de la 5.21.0 (voir
`docs/NOTE_VERSION_5.22.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande serveur nouvelle. Prestige
Pointage reste 1.5.3+13.

Avant : **5.21.0+75** (`pubspec.yaml`) : répartition entre assurances (prix de
référence, § 7 livré par le serveur le 22/12/2026) — après un enregistrement, par assurance le montant demandé, la
part prise en charge et « plafonné », sous la ligne du panier et dans le panneau « Prise en charge » ; confirmation
« passe en premier » avec « avant → après » par assurance (lecture seule) ; montants du serveur seulement, rien sans
`parts` (voir `docs/NOTE_VERSION_5.21.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande serveur
nouvelle. Prestige Pointage reste 1.5.3+13.

Avant : **5.20.0+74** (`pubspec.yaml`) : prix et taux de référence en vente
assurance (transmission du serveur du 22/12/2026) — action « Prise en charge » dans la fenêtre « Modifier » d'une ligne,
panneau par assurance (prix de référence, taux), « passe en premier » confirmé dans le bouton même, petite ligne sous le
produit ; rien ne change sans la fonction (KEY_PRIX_REF_CAISSE à 0, serveur ancien) ; commentaire « Expliquer l'écart »
du pointage BL porté à 200 caractères (voir `docs/NOTE_VERSION_5.20.0.md`). Aucune permission ni bibliothèque ajoutée,
aucune demande serveur nouvelle. Prestige Pointage reste 1.5.3+13.

Avant : **5.19.0+73** (`pubspec.yaml`) : Pointage BL, trois demandes du
pharmacien — pastilles « Vendu n » (rouge) / « Entré n » (verte) sous la quantité comptée ; écarts qui se compensent
peut-être (« Peut-être confondu avec B (+1) », section du PDF) ; « Expliquer l'écart » (motif, produit confondu,
commentaire 120 caractères, gardé chiffré sur le terminal en attendant la demande 89 au serveur ; colonne « Motif » et
« Remarques du pointage » dans le PDF) ; bouton « Rapport » en haut, visible clavier ouvert (voir
`docs/NOTE_VERSION_5.19.0.md`). Aucune permission ni bibliothèque ajoutée ; demande serveur 89. Prestige Pointage
reste 1.5.3+13.

Avant : **5.18.0+72** (`pubspec.yaml`) : quantités vendue et entrée dans le PDF
du rapport de pointage BL (colonnes « Vendu » / « Entré » après « Écart », « -5 » / « +3 » en noir comme à l'écran,
même référence que l'écran, relues avant l'édition ; seulement si le serveur a la route et qu'une ligne a un
mouvement, sinon PDF inchangé ; lecture impossible : mention « Quantités vendues/entrées indisponibles ») (voir
`docs/NOTE_VERSION_5.18.0.md`). Aucune permission ni bibliothèque ajoutée, aucune demande serveur. Prestige Pointage
reste 1.5.3+13.

Avant : **5.17.0+71** (`pubspec.yaml`) : Pointage BL ouvert sur un seul terminal
à la fois (refus « Ce BL est déjà ouvert par X sur l'appareil Y depuis HH:MM. » avec Réessayer / Retour, signal toutes
les 20 s, lecture seule si un autre terminal plus ancien apparaît ; vérification impossible : pointage comme avant,
avis discret) avec les routes de présence existantes du serveur, et demande 88 au serveur (voir
`docs/NOTE_VERSION_5.17.0.md`). Aucune permission ni bibliothèque ajoutée. Prestige Pointage reste 1.5.3+13.

Avant : **5.16.0+70** (`pubspec.yaml`) : messagerie entre collègues (liste des
conversations, fil, nouveau message, pastille des non-lus dans l'accueil et l'écran de vente, bandeau des nouveaux
messages au premier plan), en mode compatible avec le serveur actuel (voir `docs/NOTE_VERSION_5.16.0.md`). Aucune
permission ni bibliothèque ajoutée. Prestige Pointage reste 1.5.3+13.

Avant : **5.15.1+69** (`pubspec.yaml`) : correction des PDF de pointage
(Pointage BL, Contrôle de réception) : un intertitre (« Écarts (n) », « Conformes (n) », « Non contrôlées (n) »,
« Emplacement : … ») ne reste plus seul en bas de page ; il passe à la page suivante avec la ligne de titres du tableau
et au moins ses 2 premières lignes (voir `docs/NOTE_VERSION_5.15.1.md`). Prestige Pointage reste 1.5.3+13.

Avant : **5.15.0+68** (`pubspec.yaml`) : rapports PDF du Pointage BL et du
Contrôle de réception avec les lignes en écart en premier (« Écarts (n) », puis « Conformes (n) », puis « Non
contrôlées (n) », ordre de l'écran dans chaque partie ; mode groupé : écarts toutes zones avec la colonne Zone, puis le
reste groupé par emplacement) ; Pointage BL ouvert en « Tous (Groupés) » (par emplacement) à chaque BL (voir
`docs/NOTE_VERSION_5.15.0.md`). Prestige Pointage reste 1.5.3+13.

Avant : **5.14.0+67** (`pubspec.yaml`) : rapports PDF de pointage (Pointage
BL, Contrôle de réception, Produits périmés) sobres et lisibles : noir et gris seulement (imprimables en noir et blanc),
en-tête avec bloc « Informations », synthèse (lignes, conformes, écarts en plus / en moins, totaux), tableau 9 pt à
en-tête répété, écarts signés en gras, pied « Page x / y » ; présentation seule, mêmes lignes et mêmes quantités (voir
`docs/NOTE_VERSION_5.14.0.md`). Prestige Pointage reste 1.5.3+13.

Avant : **5.13.0+66** (`pubspec.yaml`) : recherche « contient » (partie du
code ou du nom, sans casse ni accents, plusieurs mots) au Pointage BL, à la Réception BL et au Contrôle Livraison ;
réglage « Contient » par défaut pour les produits et les clients de la vente à crédit ; Mise à jour Emplacement et
Mise à jour EAN : message du serveur affiché en cas de refus (voir `docs/NOTE_VERSION_5.13.0.md`). Prestige Pointage
reste 1.5.3+13.

Avant : **5.12.0+65** (`pubspec.yaml`) : Mise à jour Emplacement, nouveau mode
« Par emplacement » (choisir l'emplacement, scanner ou chercher au clavier les produits, valider : mise à jour un par un,
erreurs gardées pour réessayer) ; mode existant corrigé (le champ emplacement du produit suivant accepte de nouveau la
saisie) ; « Tous » n'est plus proposé comme emplacement (voir `docs/NOTE_VERSION_5.12.0.md`). Prestige Pointage reste
1.5.3+13.

Avant : **5.11.0+64** (`pubspec.yaml`) : suggestion de réserve collectée au
terminal (après une quantité, la fenêtre passe d'elle-même au produit suivant non saisi ; douchette ; « n / total ») et
bouton « Valider la sortie » (Réserve → Rayon) / « Valider l'entrée » (Rayon → Réserve), « Traiter » si le sens est
inconnu ; vente / prévente : le nom ou le code complet tapé pendant une recherche en cours est de nouveau cherché (la
liste du début de saisie ne s'affiche plus) (voir `docs/NOTE_VERSION_5.11.0.md`). Prestige Pointage reste 1.5.3+13.

Avant : **5.10.0+63** (`pubspec.yaml`) : pointage BL et contrôle réserve :
quantité vendue (« -5 », rouge) et quantité entrée (« +3 », vert) à côté de la saisie du stock pointé, seulement si elles
ne sont pas nulles, depuis la référence du stock comparé (paramètre « Comparaison » Théorique / Machine) ; affichées
quand le serveur les donne (demande 81), rien ne change sinon ; ticket de prévente assurance / carnet avec le total de
la vente (gabarit local tant que le dessin du serveur ne le porte pas) (voir `docs/NOTE_VERSION_5.10.0.md`).
Prestige Pointage reste 1.5.3+13.

Avant : **5.9.0+62** (`pubspec.yaml`) : synchronisations des terminaux
(transmission du serveur du 05/12, protocole `synchronisationVersion` 1) : chaque opération mise en file hors ligne
garde l'officine où elle a été saisie et son heure de saisie ; envoyée seulement à cette officine (`X-Officine`,
`X-Saisie-Le`, `X-Officine-Nom`, `X-Appareil`), jamais bloquante pour les suivantes ; « non enregistrées, à reprendre à
la main » quand le serveur la juge trop ancienne ; état de la file annoncé à chaque connexion ; ancien serveur :
aucun changement (voir `docs/NOTE_VERSION_5.9.0.md`). Prestige Pointage reste 1.5.2+12 ; ensuite Prestige Pointage
1.5.3+13 (nouvelle icône) ne change pas Prestige Mobile 5.9.0+62.

Avant : **5.8.1+61** (`pubspec.yaml`) : écran de vente (panier) sur un téléphone
en paysage, sans débordement (zones qui défilent au-dessus du panier, total et boutons sur une ligne ; portrait et
tablette inchangés) (voir `docs/NOTE_VERSION_5.8.1.md`).
La même 5.8.1+61 est aussi envoyée sur iPhone (TestFlight, `com.dici.prestigemobile.v3`, voir
`docs/IOS_TESTFLIGHT_MOBILE.md`) : changement iOS et CI seulement, APK et fiche Sunmi inchangés.

Avant : **5.8.0+60** (`pubspec.yaml`) : contrôle d'une suggestion de réserve
par pointage (plan du serveur du 03/12, point 2 : réel compté par produit, écart au rapport, stock jamais ajusté ;
ancien contrôle gardé sur un serveur sans la route) et code partagé avec Prestige Pointage 1.5.0+10 (`X-Appareil`
sur `v1/rh/moi*`, « Mon pointage » : message du serveur tant que le téléphone n'est pas autorisé) (voir
`docs/NOTE_VERSION_5.8.0.md`).

Avant : **5.7.1+59** (`pubspec.yaml`) : code partagé avec Prestige Pointage
1.4.0+6 (connexion au design de Prestige Mobile, connexion automatique, adresse par défaut, hors réseau, sortie
momentanée, badge) ; rien ne change à l'écran de Prestige Mobile (voir `docs/NOTE_VERSION_5.7.1.md`).

Avant : **5.7.0+58** (`pubspec.yaml`) : retours du pharmacien du 30/11 : QR
des modes de règlement lus par leur adresse (serveur du 26/11), vue de validation finale avant l'envoi de la vente,
contrôle des BL réglé par le serveur quand il l'annonce (demande 75) ; Prestige Pointage 1.3.0+5 : téléphone de
l'employé (voir `docs/NOTE_VERSION_5.7.0.md`).

Avant : **5.6.1+57** (`pubspec.yaml`) : demandes 73 et 74 livrées par le serveur
(`936be80`) : refus « heure du serveur fausse » avec le message propre aux applications (`msgAppli`, sinon `msg`),
emplacements de la réserve lus sous les noms livrés ; Prestige Pointage 1.2.1+4 (voir `docs/NOTE_VERSION_5.6.1.md`).

Avant : **5.6.0+56** (`pubspec.yaml`) : retours du pharmacien du 29/11 : QR
configuré du mobile money de nouveau visible à l'encaissement (amené à l'écran, QR de la connexion si la lecture
échoue), emplacement de la réserve affiché dès que le serveur l'envoie (demande 74), contrôle des suggestions de
réserve traitées comme sur le web (voir `docs/NOTE_VERSION_5.6.0.md`).

Avant : **5.5.0+55** (`pubspec.yaml`) : heure du serveur fausse (transmission
du serveur du 24/11, `plan/24112026`) : refus HTTP 423 affiché avec le message du serveur (jamais « injoignable »),
aucune relance, ventes / stock / pointages en file gardés puis envoyés une fois après la correction (même clé), bandeau
« Heure du serveur fausse » à la connexion (après un refus constaté) ; Prestige Pointage 1.2.0+3 (voir `docs/NOTE_VERSION_5.5.0.md`).

Avant : **5.4.0+54** : retours du pharmacien (SUNMI V3) :
2e ticket des ventes à crédit rétabli (question « Ticket suivant (2/2) » après le 1er ticket, nombre de tickets
respecté quand le serveur dessine le ticket), « Réédition des ventes » (ventes de ce terminal, jour, type, n° de
ticket, réimpression avec le nombre d'exemplaires), « Contraste d'impression » renforcé par défaut (textes fins du
ticket épaissis, noir pur) ; Prestige Pointage inchangée (1.1.0+2) (voir `docs/NOTE_VERSION_5.4.0.md`).

Avant : **5.3.0+53** : pointage sur un terminal sans le
service d'empreinte Sunmi (SUNMI V3, Android 13) : bandeau « badge ou code personnel » au lieu du diagnostic technique,
réglage « Confirmer le pointage par empreinte » (désactivé par défaut), anciens terminaux Sunmi inchangés ; Prestige
Pointage 1.1.0+2 (voir `docs/NOTE_VERSION_5.3.0.md`).

Avant : **5.2.0+52** : présentation de l'accueil au choix
dans Réglages › Apparence › Accueil : « Actuelle » (par défaut, inchangée), « Metro mosaïque », « Metro bandes »,
enregistrée sur l'appareil et appliquée tout de suite (voir `docs/NOTE_VERSION_5.2.0.md`).

Avant : **5.1.0+51** : retours du pharmacien du 20/11 :
texte tapé repris dans la liste des résultats de la vente (focus, clavier ouvert, filtre par mots, recherche
serveur), fenêtre de quantité « NOM · CIP » lisible clavier ouvert, premier ticket imprimé sur Sunmi (service
d'impression lié au démarrage, connexion réelle attendue), « Préparation du ticket… », taux des organismes plafonnés
à 100 % comme le web, Analyse article sans attente du lot de la saisie (voir `docs/NOTE_VERSION_5.1.0.md`).

Avant : **5.0.1+50** : icônes du lanceur sans cadre, comme
les anciennes (PNG transparents, plus d'icône adaptative ni ronde), version de l'APK lue directement dans
`pubspec.yaml` par Gradle (build depuis Android Studio) et APK nommé `PrestigeMobileV3-release-<version>.apk` (voir
`docs/NOTE_VERSION_5.0.1.md`).

Avant : **5.0.0+49** : **Prestige Mobile V3**, NOUVELLE
application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 », icône avec le badge « V3 »), même fonctionnement que
la 4.15.2+48 (voir `docs/NOTE_VERSION_5.0.0.md`). Elle est publiée sur une **nouvelle fiche** du magasin Sunmi : aucune
version n'y a encore été publiée, la première sera 5.0.0+49. Les règles ci-dessous s'appliquent à cette nouvelle
fiche (versionCode 49 et suivants : jamais en dessous de ceux déjà utilisés par ce projet).

L'**ancienne fiche** (`com.dici.prestige_vente_app`, « Prestige Mobile ») garde la version déjà en ligne : rien n'y est
republié. Pour information : dernier commit construit avec l'ancien identifiant
`48528e8647bc3819f9e461933e210e630579b465` (4.15.2+48).

**Prestige Pointage** (pointage de l'employé sur son téléphone depuis 1.4.2 ; borne sans compte de 1.0.0 à 1.4.1,
`com.dici.prestigepointage`, même dépôt, saveur Android `pointage`) a sa **propre** version, dans `android/app/prestigepointage-version.properties` (`nomVersion`,
`codeVersion`) : **1.0.0+1** (voir `docs/prestigepointage/NOTE_VERSION_1.0.0.md`). Mêmes règles 2 et 3 que ci-dessous,
appliquées à ce fichier ; elle ne change jamais la version de Prestige Mobile (`pubspec.yaml`). Version en préparation :
**1.5.3+13** (nouvelle icône dans le style de Prestige Mobile V3 : boule vert sarcelle en relief, horloge blanche,
pastille ambre cochée ; envoi TestFlight vers le groupe externe avec soumission à la vérification bêta) ; seule la
saveur `pointage` change (icônes, aucun code Dart modifié ; voir `docs/prestigepointage/NOTE_VERSION_1.5.3.md`) ;
Prestige Mobile 5.9.0+62 ne change pas. Avant : **1.5.2+12** (mention « Badge pas encore imprimé » sous le code d'un badge jamais imprimé sur le web, demande 79) ;
seule la saveur `pointage` change (aucun code partagé modifié ; voir `docs/prestigepointage/NOTE_VERSION_1.5.2.md`) ;
Prestige Mobile 5.8.0+60 ne change pas ; Prestige Mobile 5.8.1+61 (vente en paysage) ne la change pas. Avant : **1.5.1+11** (« Nouvelle demande » toujours visible, phrase claire si le serveur n'a pas encore les demandes RH ;
envoi iPhone : Xcode 27 dès que l'image GitHub l'a, sinon Xcode 26 avec avertissement) ; seule la saveur `pointage` change (aucun code partagé modifié ; voir
`docs/prestigepointage/NOTE_VERSION_1.5.1.md`) ; Prestige Mobile 5.8.0+60 ne change pas. Avant : **1.5.0+10**
(appareil autorisé à pointer et demandes RH, plan du serveur du 03/12, point 21 ; après 1.4.3+9 : empreintes de
l'ancienne borne effacées) ; code partagé modifié : livrée avec Prestige Mobile **5.8.0+60** (voir
`docs/prestigepointage/NOTE_VERSION_1.5.0.md`).

## Les 3 règles (permanentes)

1. **Une seule source : `pubspec.yaml`** (`version: X.Y.Z+N`). Gradle la reprend
   (5.0.1 : lue directement dans `pubspec.yaml` par `android/app/build.gradle.kts`, `versionPubspec`, même depuis
   Android Studio sans commande flutter ; `flutter.versionCode` / `flutter.versionName` en repli seulement),
   **aucun numéro en dur** (ni dans Gradle, ni dans le code : l'application lit sa version à l'exécution avec
   `package_info_plus`, voir `lib/version_app.dart`).
2. **X.Y.Z jamais inférieur** (comparaison nombre par nombre : 3.10.0 > 3.9.9) à la dernière version publiée sur
   Sunmi ; **+N strictement supérieur** au versionCode publié (sinon le magasin refuse la mise à jour).
3. **Chaque livraison augmente +N d'au moins 1** (même pour un APK de test remis à une pharmacie).

## Marche à suivre à chaque publication sur Sunmi

1. Avant de construire : augmenter `version:` dans `pubspec.yaml` (au moins +1 sur N ; X.Y.Z selon les nouveautés).
2. Construire l'APK (`flutter build apk --release`, ou télécharger l'artefact de la CI) et vérifier la version
   affichée en bas de l'écran de connexion et dans les Réglages (« Version X.Y.Z+N »).
3. Après la publication sur le magasin Sunmi : **mettre à jour ce fichier** — ajouter la ligne en haut du tableau
   (version, versionCode, date) et remplacer `minimum_sunmi:` par la version publiée.
4. Lancer `flutter test test/version_sunmi_test.dart` : il échoue si `pubspec.yaml` n'est pas au-dessus de
   `minimum_sunmi`, si N n'est pas strictement supérieur, si le format `X.Y.Z+N` manque ou si Gradle contient un
   `versionCode` / `versionName` en dur. La livraison suivante devra donc d'abord augmenter N.
