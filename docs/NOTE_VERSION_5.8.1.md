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
