# Prestige Pointage 1.5.0+10 — appareil autorisé et demandes RH (plan du serveur du 03/12)

Même identifiant (`com.dici.prestigepointage`), même nom, même icône, aucune nouvelle permission, aucune bibliothèque
ajoutée. Code partagé modifié (`lib/rh/mobile_api.dart`, `lib/rh/rh_models.dart`, `lib/rh/rh_api.dart`) : livré avec
**Prestige Mobile V3 5.8.0+60** (voir `docs/NOTE_VERSION_5.8.0.md`, § 2) et PrestigePOS 1.21.0.

Serveur : notice `NOTICE_SERVEUR_2026-12-03_MOBILE_RH_POINTAGE.md` (plan du 03/12, point 21), code sur
`PRES-/plan0312-lot-f-facture-ca-500136` (`b6015378`, `cf6bb75b` ; notice `da381098` ; tests `b2e0b3a8`, `ac920805`,
`71ec48c0` ; migration V8.2.1), **pas encore fusionnée** dans `plan/03122026` ni dans l'intégration. Code relu
(`RhRessource.appareil` / `moi` / `pointerPourMoi` / `mesDemandes` / `demanderPourMoi` / `annulerMaDemande`,
`MobileServiceImpl.enregistrerAppareil` / `etatAppareil` / `pointer`, `RhServiceImpl`, `MobileClientRefService`).

## 1. Appareil autorisé à pointer

