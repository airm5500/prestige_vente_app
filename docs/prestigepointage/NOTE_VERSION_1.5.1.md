# Prestige Pointage 1.5.1+11 — « Nouvelle demande » toujours visible, envoi iPhone prêt pour Xcode 27

Même identifiant (`com.dici.prestigepointage`), même nom, même icône, aucune nouvelle permission, aucune bibliothèque
ajoutée. **Aucun code partagé modifié** (seuls `lib/prestigepointage/employe/mes_demandes.dart` et
`mes_demandes_screen.dart` changent) : Prestige Mobile V3 reste 5.8.0+60, PrestigePOS inchangé.

Retours de l'utilisateur sur l'iPhone (TestFlight, 1.5.0 build 10.2).

## 1. Mes demandes : « je ne vois pas où créer une demande, aucun bouton »

Cause : en 1.5.0, « Nouvelle demande » n'existait que si `GET v1/rh/moi/demandes` réussissait. Le serveur de
l'officine n'a pas encore la route (plan du serveur du 03/12, point 21, branche `PRES-/plan0312-lot-f-facture-ca-500136`,
pas encore fusionnée dans `integration/recette-2026-10-29`, relu le 04/12) : 404, donc seul « Disponible avec une
version plus récente du serveur. » s'affichait. Autres causes vérifiées : JSON lu sans erreur, aucun droit demandé par
la route, `X-Appareil` non lu par les routes des demandes, rien de propre à iOS.

- Le bouton **« Nouvelle demande »** est **toujours visible** en bas de l'écran.
- **Route absente** (404 / 405) : bouton **désactivé** avec, juste au-dessus, « Les demandes RH ne sont pas encore
  activées sur le serveur de l'officine (mise à jour du serveur nécessaire). » ; la liste dit « Aucune demande à
  afficher. ». Même phrase si l'envoi tombe sur un serveur sans la route.
- **Autre erreur de lecture** (coupure, refus du serveur, réponse illisible) : message tel quel avec « Réessayer » ;
  le bouton reste **utilisable** (types par défaut : Congé, Permission, Repos, Maladie, Autre) et l'envoi affiche la
  réponse du serveur (par exemple « Votre compte n'est rattaché à aucun employé actif : voyez le responsable RH. »).
- Pendant la toute première lecture : bouton visible, désactivé.
- Le point d'entrée « Mes demandes » de l'accueil est inchangé (sous les boutons de pointage). Aucun motif journalisé.

## 2. Badge : code-barres sur le téléphone alors que le web l'a « généré en QR »

L'application affiche exactement le `format` rendu par `GET v1/rh/moi/badge` (code-barres seulement sur
`CODE_BARRES`) et **ne change pas** : un QR ne peut pas être fabriqué sans le secret du badge. Cause côté serveur (code
relu sur `integration/recette-2026-10-29`, `0552238`) : le web ne garde pas le format choisi ; « QR code » /
« Code-barres » est un choix **à l'impression** (liste « Code », QR par défaut), et `RhBadgeService.badgeDuTelephone`
répond `CODE_BARRES` dès que le badge actif n'a encore **jamais été imprimé en QR** (aucun secret), par exemple un
badge créé ou remplacé (bouton « Nouveau », numéro changé dans la fiche de l'employé) puis pas encore imprimé ; à
l'inverse un badge réimprimé en code-barres après un QR reste servi en QR. Demande serveur **79** (transmission du
15/10, section 2) ; l'application n'a pas à changer quand le serveur suivra le dernier choix d'impression.

## 3. iPhone : Xcode 27 (avertissement ITMS-90725 d'Apple)

Apple exigera le SDK iOS 27 (Xcode 27) pour les envois à partir d'avril 2027 ; 1.5.0 était construite avec le SDK iOS
26.2. Le workflow `testflight-pointage.yml` prend désormais le plus récent Xcode **stable** 27 ou plus (jamais une
bêta) et, sans Xcode 27 sur la machine, se replie sur le plus récent 26 ou plus avec un avertissement. Image :
`macos-26` (arm64). Le libellé GitHub `xcode-27` (macOS 27, Xcode 27.x) a été essayé : aucune machine ne l'a pris
(job annulé par GitHub, « not acquired by Runner of type hosted ») ; `macos-26` n'a encore que Xcode 26.x, donc
l'envoi de 1.5.1 se fait avec le plus récent Xcode 26 (avertissement dans le run) et passera seul à Xcode 27 quand
l'image le contiendra (à surveiller avant avril 2027). `xcodebuild -version` est affiché par la compilation de contrôle et par l'envoi. Voir `IOS_TESTFLIGHT.md`.

## Tests

Nouveaux : `prestigepointage/pointage_151_ecrans` (bouton visible pendant la lecture, route absente : désactivé et
phrase juste au-dessus, refus / réponse illisible / hors réseau : utilisable avec les types par défaut, envoi sur un
serveur sans la route, 320 dp texte ×1,3), `prestigepointage/pointage_employe_151_e2e` (application entière : serveur
sans les demandes, lecture illisible mais envoi accepté, compte sans employé et aucun motif dans les journaux),
`pointage_151_garde` (versions, demande TestFlight, bouton toujours construit, format du badge suivi, Xcode 27).
Adaptés : `pointage_150`, `pointage_150_integration`, `prestigepointage/pointage_150_ecrans`,
`prestigepointage/pointage_employe_150_e2e` (nouvelle phrase, bouton visible et désactivé) et les gardes de version.
