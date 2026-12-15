# Prestige Pointage 1.5.3+13 — nouvelle icône (style Prestige Mobile V3) et lien public TestFlight

Même identifiant (`com.dici.prestigepointage`), même nom, aucune nouvelle permission, aucune bibliothèque ajoutée,
**aucun code Dart modifié**. Prestige Mobile V3 reste 5.9.0+62 (son icône ne change pas), PrestigePOS inchangé.

## Nouvelle icône

Dessinée dans le même style que l'icône de Prestige Mobile V3 (`assets/icon/icon_v3.png`) pour que les deux
applications se reconnaissent côte à côte, en gardant la couleur de Prestige Pointage :

- **boule vert sarcelle brillante en relief** (disque 3D : tranche plus sombre vers le bas à gauche, dégradé radial
  éclairé en haut à gauche, reflet, ombre portée douce) — Prestige Mobile V3 : boule bleue ;
- **horloge blanche en relief** au centre (cadran et aiguilles « L », même rendu gonflé et ombré que le chariot de V3) ;
- **pastille ambre cochée** en haut à droite, bordée de blanc (à la place du badge vert « V3 »), reprise de l'ancienne
  icône de Prestige Pointage.

Lisible à 48 px (horloge et coche nettes). Fichiers :

- Android (`android/app/src/pointage/res`) : `launcher_icon.png` et `launcher_icon_round.png` (transparents, 48 à
  192 px), `launcher_icon_foreground.png` (icône adaptative Android 8+ : tout le dessin dans le cercle de sécurité de
  66 dp sur 108 dp) ; fond adaptatif **blanc** (`@color/launcher_icon_background` = `#FFFFFF`, comme l'icône iOS et
  comme le rendu de l'icône de Prestige Mobile V3 sur les lanceurs) ;
- iPhone : `ios/Runner/Assets.xcassets/AppIconPointage.appiconset/Icon-Pointage-1024.png`, 1024 × 1024, **RGB sans
  canal alpha** (l'App Store refuse la transparence), dessin à 86 % sur fond blanc plein cadre (comme `AppIconMobile`) ;
- `assets/icon/icon_pointage.png` (512 px, transparent) pour la documentation et les fiches des magasins (non
  embarquée dans l'application) ;
- générateur : `python3 tool/icone_prestigepointage.py` (Pillow ; dessin à 2048 px puis réduction LANCZOS), qui
  remplace `tool/icone_prestigepointage.dart` (ancienne icône plate).

## iPhone (TestFlight) : testeurs externes et lien public

L'envoi de 1.5.2 (run 47466270466, build 12.6) est arrivé dans TestFlight mais n'était pas visible dans le lien public :
aucun groupe n'était donné au workflow, et un groupe **externe** exige en plus que le build soit **soumis à la
vérification bêta d'Apple** puis approuvé. Désormais (`.github/workflows/testflight-pointage.yml` et
`testflight-mobile.yml`, script `.github/scripts/testflight_groupe.py`) :

- groupe donné par le champ « groupe » de Run workflow, sinon par une ligne facultative `groupe: <nom>` du fichier de
  demande (`ios/DEMANDE_TESTFLIGHT_POINTAGE`), sinon par la variable de dépôt `TESTFLIGHT_GROUP` ; nom validé
  (lettres, chiffres, espaces, tirets, 1 à 64 caractères), jamais interpolé dans une commande ;
- après le traitement du build : ajout au groupe, puis, pour un groupe externe, soumission à la vérification bêta
  (`betaAppReviewSubmissions`) ; « déjà soumis » (job vert), « Informations de test manquantes » et « Groupe
  introuvable » (erreurs claires, en français) ; sans groupe : notice « testeurs internes seulement » (job vert).

Mode d'emploi : `docs/prestigepointage/IOS_TESTFLIGHT.md`, section « Testeurs externes et lien public ».

## Tests

Nouveau : `pointage_153_garde` (version 1.5.3+13, Prestige Mobile 5.9.0+62 inchangée, note ; icône iOS 1024 × 1024
sans canal alpha et opaque ; icônes Android de toutes les densités aux bonnes tailles, coins transparents, boule
sarcelle et pastille ambre ; avant-plan adaptatif dans le cercle de sécurité ; fond adaptatif blanc ; icône de Prestige
Mobile V3 inchangée ; workflows TestFlight : groupe par priorité, soumission à la vérification bêta, messages, aucun
secret affiché, paquets épinglés). Adaptés : gardes de version de Prestige Pointage.
