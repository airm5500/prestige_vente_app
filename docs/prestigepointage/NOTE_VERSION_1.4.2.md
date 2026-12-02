# Prestige Pointage 1.4.2+8 — l'application de l'employé seulement

Décision du pharmacien (02/12) : « cette application sera uniquement pour les employés et sur leur téléphone ».
Seule la saveur `pointage` change. Même identifiant (`com.dici.prestigepointage`), même nom, même icône, aucune
nouvelle permission. **Prestige Mobile V3 reste en 5.7.1+59** (aucun code partagé modifié : la borne de pointage de
Prestige Mobile, `lib/rh`, est inchangée), PrestigePOS inchangé.

## Pourquoi le pharmacien voyait « la même interface que Prestige vente app » et pas le badge

Cause trouvée dans le code de 1.3.0 à 1.4.1 (`AccueilPointage`, `lib/prestigepointage/pointage_app.dart`) :

1. **Appareil enrôlé comme borne** (essais de 1.0.0 à 1.2.1, ou menu « Borne de l'officine (administrateur) ») :
   l'identité de la borne est gardée dans le stockage sécurisé et **survit aux mises à jour**. L'application
   s'ouvrait alors toujours sur la borne, c'est-à-dire le **terminal de pointage de Prestige Mobile**
   (`TerminalPointageScreen`), jamais sur l'espace employé (connexion, « Pointer mon arrivée », badge).
2. **Usage « borne » enregistré** (`prestigepointage_usage_v1` = `borne`, menu « Borne de l'officine ») sans
   identité, par exemple après « Retirer la borne » : l'application s'ouvrait sur l'**assistant d'enrôlement**, avec
   seulement une petite icône pour revenir à l'espace employé.
3. Aggravant : la sauvegarde Android des préférences (activée par défaut, seul le stockage sécurisé en est exclu) peut
   restaurer l'usage « borne » après une désinstallation / réinstallation ; une réinstallation ne suffisait donc pas
   toujours.

Rien d'autre ne décidait de l'écran d'ouverture : la connexion de l'employé est volontairement au design de Prestige
Mobile (demande du 01/12), les réglages du serveur (`SettingsProvider`) ne sont pas partagés entre les deux
applications (données séparées par Android), et il n'y a pas d'autre écran de première configuration que l'adresse du
serveur de l'employé.

## Ce qui change

- L'application s'ouvre **toujours sur l'espace employé** : adresse du serveur (première fois), connexion identique à
  Prestige Mobile avec connexion automatique, « Pointer mon arrivée / mon départ », sortie momentanée, « Se connecter
  à un poste (badge) ».
- Plus de borne, d'assistant d'enrôlement, d'administration de la borne ni de menu « Borne de l'officine
  (administrateur) » dans Prestige Pointage. La borne reste disponible dans **Prestige Mobile**, inchangée.
- Supprimé (propre à Prestige Pointage) : `enrolement_borne.dart`, `controleur_borne.dart`, l'écran de la borne, son
  bandeau, l'assistant et l'administration de `pointage_app.dart`, l'usage lu au lancement. Gardé pour la migration :
  `client_borne.dart` (client signé), `signature_borne.dart`, `identite_borne.dart` (lecture et effacement).

## Mise à jour d'un appareil qui était une borne (sans perte de données)

`lib/prestigepointage/ancienne_borne.dart`, au lancement :

1. **Adresse du serveur** déjà vérifiée par l'assistant de la borne : reprise, l'espace employé s'ouvre directement sur
   la connexion (« Changer » reste sous code administrateur).
2. **File de la borne non vide** (pointages « en attente ») : envoyée avec l'identité de la borne, par le même
   mécanisme qu'avant (`POST v1/borne-pointage/pointages` signé, même identifiant, idempotent ; heure du serveur
   fausse : seulement `GET v1/horloge/public` tant que c'est bloqué). Tant qu'il en reste : file et identité gardées,
   nouvel essai **toutes les minutes** en arrière-plan, et un **bandeau discret** sous l'espace employé :
   « 2 pointage(s) de l'ancienne borne en attente d'envoi » (masqué quand le clavier est ouvert). L'employé se
   connecte et pointe normalement pendant ce temps.
3. **File vide** (tout envoyé, ou refusé définitivement par le serveur, ex. plus de 72 h) : photos de contrôle en
   attente envoyées une fois (au mieux ; sinon elles restent sur l'appareil), puis **identité de la borne effacée** du
   stockage sécurisé et usage remis à « employe ». L'historique de la file reste sur l'appareil.
   File illisible au lancement (base occupée) : rien n'est effacé, elle est relue au nouvel essai.
4. **Usage « borne » sans identité** : usage remis à « employe ». Une file éventuelle reste sur l'appareil (rien
   n'est supprimé) ; sans identité elle ne peut plus être envoyée (déjà le cas en 1.4.1).

Rien n'est journalisé : ni le secret (lu seulement par la signature), ni nom d'employé, ni contenu de badge (les
envois de la migration notent dans un journal en mémoire, jamais enregistré). Les modèles d'empreinte enregistrés
par une ancienne borne (stockage sécurisé) ne sont pas touchés.

## Installation

Mise à jour par-dessus 1.4.1 (même signature) : **ne pas désinstaller** l'ancienne version ; la migration envoie la
file de l'ancienne borne. Une désinstallation effacerait cette file avant son envoi.

## Tests

- Nouveaux : `prestigepointage/pointage_142_migration_e2e` (e2e : ancienne borne file vide, usage « borne »
  avec ou sans adresse, file envoyée puis identité effacée, envoi impossible → bandeau puis envoi au retour du
  serveur, journaux sans donnée personnelle), `prestigepointage/pointage_142_ergonomie` (360 dp, Sunmi V2s, tablette,
  texte ×1 / ×1,3 / ×2), `pointage_142_garde` (non-régression) ; migration sans réseau et texte du bandeau dans
  `prestigepointage/prestigepointage_test` ; heure du serveur fausse pendant la migration dans
  `prestigepointage/horloge_borne`. Outil hors CI : `outils/captures_142`.
- Retirés (la borne de Prestige Pointage n'existe plus ; la borne de Prestige Mobile garde ses propres tests :
  `borne_test`, `rh_pointage_test`, `pointage_kiosk_test`, `confirmation_empreinte_*`, `empreintes_partagees_test`…) :
  `prestigepointage/pointage_e2e` (assistant, terminal, états et administration de la borne),
  `prestigepointage/pointage_ergonomie` (assistant, borne, administration),
  `prestigepointage/confirmation_empreinte_pointage_e2e` (réglage d'empreinte de l'administration de la borne).
- Adaptés : `client_borne` et `reseau/prestigepointage_reseau` (borne créée directement sur le faux serveur ; groupe
  « enrôlement » retiré), `horloge_borne` (2e test : migration au lieu du contrôleur), `horloge_borne_msg_appli`
  (tests « enrôlement refusé en 423 » retirés), `prestigepointage_test` (lecture du format de l'identité au lieu de
  la réponse d'enrôlement ; groupe « 72 h » remplacé par la migration), `pointage_employe_e2e` (plus de menu borne ;
  une borne enrôlée s'ouvre sur l'espace employé), `pointage_140_ecrans` (paramètre retiré), `garde_570`,
  `prestigepointage_garde`, `pointage_140_garde`, `pointage_141_garde` (versions, fichiers supprimés).