- Chaque appel `v1/rh/moi`, `v1/rh/moi/pointages`, `v1/rh/moi/demandes` porte **`X-Appareil`** = l'empreinte
  SHA-256(ANDROID_ID + « : » + paquet) déjà utilisée pour `v1/appareil/nom` (`FingerprintService.empreinteAppareil`,
  lue une fois au lancement, 3 s au plus ; 64 caractères) et **`X-Appareil-Nom`** = le nom de l'appareil déjà saisi
  (`NomAppareil`, « Nom de cet appareil »), sans accents (le serveur lit l'en-tête tel quel), 80 caractères au plus.
  Ni l'un ni l'autre n'est envoyé ailleurs (connexion, badge…) ni journalisé. Empreinte indisponible : un identifiant
  tiré une fois et gardé sur le téléphone (le même à chaque connexion).
- Accueil, sous le nom :
  - `ACTIF` : rien ne change ;
  - `EN_ATTENTE` (nouveau téléphone, ou après « Déconnecter tous les téléphones ») : **bandeau orange** avec le message
    du serveur tel quel, gros boutons de pointage **grisés**, bouton **« Vérifier de nouveau »** (relit `GET v1/rh/moi`) ;
    une fois autorisé : « Téléphone autorisé : vous pouvez pointer. » ;
  - `REVOQUE` : **bandeau rouge** avec le message tel quel (boutons grisés, « Vérifier de nouveau » aussi).
- Pointage possible seulement si `droits.pointage` ET `appareil.autorise`. Refus d'un pointage pour l'appareil
  (`{success:false, msg, appareil}`, par exemple retiré pendant que l'écran était ouvert) : message tel quel, l'état
  est relu (bandeau), **rien n'est gardé** pour un nouvel envoi (aucune boucle). Un pointage resté en attente
  (coupure) et refusé ainsi au renvoi est abandonné avec le message.
- Serveur sans l'objet `appareil` : comportement de 1.4.3 inchangé. Sortie momentanée, badge, historique : inchangés.

## 2. Mes demandes

Bouton **« Mes demandes »** sous les boutons de pointage, avec le nombre en cours (« Mes demandes (2 en cours) »), lu
une fois la session ouverte (l'ouverture elle-même ne fait aucune requête de plus), à « Actualiser » et au retour de
l'écran.

- Onglet **« En cours »** : type (Congé, Permission, Repos, Maladie, Autre), dates (« le 10/12/2026 » ou « du … au
  … »), demi-journée, motif, « En attente », bouton **« Retirer »** : premier appui, il devient rouge « Confirmer le
  retrait ? » pendant 5 s, second appui : `DELETE v1/rh/moi/demandes/{id}`. Aucune fenêtre.
- Onglet **« Traitées »** : type, dates, **Validée** en vert / **Refusée** en rouge, « Décidée par … le … ».
- **« Nouvelle demande »** : type, du, au (calendrier en français), demi-journée (Journée entière / Matin /
  Après-midi) **seulement pour un seul jour**, motif (250 caractères au plus), « Envoyer ». Aucun choix de personne :
  le corps ne porte ni `employeId` ni `id`. `X-Client-Ref` : une clé par demande, **la même** si « Envoyer » est
  touché de nouveau après une coupure (une seule demande enregistrée) ; nouvelle clé si la saisie change ou après un
  refus. Après l'envoi : retour à « En cours », relu, message du serveur.
- Refus du serveur (chevauchement, compte sans employé…) affichés tels quels. Route absente (404) : « Disponible avec
  une version plus récente du serveur. ».

## 3. Écarts entre la notice et le code du serveur (l'application suit le code)

- Empreinte : le code natif calcule SHA-256(ANDROID_ID + « : » + paquet) (avec deux-points), la notice écrit
  « ANDROID_ID + paquet » ; c'est bien la même valeur que pour `v1/appareil/nom`.
- `appareil.message` vaut `null` quand l'appareil est autorisé ; sans appareil enregistré : « Appareil non enregistré :
  mettez à jour l'application pour pointer. » (aucun en-tête) ou « Téléphone inconnu : reconnectez-vous pour
  l'enregistrer. ».
- `X-Appareil-Nom` est lu tel quel (pas de décodage, contrairement à `X-Poste`) : l'application l'envoie en ASCII.
- Seuls `GET v1/rh/moi` et `POST v1/rh/moi/pointages` lisent `X-Appareil` (enregistrement, avant le refus éventuel :
  `cf6bb75b`) ; les routes des demandes et `GET v1/rh/moi/pointages` l'ignorent (l'application l'envoie quand même,
  comme demandé).
- `X-Client-Ref` n'est pas exigé par le serveur (sans clé : exécution directe) ; un refus n'est pas retenu (la même
  clé peut être renvoyée). Refus des demandes : `message` et `msg` identiques. Retrait refusé : « Seule une de vos
  demandes non encore décidée peut être retirée. ».
- Fenêtre des demandes : absences qui chevauchent un an en arrière / un an en avant ; chaque demande porte aussi
  `employe` et `demandePar` (non affichés).

## Tests

Nouveaux : `pointage_150` (unitaires), `pointage_150_integration` (vrai HTTP), `prestigepointage/pointage_150_ecrans`,
`prestigepointage/pointage_employe_150_e2e`, `prestigepointage/pointage_150_ergonomie`, `performance/pointage_150_perf`,
`reseau/pointage_150_reseau`, `pointage_150_garde`, `mobile_pointage_580_e2e` (Prestige Mobile) ; faux serveur :
appareils (`EN_ATTENTE` à l'enregistrement, autoriser / retirer) et demandes, comme le code relu ; outil hors CI
`outils/captures_150`. Adaptés : gardes de version.

## iPhone (TestFlight)

Prestige Pointage 1.5.0+10 se construit aussi pour iPhone (même version, même code Dart, Android inchangé) : saveur iOS
`pointage` (schéma Xcode et configurations `*-pointage`), identifiant `com.dici.prestigepointage`, canaux natifs iOS
(identifiant de l'appareil gardé dans le trousseau, écran du badge masqué dans le sélecteur d'applications et pendant un
enregistrement de l'écran ; la capture d'écran ne peut pas être interdite sur iOS), envoi vers TestFlight par
`ios/DEMANDE_TESTFLIGHT_POINTAGE` (workflow `testflight-pointage.yml`). Mode d'emploi :
[IOS_TESTFLIGHT.md](IOS_TESTFLIGHT.md).
