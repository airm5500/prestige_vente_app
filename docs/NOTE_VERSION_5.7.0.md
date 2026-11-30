# Prestige Mobile V3 5.7.0+58 : retours du pharmacien du 30/11 (QR des modes, validation finale, contrôle des BL)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.6.1+57. Aucune nouvelle
permission, aucune bibliothèque ajoutée. Prestige Pointage 1.3.0+5 (téléphone de l'employé, voir
`docs/prestigepointage/NOTE_VERSION_1.3.0.md`). Serveur de référence : `integration/recette-2026-10-29` (`ffd9934`).

## 1. QR des modes de règlement : régression due au serveur du 26/11

**Constat du pharmacien :** plus de QR après le choix du mode ; « Paramètres › Aperçu des QR codes » : aucun mode n'a
son QR, alors qu'ils sont configurés et visibles sur le web.

**Cause.** Journal support du 26/11 (J26-7), commit serveur `56e0e1c` (26/11), fusionné dans `plan/24112026`
(`ec9bdfa`, 26/11) puis dans l'intégration (`3bcae89`, 28/11) : `GET v1/modereglement/all` ne porte plus les octets
de l'image (`qrCode`, jusqu'à 5,7 Mo de JSON) mais `qrCodeUrl` = `../api/v1/modereglement/{id du mode}/qrcode?v=<taille>`
(null sans QR) ; l'image est servie par `GET v1/modereglement/{id}/qrcode` (`image/png`, cache privé 24 h, 404 sans
image, 401 sans session). Le web (`ModeReglementGrid.js`) a été adapté, pas les applications : elles ne lisaient que
`qrCode`, donc plus aucun QR nulle part (vente, assurance, aperçu, anciens écrans).

**Ce que la 5.6.0 avait fait, et pourquoi cela ne suffisait pas.** La 5.6.0 (29/11) avait amené le QR à l'écran au
choix du mode (il tombait sous la barre « VALIDER » sur un Sunmi 360 dp), cherché le QR par type de règlement puis par
id du mode, et repris la liste lue à la connexion si celle de l'écran échouait. Son analyse avait lu la branche
serveur `plan/24112026` dans un état ANTÉRIEUR à la fusion du 26/11 : elle supposait toujours les octets dans la
liste. Avec le serveur du 28/11, il n'y avait plus d'image à afficher.

