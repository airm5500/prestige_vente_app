# Prestige Mobile V3 5.15.1+69 : intertitres des PDF de pointage jamais seuls en bas de page

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.15.0+68. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucune route serveur nouvelle. Prestige Pointage reste en 1.5.3+13.

Source : défaut signalé par le pharmacien sur les PDF de la 5.15.0 (mode groupé par emplacement) : un intertitre
restait seul en bas de page avec la ligne de titres du tableau, sans aucune ligne, ses lignes partant sur la page
suivante.

## Rapports concernés

`lib/services/pdf_service.dart` : **Pointage BL** (`generateAndPrintBlReport`) et **Contrôle de réception**
(`generateAndPrintReceptionReport`), en mode groupé (« Écarts (n) · toutes zones », puis « Conformes (n) » et « Non
contrôlées (n) » groupés par emplacement « Emplacement : RAYON A · 9 lignes ») comme en mode liste (intertitres de
partie). Le rapport des **produits périmés** n'a pas d'intertitre (un seul tableau sous la synthèse, toujours en page
1) : il n'avait pas le défaut, il est inchangé (vérifié par le test).

## Cause

Le paquet `pdf` (pw.MultiPage) découpe un tableau (pw.Table) ligne par ligne et pose sa ligne de titres même quand
aucune ligne de données ne tient après elle en bas de page. L'intertitre était un widget séparé, posé avant le tableau
sans rien savoir de lui : s'il restait juste la place de l'intertitre (ou de l'intertitre et des titres), ils restaient
seuls en bas de page.

## Correction

Chaque intertitre forme maintenant **un bloc avec son tableau** (`PdfStyle.blocTableau`, widget `BlocTableauPdf` dans
`lib/services/pdf_style.dart`) :

- le **premier morceau** du bloc (intertitre de partie s'il ouvre la partie, intertitre d'emplacement, ligne de titres
  et au moins les **2 premières lignes** du groupe, 1 s'il n'en a qu'une) est **inséparable** : s'il ne tient pas en
  bas de page, rien n'est posé et **tout le bloc passe à la page suivante** ;
- la suite du tableau se découpe comme avant, **ligne de titres répétée** en haut de chaque page ; le pied
  « Édité le … · Page x / y » est inchangé.

Pourquoi cette solution : les hauteurs sont celles de la **mise en page réelle** (désignations longues sur 2 ou 3
lignes comprises), pas un calcul approché ; le bloc est un widget « à cheval sur plusieurs pages » du paquet `pdf`
(il contient le tableau et en reprend l'état de découpage d'une page à l'autre), si bien que chaque ligne est posée une
seule fois, dans l'ordre. Garde-fou : un bloc renvoyé à une page neuve y est toujours posé (pas de boucle, même si une
tête dépassait une page entière, cas impossible avec nos intertitres).

**Inchangé** : mêmes lignes, même ordre et même contenu qu'en 5.15.0 (écarts, conformes, non contrôlées ; ordre de
l'écran dans chaque partie ; regroupement par emplacement), même synthèse et mêmes totaux, même légende, même style
noir et gris (aucune couleur ajoutée), même format (portrait / paysage), même impression et même nom de fichier.

Aucune demande au serveur.

## Tests

Nouveaux (données fictives) :
- `pdf_sauts_page_5151` (unitaires) : Pointage BL et Contrôle de réception, **1 à 80 lignes**, 4 répartitions (1, 2,
  3 et 7 emplacements, nom d'emplacement long, désignations longues plus ou moins fréquentes, lignes « Sans
  Emplacement »), modes groupé et liste ; texte de chaque PDF lu **page par page** : aucune page ne se termine par un
  intertitre ou une ligne de titres, tout intertitre est suivi sur sa page des titres puis d'au moins min(2, n) lignes,
  une ligne de titres répétée est suivie d'au moins une ligne ; lignes identiques à la 5.15.0 (chacune une fois, même
  ordre) ; bloc seul posé tous les 3 pt de la page (groupes de 1 à 4 lignes) ; tête plus haute qu'une page sans boucle
  ni ligne perdue ; périmés (un seul tableau, titres jamais seuls) ; **échoue sur la 5.15.0** ;
- `garde_5151` (non-régression).

Adaptés : gardes de version (« puis 5.15.1+69 »), `v501_version_gradle`.
