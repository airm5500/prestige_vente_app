# Prestige Mobile V3 5.8.1+61 : écran de vente sur un téléphone en paysage

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.8.0+60. Aucune nouvelle
permission, aucune bibliothèque ajoutée, aucun appel au serveur modifié. Prestige Pointage reste en 1.5.2+12 (aucun
code partagé modifié).

## 1. Défaut corrigé

Sur un téléphone en **paysage** (testé en 731 × 411 dp), l'écran de vente (panier,
`lib/ventes/prevente/vente_screen.dart`) débordait de 26 px (92 px en texte × 1,3) : la colonne sous l'en-tête
(bandeau d'état, client, **remise**, panier) ne tenait pas entre l'en-tête (titre, étapes, tuiles, recherche) et le
pied (« Total à payer », Prévente, Encaisser). Le panier n'avait plus aucune hauteur et le bouton de remise passait
sous le pied, hors d'atteinte.

## 2. Correction (paysage seulement, hors tablette côte à côte)

`venteTelephonePaysage` (`lib/ventes/common/vente_layout.dart`) : écran plus large que haut, sans les panneaux côte à
côte de la tablette. Dans ce cas seulement :

- **zones qui défilent** : bandeau d'état, prévente payée, client et remise sont au-dessus du panier dans un
  défilement coordonné (`NestedScrollView`) : glisser le panier fait d'abord défiler les zones, puis les lignes ; la
  remise est toujours atteignable, jamais sous le pied ;
- **en-tête réduit**, comme clavier ouvert : ni étapes (C), ni tuiles (A), ni chiffres (B) ; la recherche reste en
  place (même arborescence, le champ n'est pas recréé) ;
- **pied sur une ligne** : « Total à payer · n articles · n boîtes » (et « Brut … · remise … ») et le net à gauche,
  Prévente et Encaisser (≥ 48 dp) à droite ; motif de blocage et « encaissement réservé » dessous, comme avant ;
- pied hors ligne et pied clavier ouvert : inchangés.

Portrait (Sunmi V2s, V3, téléphones 360 dp, texte × 1 et × 1,3) et tablette paysage : **rien ne change** (même
colonne, même pied, même arborescence).

## Tests

Nouveaux : `vente_paysage_581_ergonomie` (ergonomie : 731 × 411 et 640 × 360 dp, texte × 1 et × 1,3, présentations
A / B / C : aucun débordement, remise touchable puis appliquée, Prévente / Encaisser entiers, dernière ligne du panier
atteignable ; portrait et tablette inchangés), `garde_581` (non-régression). Adaptés : gardes de version
(`v501_version_gradle`, `v3_identite`, `garde_580`, gardes de Prestige Pointage). Outil hors CI
`outils/captures_boutique` : capture `2_vente` (portrait et paysage), plus aucun débordement toléré, option
`ECRANS=vente` (écrans choisis).

## iPhone : Prestige Mobile V3 sur TestFlight (même version 5.8.1+61)

Changement iOS et CI seulement : aucun fichier de `lib/` modifié, APK Android identique, aucune release PrestigePOS
(Android uniquement). Mode d'emploi : `docs/IOS_TESTFLIGHT_MOBILE.md`.

- **Identité iOS** (`ios/Flutter/Mobile.xcconfig`, saveur `mobile` et configurations sans saveur du schéma Runner) :
  bundle `com.dici.prestigemobile.v3` (l'applicationId Android ; variable de dépôt `IOS_BUNDLE_ID_MOBILE` pour le
  changer), nom « Prestige Mobile V3 » (celui du lanceur Android), icône `AppIconMobile` (dessin de
  `assets/icon/icon_v3.png` sur fond blanc plein, 1024 × 1024 sans transparence ; l'ancienne `AppIcon` était l'icône
  transparente d'avant la V3, refusée par l'App Store), textes des autorisations propres à Prestige Mobile (réseau
  local, appareil photo pour DataMatrix et ordonnances, photos, position du pointage, fichiers).
- **Envoi** : `.github/workflows/testflight-mobile.yml` (calqué sur celui de Prestige Pointage) : compilation iOS de
  contrôle sans signature à chaque modification de `ios/`, `lib/` ou `pubspec.yaml`, envoi quand
  `ios/DEMANDE_TESTFLIGHT_MOBILE` change (1re ligne = `5.8.1+61`) ; build TestFlight `61.<numéro du run>`.
- **Fonctions Sunmi sur iPhone** (code relu, aucune correction nécessaire) : imprimante intégrée (`sunmi_printer_plus`),
  lecteur d'empreinte Sunmi, NFC, mode kiosque de la borne, capture guidée par `camera_android` et ouverture de Prestige
  Pointage passent par des canaux Android ; sur iPhone chaque appel échoue proprement (MissingPluginException ou
  « non implémenté » rattrapés, `Platform.isAndroid` pour la détection Sunmi et le kiosque) : « Imprimante non
  connectée. » au lieu du ticket, empreinte / NFC indiqués absents, « Caméra indisponible » pour la capture guidée.
  Démarrage et écran de vente non concernés. Le scan des codes (mobile_scanner), la reconnaissance de texte (ML Kit),
  la photo et l'import d'ordonnance, la position et le stockage sécurisé ont leur module iOS.

Test : `ios_mobile_testflight_garde` (non-régression : identité, icône opaque, workflow, aucun secret en clair).
