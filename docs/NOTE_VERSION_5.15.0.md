# Prestige Mobile V3 5.15.0+68 : écarts en premier dans le PDF, BL ouvert en « groupé »

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.14.0+67. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : demandes du pharmacien :

> 1. « Mets les écarts en premier dans le PDF »
> 2. « À l'ouverture d'un BL, qu'il soit groupé par défaut (emplacement) au lieu de le choisir à chaque fois »

## 1. Écarts en premier dans le PDF

Rapports concernés (`lib/services/pdf_service.dart`) : **Pointage BL** (`generateAndPrintBlReport`, bouton Imprimer de
`lib/screens/bl_control/bl_report_screen.dart`) et **Contrôle Réception › Rapport & Supervision**
(`generateAndPrintReceptionReport`, `lib/screens/reception_control/reception_report_screen.dart`). Le rapport des
produits périmés n'est pas concerné (inchangé).

**Avant (5.14.0).** Les lignes suivaient l'ordre de l'écran ; les écarts n'étaient repérables que par le gras et le
signe.

**Après.** Le tableau est en trois parties, dans cet ordre, chacune précédée d'un intertitre noir avec son nombre de
lignes :

1. **« Écarts (n) »** : lignes contrôlées dont l'écart est différent de 0 (en plus ou en moins) ;
2. **« Conformes (n) »** : lignes contrôlées sans écart ;
3. **« Non contrôlées (n) »** : lignes non comptées (pointage BL : sans quantité comptée ; réception : reçu = 0).

Une partie vide n'est pas imprimée (ex. filtre « Avec écart » : seule la partie « Écarts »). Dans chaque partie,
**l'ordre de l'écran est gardé** (répartition stable, aucun nouveau tri) : ordre de la liste affichée, ou emplacement
puis nom en mode groupé.

**Mode « Tous (Groupés) » (par emplacement).** Présentation retenue :

- **Écarts en tête, toutes zones confondues**, intertitre « Écarts (n) · toutes zones », **avec la colonne Zone**
  (triés par emplacement puis nom, comme à l'écran) : le pharmacien voit d'un coup d'œil tout ce qui ne va pas, sans
  parcourir chaque zone, et la colonne Zone dit où aller vérifier ;
- puis **« Conformes (n) »** et **« Non contrôlées (n) »**, chacune **groupée par emplacement comme avant**
  (sous-intertitre « Emplacement : RAYON A · 9 lignes », sans colonne Zone) : la liste des non contrôlées reste
  organisée par rayon pour aller les compter.

Raisons : un seul bloc d'écarts est plus lisible que des écarts éparpillés en tête de chaque zone ; garder le
regroupement par zone pour le reste conserve l'usage « tournée des rayons ». Avec la colonne Zone, la désignation du
pointage BL garderait moins de 200 pt en portrait : le rapport groupé passe alors en **paysage**, comme le rapport non
groupé (règle de la 5.14.0, inchangée). Réception : portrait.

**Inchangé** : mêmes lignes (chacune une seule fois), mêmes quantités, même écart (compté - stock Théorique ou Machine ;
réception : reçu - quantité du BL), même bloc de synthèse et mêmes totaux, même style noir et gris (les intertitres
sont noirs / gris, aucune couleur), même impression (`Printing.layoutPdf`), même nom de fichier.

La légende sous la synthèse ajoute une ligne : « Lignes classées : écarts d'abord, puis conformes, puis non
contrôlées (ordre de l'écran dans chaque partie). » ; en mode groupé : « Lignes classées : écarts d'abord, toutes
zones confondues (colonne Zone), puis conformes et non contrôlées groupées par emplacement (emplacement puis nom). »

Code : `PartieRapport` (écarts, conformes, non contrôlées), `partiesRapport` / `ordreRapport` (répartition stable),
`PdfService._parties` (intertitres et tableaux), `PdfStyle.intertitrePartie` / `PdfStyle.sousIntertitre`.

## 2. Pointage BL ouvert en « Tous (Groupés) »

Écran : `lib/screens/bl_control/bl_detail_screen.dart` (ouvert depuis la liste des BL), sélecteur « Emplacement » :
« Aucun (Liste plate) », « Tous (Groupés) », ou un emplacement.

| Écran | Avant | Après |
|---|---|---|
| Pointage BL › détail du BL | « Aucun (Liste plate) » à chaque ouverture : il fallait choisir « Tous (Groupés) » | **« Tous (Groupés) »** à chaque ouverture (lignes sous le nom de leur emplacement, puis par nom) |
| Contrôle Réception › comptage (`reception_detail_screen.dart`) | déjà « Toutes, groupées par zone » par défaut | inchangé |
| Contrôle Réception › Rapport & Supervision | déjà « Tous (Groupés) » par défaut | inchangé |
| Contrôle Livraison › détail | pas de regroupement par emplacement (les lignes de commande n'ont pas d'emplacement) | sans objet, inchangé |

Aucune préférence n'existait dans le code (le choix était un état de l'écran) : la solution la plus simple est gardée.
Un autre choix fait pendant le BL vaut **pour ce BL** (tant que l'écran est ouvert, rapport compris) ; **au BL suivant**
(ou au même BL rouvert), l'écran repart en « Tous (Groupés) ». Rien n'est enregistré sur l'appareil.

**Rapport ouvert depuis ce BL** : le bouton « Rapport » transmet l'affichage en cours ; par défaut le filtre du PDF est
donc « Tous (Groupés) - … » et le PDF est groupé par emplacement (avec les écarts en tête, voir 1).

Aucune demande au serveur.

## Tests

Nouveaux (données fictives) :
- `pdf_ordre_5150` (unitaires) : répartition stable ; texte des PDF produits (60 lignes, Théorique et Machine,
  réception) : « Écarts (n) » puis « Conformes (n) » puis « Non contrôlées (n) », ordre de l'écran dans chaque partie,
  chaque ligne une seule fois, synthèse et totaux inchangés ; mode groupé : écarts toutes zones avec la colonne Zone
  puis conformes / non contrôlées par emplacement ; filtres à une seule partie ; périmés sans parties ; couleurs r = g = b ;
  **échoue sur la 5.14.0** ;
- `bl_groupe_5150` (écrans, présentations A, B, C) : BL ouvert depuis la liste en « Tous (Groupés) » (en-têtes
  d'emplacement, ordre emplacement puis nom), rapport ouvert avec le filtre « Tous (Groupés) », passage en liste plate
  gardé pour ce BL, BL suivant et BL rouvert de nouveau groupés ; **échoue sur la 5.14.0** ;
- `garde_5150` (non-régression).

Adaptés : `pdf_pointage_5140` (le test « même ordre que l'écran » vérifie maintenant le nouvel ordre, toujours mêmes
lignes et mêmes quantités) ; gardes de version (« puis 5.15.0+68 »), `v501_version_gradle`.
