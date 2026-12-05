# Prestige Pointage 1.5.2+12 — mention « Badge pas encore imprimé »

Même identifiant (`com.dici.prestigepointage`), même nom, même icône, aucune nouvelle permission, aucune bibliothèque
ajoutée. **Aucun code partagé modifié** (seuls `lib/prestigepointage/employe/session_employe.dart` et
`badge_employe_screen.dart` changent) : Prestige Mobile V3 reste 5.8.0+60, PrestigePOS inchangé.

## Ce qui change

Le serveur (demande 79, `plan/03122026`, commit `62ff0ba1`, migration V8.2.4) ajoute à `GET v1/rh/moi/badge` le champ
**`imprime`** : `"QR"` ou `"CODE128"` = format de la dernière impression sur le web ; `null` = badge **jamais
imprimé**, alors servi en `QR` avec un premier secret. Le champ est absent avec un serveur plus ancien.

- `imprime` **présent et null** : sous le code, mention discrète (icône info, orange foncé, 13 px, gras moyen) :
  « **Badge pas encore imprimé : la carte n'a pas encore été imprimée par l'administrateur. Ce code est valable dès
  maintenant.** »
- `imprime` absent (serveur plus ancien), `"QR"`, `"CODE128"` ou toute autre valeur : aucune mention, écran inchangé.
- `format` reste la **seule** information qui décide de l'affichage (QR, ou Code 128 du numéro sur `CODE_BARRES`) :
  règle inchangée.
- La mention est sous le code : elle ne le fait jamais descendre (Sunmi V2s et téléphone 360 dp, texte ×1,3). Elle
  disparaît avec le badge : après 60 s, en arrière-plan, sur « Masquer maintenant ». Rien n'est journalisé ni écrit
  (ni le contenu du badge, ni le secret).

## « Valable dès maintenant » : vérifié dans le code du serveur

Relu sur `origin/plan0312` (`62ff0ba1`) :

- `RhBadgeService.badgeDuTelephone` : badge actif sans secret et jamais imprimé → `premierSecret` tire le secret
  **comme à la première impression en QR** (empreinte `secret_hash` + secret chiffré, une seule fois même en cas
  d'appels simultanés), puis sert `util.BadgeQr.contenu(numéro, login, secret)`.
- Connexion au poste (`POST v1/user/auth-badge`, `AccountResource` → `UserServiceImpl.connexionParBadge`) :
  `BadgeQr.champs` (5 champs) puis `RhBadgeService.utilisateurDuBadge`, qui exige un badge ACTIF non expiré, un
  employé actif, ce login et `secret_hash` égal à l'empreinte du secret lu ; **aucune condition d'impression**. Le
  secret tiré à l'affichage est donc accepté tout de suite (code PIN demandé ensuite si le paramètre de l'officine
  l'exige, comme pour la carte). Test e2e du serveur `test-demande-79-badge-format.js` : « Le contenu servi avant
  toute impression ouvre la session (auth-badge) ».
- Pointage : le terminal (Prestige Mobile, `PointageRh.lire`) et l'import de la pointeuse
  (`RhPointageServiceImpl`, `BadgeQr.numero`) ne retiennent que le **numéro** du QR, comparé à `t_employe.badge`,
  recopié dès la **création** du badge (`RhBadgeService.enregistrer` → `recopier`) : reconnu sans impression.
- Impression ultérieure en QR : `pourImpression` garde le secret existant (`secretConserve`) : la carte imprimée
  porte le même QR que le téléphone.

## iPhone (TestFlight)

Le premier envoi de 1.5.2 (run 47465277355) a échoué à l'archive : « Your account has reached the maximum number of
certificates ». La signature automatique de l'archive créait un certificat « Apple Development » neuf sur chaque
machine GitHub (machine jetable). L'archive est désormais faite **sans signature** ; l'export de l'IPA la signe pour
la distribution par la signature dans le nuage d'Apple (aucun certificat créé sur la machine). Les anciens
certificats de développement restent sur le compte Apple (à révoquer à la main si besoin, rien n'est révoqué par le
workflow).

## Tests

Nouveaux : `pointage_152` (unitaires : `imprime` null / absent / "QR" / "CODE128" / autres valeurs, `format` seul
décide, lecture en vrai HTTP contre le faux serveur), `prestigepointage/pointage_152_ecrans` (avec et sans mention,
Sunmi V2s et téléphone 360 dp à ×1,3 en polices réelles, avec et sans rappel du code PIN, disparition après 60 s, en
arrière-plan et sur « Masquer maintenant »), `pointage_152_garde` (versions, demande TestFlight, règle de `format`,
mention, aucun journal). Adaptés : gardes de version. Outil hors CI : `outils/captures_152` (données fictives).

Remarque : sur un petit écran 360 × 640 dp avec texte ×1,3, le bas du QR passait déjà sous la barre du système avant
1.5.2 (taille du code inchangée) ; la mention, en dessous, ne le déplace pas.