**Correction** (`lib/api/qr_images_modes.dart`, `lib/api/models/payment_method_qr.dart`) : les deux formes sont lues
(octets de l'ancien serveur ; adresse du nouveau). L'adresse relative « ../api/v1/… » est ramenée à la racine de
l'API de l'application et lue avec le client de la session (mêmes cookies, mêmes intercepteurs) ; adresse inattendue :
route de l'image par l'id du mode. Lectures en parallèle (3 au plus), attente bornée (20 s), image reconnue à sa
signature (jamais une page de proxy ou une réponse tronquée), cache en mémoire par (serveur, mode, `v`) : une image
lue une fois par session ; 404 = pas de QR ; panne = relue à la lecture suivante. Jamais d'octet ni d'adresse au
journal. Vaut pour l'ancienne interface et l'aperçu (`SaleProvider`), la nouvelle (vente comptant, assurance) ;
l'aperçu des QR relit la liste à l'ouverture et suit les images qui arrivent.

## 2. Vue de validation finale rétablie

**Constat :** « au clic sur PAIEMENT REÇU — VALIDER, la vente est validée directement, alors qu'avant on avait une vue
de validation finale qui affichait le QR (ou pas) et on pouvait encore revenir ».

**Historique.** La dernière version publiée sur le magasin Sunmi est la 3.3.1 (anciens écrans) : choix du mode →
(espèces : montant reçu) → « Confirmation de Paiement » (mode, montant net, QR « Scanner pour payer » ou « Veuillez
confirmer l'encaissement », RETOUR / VALIDER) — `lib/screens/pre_vente/tabs/vente_tab.dart`, toujours présent. Les
nouveaux écrans de vente sont devenus l'interface par défaut le 10/10 (`cfba1fe`) ; leur première forme (`963fcb6`)
gardait cette confirmation, remplacée le même jour par l'encaissement sur une page (`804693a`), qui envoyait la
clôture dès le bouton. Prestige Mobile V3 (5.0.0, nouvelle application, réglages neufs) a mis ces écrans entre les
mains du pharmacien.

**Correction** (`lib/ventes/common/validation_finale.dart`, `lib/ventes/prevente/encaissement_page.dart`) : le bouton
de la page (« PAIEMENT REÇU — VALIDER », « VALIDER L'ENCAISSEMENT », « ENCAISSER EN ESPÈCES (PROVISOIRE) ») ouvre la
vue de validation finale : total, mode(s), QR du mode en grand s'il est configuré (sinon « Aucun QR configuré pour ce
mode »), espèces : reçu et monnaie ; « RETOUR » ramène à la page intacte, « VALIDER LA VENTE » envoie la clôture.
Rien n'est envoyé avant. **Espèces comprises**, comme la 3.3.1 (sa confirmation venait aussi après le montant reçu).
Vaut pour la vente comptant, l'encaissement d'une prévente, la part client de l'assurance, le paiement en deux modes
(chaque part, QR des modes qui en ont un) et l'encaissement hors ligne. Sans vue : paiement par l'agrégateur B3 (déjà
confirmé par le serveur, `lib/paiements` inchangé), prévente déjà payée par mobile money (demande 62) et « RÉESSAYER »
après une panne. La Vente Carnet n'encaisse pas : rien à changer.

## 3. Contrôle des BL : réglages communs (demande 75)

« Comparaison stock BL », « Modifier le contrôle livraison » et « Modifier le pointage BL » étaient des réglages de
chaque terminal ; rien d'équivalent sur le serveur. Demande 75 (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`) :
paramètre `KEY_BL_COMPARAISON_STOCK` servi par `GET v1/reception/parametres` (`comparaisonStockBl`,
`controleBlCentralise: true`), privilèges `P_BL_MODIFIER_CONTROLE_LIVRAISON` et `P_BL_MODIFIER_POINTAGE` (vérifiés sur
les deux routes `checked-quantities`). Côté application (`lib/reception/controle_bl_serveur.dart`), tolérant :
capacité présente → la comparaison suit le serveur et les deux « Modifier » suivent les droits du profil (dès qu'ils
sont lus), réglages affichés en lecture seule « Défini sur le serveur » (nouveaux et anciens réglages) ; refus 403 :
message du serveur tel quel ; ancien serveur, panne, droits pas encore lus : réglages du terminal inchangés, aucun
droit retiré. Réponse du serveur reçue le 30/11 (contrat confirmé, code pas encore publié) : avec le droit, les deux routes
répondent **202 sans corps** ; le contrôle livraison (`postCheckedQuantity`) ne comptait que 200 comme un succès et
annonçait « quantité non enregistrée » sur un 202 : corrigé (200 ou 202, comme le pointage BL). Droits lus à la
connexion : un changement sur le web vaut à la connexion suivante (« relu à la connexion »). Lecture à l'ouverture des écrans de contrôle (BL, livraison) et des réglages Stock (une fois par minute
au plus) : la connexion ne fait aucune requête de plus.

## 4. Tests

`qr_adresse_570` (unitaires + intégration, vrai HTTP), `validation_finale_570` (écrans, trois tailles, aperçu des QR),
`controle_bl_570`, `prestigepointage/pointage_employe_e2e`, `garde_570`, `ergonomie_570`,
`performance/qr_adresse_570_perf`, `reseau/qr_adresse_570_reseau` ; les parcours de vente existants valident la vue
finale (`test/outils/validation_finale_outil.dart`) ; le faux serveur sert des octets (`ReponseLocale` avec
`Uint8List`).
