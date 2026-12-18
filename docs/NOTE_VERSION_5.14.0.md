# Prestige Mobile V3 5.14.0+67 : rapports PDF de pointage sobres et lisibles

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.13.0+66. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : retour du pharmacien du 18/12/2026 :

> « PDF généré pour les rapports de pointage : trop de couleurs, et pas très ergonomique. »

## 1. Rapports couverts

| Écran | Bouton | Méthode (`lib/services/pdf_service.dart`) | Fichier |
|---|---|---|---|
| Pointage BL › rapport du BL (`lib/screens/bl_control/bl_report_screen.dart`) | Imprimer | `generateAndPrintBlReport` (construit par `construireRapportBl`) | `Pointage_BL_<n° BL>_<aaaammjj>.pdf` |
| Contrôle Réception › Rapport & Supervision (`lib/screens/reception_control/reception_report_screen.dart`) | Imprimer PDF | `generateAndPrintReceptionReport` (`construireRapportReception`) | `Controle_reception_<n° BL>_<aaaammjj>.pdf` |
| Produits périmés › Recherche (`lib/screens/perimes/tabs/recherche_perimes_tab.dart`) | Imprimer | `generateAndPrintPerimesReport` (`construireRapportPerimes`), harmonisé au même style | `Perimes_<aaaammjj>.pdf` |

Le contrôle de la réserve (pointage d'une suggestion), le Contrôle Livraison et la Réception BL n'ont pas de rapport
PDF. Le bon d'ajustement (`pdf_ajustement_service.dart`), les rapports hors ligne (`rapports_hl.dart`), le journal, les
proformas et les paiements mobiles ne sont pas des rapports de pointage : inchangés.

Style commun : **`lib/services/pdf_style.dart`** (couleurs, tailles, marges, bloc « Informations », synthèse, tableau,
en-tête et pied de page, nom de fichier, texte imprimable).

## 2. Ce qui change à l'impression

**Avant.** Bandeau d'en-tête de tableau bleu, texte blanc (rouge pour les périmés) ; filtre en italique bleu ; « **
Comparé au stock : … ** » en gras rouge ; écarts en rouge ; texte du tableau en 7 pt, en-têtes en 8 pt (« Avant »,
« Entrée », « Mach. » coupés sur deux lignes) ; lignes contrôlées en gras ; pas de numéro de page ; apostrophe
typographique et tiret long des désignations remplacés par un carré vide.

**Après.**

- **Noir et gris uniquement** (imprimable en noir et blanc) : en-tête de tableau gris clair, texte noir gras ; filets
  fins ; une ligne sur deux en gris très léger. Plus aucun bleu ni rouge. Un écart se lit par son **signe** (« +3 »,
  « -5 ») et par le **gras** de toute la ligne, jamais par la couleur.
- **En-tête du document** : titre (« Rapport de pointage BL », « Rapport de contrôle de réception », « Rapport des
  produits périmés ») puis bloc « Informations » : officine et utilisateur connectés (s'ils sont connus), n° du BL,
  grossiste, date du BL, date et heure d'édition, filtre appliqué, stock comparé (« Théorique (avant + entrée) » ou
  « Machine (stock actuel) ») — en texte normal.
- **Bloc de synthèse** en haut : lignes, contrôlées, conformes, en écart (en plus / en moins), non contrôlées ; totaux :
  quantité entrée (reçu + UG) ou quantité du BL, quantité comptée / reçue, écarts en plus, en moins, écart net.
  Périmés : lignes, quantité, valeurs achat et vente. Une légende rappelle le calcul de l'écart.
- **Tableau** : colonnes inchangées (Pointage BL : CIP, Désignation, Zone, Avant, Entrée, Machine, Compté, Écart ;
  réception : CIP, Désignation, Zone, Qté BL, Reçu, Écart ; périmés : CIP, Désignation, Lot, Date pér., Qté, Statut),
  intitulés complets ; police **9 pt** (8 pt seulement pour les libellés secondaires et le pied de page) ; nombres
  alignés à droite ; largeurs définies, la désignation prend la place restante et **passe à la ligne** ; « - » :
  ligne non contrôlée.
- **Pagination** : en-tête du tableau répété sur chaque page, rappel du document en haut des pages suivantes, pied
  « Rapport … · BL n° … » / « Édité le jj/mm/aaaa à hh:mm · Page x / y » sur chaque page ; marges A4 d'environ 1 cm.
- **Orientation** : portrait, sauf quand la désignation garderait moins de 200 pt (Pointage BL avec la colonne Zone,
  8 colonnes) : paysage.
- **Nom du fichier** proposé au partage : `Pointage_BL_<n°>_<aaaammjj>.pdf` (sans donnée de client).
- Police standard (Latin-1) : apostrophe typographique, tirets, points de suspension, « œ », espace fine des montants…
  remplacés par leur équivalent simple au lieu d'un carré vide.

## 3. Ce qui ne change pas

- **Données et calculs** : mêmes lignes (celles du filtre choisi à l'écran), mêmes quantités, même écart (pointage BL :
  compté - stock Théorique ou Machine selon le paramètre ; réception : reçu - quantité du BL, ligne contrôlée si reçu >
  0), même mode « groupé par emplacement ».
- **Ordre des lignes** : celui de l'écran (pointage BL : liste affichée, filtrée par emplacement / statut ; réception :
  tri de l'écran par nom, ou par emplacement puis nom en mode groupé). Les lignes en écart ne sont **pas** remontées :
  l'utilisateur dispose déjà du filtre « Avec écart » (pointage BL) / « Écarts » (réception) pour un rapport des seuls
  écarts, l'ordre suit celui du rayon / de l'écran pour le contrôle physique, et le bloc de synthèse donne d'emblée le
  nombre de lignes en écart ; elles se repèrent dans le tableau par le gras et le signe.
- **Impression / partage** : même service (`Printing.layoutPdf`), un seul envoi par appui, même bouton, même anti double
  appui, mêmes messages d'erreur.
- Indicateurs 5.10.0 (quantités vendue / entrée) : affichés à l'écran du pointage, ils ne figuraient pas dans le rapport
  PDF et n'y sont pas ajoutés (présentation seule).

Aucune demande au serveur.

## Tests

Nouveaux (données fictives : `test/outils/pdf_pointage_fictif.dart`, 3 et 60 lignes, désignation très longue) :
- `pdf_pointage_5140` (unitaires) : PDF produits non compressés — toute couleur a r = g = b, police ≥ 8 pt et corps
  9 pt, en-tête du tableau et « Page x / y » / date d'édition sur chaque page, informations et synthèse, désignation
  très longue entière, mêmes lignes dans le même ordre et mêmes quantités qu'avec les formules de la 5.13.0 (Théorique
  et Machine, réception), un seul envoi à l'impression avec le nom lisible, aucune `PdfColors` colorée dans le code ;
  **échoue sur la 5.13.0** ;
- `garde_5140` (non-régression).

Adaptés : gardes de version (`v501_version_gradle`, `v3_identite`, `garde_580`, `garde_581`, `garde_590`,
`garde_5100`, `garde_5110`, `garde_5120`, `garde_5130`, gardes de Prestige Pointage, `ios_mobile_testflight_garde`).
