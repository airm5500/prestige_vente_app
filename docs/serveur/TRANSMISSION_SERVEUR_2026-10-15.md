# Transmission au serveur Prestige — 15/10/2026

**De** : le pharmacien et les trois applications mobiles (Prestige Mobile / PrestigePOS, Prestige Pharmacien,
Prestige Inventaire).
**Pour** : la session qui maintient `airm5500/prestige` (branche `claude/new-session-xm8ptu`).
**En réponse à** : `REPONSE_DEMANDES_MOBILES.md` du serveur (15/10/2026).

**C'est le seul fichier à lire.** Il regroupe, une section par destinataire, les décisions du pharmacien, les
réponses des applications aux questions du serveur et les nouvelles demandes. `DEMANDES_SERVEUR_CONSOLIDEES.md`
(déjà en cours de traitement) n'est pas modifié ; les nouvelles demandes sont numérotées à la suite (43 et
suivantes).

Règles communes inchangées : session habituelle (cookie), 401 sans session, 403 `{interdit:true, msg}` pour un
droit manquant, `X-Client-Ref` pour l'anti-doublon, ajouts rétrocompatibles (les applications gardent un repli
sur un serveur qui n'a pas encore la nouveauté).

## Sommaire

1. Décisions du pharmacien (questions de la partie 3)
2. Prestige Mobile et PrestigePOS : réponses et demandes 43, 44, 51, 52 (pointage, 16/10), 53 et 54 (`X-Poste`, 25/10), 56 (nom de l'appareil après réinstallation, 25/10), 57 (borne de pointage sans compte, 25/10), 58 (date de naissance modifiable dans la fiche client, 31/10), 59 et 60 (réception d'un BL incomplet, droit « Voir les suggestions de réserve », 08/11), 62 (client des ventes comptant, paiement mobile money de la borne, 15/11), 63 (ticket dessiné par le serveur, remise sur les ventes, 19/11), 66 (taux des organismes plafonnés à 100 % sur tous les tickets, 20/11), 69 (réédition des ventes : non émise) et 70 (textes du ticket image 58 mm trop fins, 20/11)
3. Prestige Pharmacien : réponses et demandes 45 et 55 (péremptions courtes, 25/10)
4. Prestige Inventaire : réponses et demandes 46 à 50
5. Récapitulatif des nouvelles demandes

---

## 1. Décisions du pharmacien

| N° | Question du serveur | Décision |
|---|---|---|
| 12 | `P_BL_MOBILE_VALIDER_AVEC_ECART` : que fait `validerbl?avecEcart=true` ? | **Refuser** la validation tant que des lignes ne sont pas saisies, avec un message qui **nomme les produits manquants** (« Produits non saisis : … »). |
| 12 | `P_BL_MOBILE_SCANNER` sur `add-lot` / `creerbl` (routes partagées avec l'écran web) | Donner ce droit **à tous les profils qui ont le menu BL** (rien ne doit être bloqué au poste). Aucun en-tête d'application n'est donc nécessaire. |
| 17 D7 | Motif différent sur un produit déjà dans le retour | Normalement un produit n'a qu'un motif sur un même BL. Si cela arrive : **option 1** (une ligne par produit, motif et lot), **avec un message** : « Vous avez ajouté ce produit avec un motif différent ». |
| 36 D18 | Refuser une boîte dont le numéro de série a déjà été scanné | **Oui** : `SERIE_DEJA_CONSOMMEE` « Boîte déjà scannée » ; l'application Mobile enverra `serie` et `gtin`. |
| 24 | `GET pilotage/controler` écrit en base | **Laisser tel quel.** |
| 32 | Écrans / paramètres « id1,id2 » (choix multiples) | **CA par emplacement** (plusieurs emplacements à la fois). |
| 38 | Pagination du Suivi des ajustements | **Oui, paginer.** |
| 38 | « Racheté » dans les rappels | **Marqué à la main.** |
| 38 | Actualisation des rappels | **À la demande, avec un bouton** (pas d'actualisation programmée). |
| 39 | Garder quelques minutes le calcul d'une garde pour les pages suivantes | **Oui.** |
| 34 | Lecture de colonnes nominatives (fiche client agrégée) | **Accord donné** pour les essais (aucune donnée de patient dans les journaux ni dans les tests versionnés). La route agrégée n'est toutefois plus nécessaire (voir § 2, n° 34). |
| 2 | Droit de `POST pharma/reponses` | Avis des applications (aucune ne l'appelle) : **droit des commandes** (`P_SM_COMMANDE_PROCESS` ou celui déjà vérifié sur l'envoi), pas une lecture libre. |
| 10 | `droits.creerInventaire` | Quand le serveur le donne, **c'est lui qui décide** qui peut créer un inventaire (le réglage du terminal ne sert plus qu'avec un ancien serveur). |

---

## 2. Prestige Mobile et PrestigePOS (`prestige_vente_app`, 4.3.0+16 ; PrestigePOS 1.1.0+2)

### Réponses aux questions

**N° 12 — reconnaître un appel mobile.** Possible partout (`X-App: prestige-mobile/<version>`,
`X-App: prestigepos/<version>`), mais **plus nécessaire** puisque le droit est donné à tous les profils BL. Ce
n'est qu'un aiguillage (un en-tête se recopie), et les versions installées ne l'enverraient pas.

**N° 33 — Réserve : ajout d'une ligne.** La forme proposée convient :
`POST v1/suggestion-reserve/{id}/lignes {produitId, quantite}` + `X-Client-Ref`, suggestion `A_TRAITER` ou
`EN_COURS`, verrou détenu.
- `produitId` = `lg_FAMILLE_ID` (déjà utilisé à la création : `items:[{lg_FAMILLE_ID, int_QTE}]`) ;
- produit déjà présent : refus `code:"DEJA_PRESENT"` (l'application proposera de modifier la quantité par
  `PUT …/ligne/{detailId}/quantite`) ;
- réponse : la ligne créée, au format des lignes de `PUT {id}/ouvrir` ;
- autre emplacement ou suggestion annulée : même refus que `ouvrir`.

**PDF REST : plus voulu**, la demande est retirée.

**N° 34 — fiche client agrégée : plus nécessaire.** Les écrans n'affichent ni tiers payants ni ayants droit,
l'identité est en lecture seule et déjà fournie par `GET ordonnance-client/client/{id}/dossier`, et aucun
fichier n'est déposé. Demande retirée (au plus : `adresse` dans `…/dossier`, si le pharmacien veut l'afficher).

**N° 35 — posologie usuelle : demande retirée** (aucun écran). `posos/historique` et `posos/interaction` seront
utilisés dans une version suivante.

### Ce que l'application utilise (avec repli sur un serveur ancien)

| N° | Utilisation |
|---|---|
| 4, 5 | `reserve/droits` décide du menu Réserve ; `posos/droits` masque l'Analyse posologie si `analyser` est faux |
| 10, 11 | `role.libelle` affiché ; message « Activez la licence après connexion d'un administrateur » |
| 18 | `X-Client-Ref` sur `add-lot` et `retourfournisseur/add-item` envoyés hors ligne |
| 28 | suggestion annulée en lecture seule, d'un autre emplacement « introuvable » |
| 31 | `id` et `controle` dans `POST rh/pointages`, photo par `POST rh/pointages/{id}/photo` |
| 403 | `{interdit:true, msg}` affiché, jamais une déconnexion |
| 6, 37 | sans objet (pas d'annulation de vente clôturée, pas de versement d'inventaire dans cette application) |
| 36 | écrans D10–D16 à construire dans une version suivante ; **D18 fait en 4.3.1** : `serie` (AI 21) et `gtin` (AI 01) envoyés sur `commande/add-lot` quand la boîte scannée est un DataMatrix GS1 qui les porte (en ligne et file hors ligne) ; `SERIE_DEJA_CONSOMMEE` → « Boîte déjà scannée », rien d'ajouté, ligne refusée à la synchro sans renvoi ; serveur `dev` : champs inconnus ignorés (JSON-B), et un éventuel 400 renvoie le même lot sans série |

### Demande 43 — Empreintes des employés partagées entre terminaux de pointage (P2)

**Pourquoi.** L'empreinte d'un employé (Sunmi V3H, lecteur Aratek A400) est stockée **uniquement sur le
terminal** où elle a été prise. Avec plusieurs terminaux, il faut enrôler chaque employé sur chacun. Le
pharmacien veut l'enregistrer une fois, la conserver sur le serveur et la faire reconnaître partout.

**Quoi.**
- Table `t_employe_empreinte` : `id`, `employe_id`, `modele` (octets du gabarit, **chiffré au repos**, clé hors
  base), `format` (ex. `SUNMI_A400_RAW`), `capteur`, `doigt`, `consentement_le`, `consentement_par`,
  `dt_creation`, `dt_suppression`.
- `POST v1/rh/employes/{id}/empreintes` `{modeles:[base64], format, capteur, doigt, consentement:{le, par}}`
  (droit RH, `X-Client-Ref`).
- `GET v1/rh/empreintes?depuis=<horodatage>&format=<format>` : modèles des employés actifs + suppressions
  depuis la date (droit RH ou terminal de pointage enregistré).
- `DELETE v1/rh/employes/{id}/empreintes` ; purge quand un employé devient inactif.
- Journal d'audit ; jamais de modèle dans les journaux ni les exports ; HTTPS recommandé ; paramètre
  d'activation désactivé par défaut.

**Obligations (ARTCI, loi 2013-450).** Donnée biométrique : déclaration ARTCI, consentement écrit (déjà
recueilli pour la pointeuse existante de la pharmacie), alternative badge, conservation limitée, droit
d'effacement.

**Vérification.** Enrôler sur un V3H, lire `GET v1/rh/empreintes` sur un second, y pointer par empreinte ;
employé désactivé → plus de modèle renvoyé.

### Demande 44 — Performance de `GET /info` (P2, Mobile et Pharmacien)

`GET v1/info?search=doli` ne répond pas en 10 s alors que `GET v1/vente/search` répond immédiatement ; même
pour un seul produit, `/info` reste lent. Détail : `DEMANDE_PERFORMANCE_INFO.md`. Limiter les calculs au(x)
produit(s) demandé(s) (pas d'agrégat des ventes de tout le catalogue), index adaptés, et une ligne en erreur ne
doit pas vider toute la réponse.

**Vérification.** `GET v1/info?search=<CIP exact>` < 1 s ; `GET v1/info?search=doli` < 3 s.

### Pointage présence — décisions du pharmacien du 16/10/2026 (Prestige Mobile 4.4.0)

Constat sur le terrain (captures du pharmacien) : un téléphone gardait le jeton `v1/mobile` du compte « NEMA »
alors que l'application était ouverte par « EMMANUEL » : le pointage partait au nom de NEMA (un bandeau le
signalait seulement). Décisions, déjà appliquées dans l'application 4.4.0 :
- **a) jeton `v1/mobile` lié au compte de l'application** : jeton d'un autre compte effacé à l'ouverture ;
  connexion `v1/mobile` automatique si le mot de passe de CE compte est mémorisé (« Rester connecté »), sinon
  mot de passe seul, identifiant pré-rempli non modifiable ; aucune connexion acceptée pour un autre identifiant ;
  chaque appel revérifie le lien. Aucun changement serveur nécessaire pour a).
- Photo du badge : caméra avant ouverte dès l'arrivée sur le terminal et gardée prête, délai 10 s, attente de la
  libération du scanner arrière, motif détaillé dans l'écran Photos (application seulement).
- Présences, Photos de contrôle et Empreintes (enrôlement) : réservés à l'administrateur de l'application
  (compte « admin » ou `GET v1/roles/est-admin` → `authorize`). Terminal toujours ouvert aux comptes `P_SM_RH`.
- Intervalle entre deux pointages : **2 minutes, inchangé**.

Deux demandes en découlent.

### Demande 51 — Pointer avec la session de l'application (P2)

**Pourquoi.** La voie `v1/mobile` exige une seconde connexion (jeton Bearer de 12 h par téléphone) alors que
l'employé est déjà connecté à l'application : c'est la source de la confusion NEMA / EMMANUEL. Avec la session
de l'application, le pointage va **toujours** au compte connecté, sans second mot de passe.

**Quoi** (mêmes contrôles que `v1/mobile`, mais sur la session habituelle — cookie — **sans `P_SM_RH`**) :
- `GET v1/rh/moi` → même corps que `GET v1/mobile/moi` : `{success, utilisateur:{id, login, nom},
  employe:{id, matricule, nom}|null, droits:{pointage, photos}, pointage:{qr, gps}}` pour l'utilisateur DE LA
  SESSION (jamais un `id` reçu en paramètre).
- `POST v1/rh/moi/pointages` `{sens?, code?, latitude?, longitude?, precision?}` (+ `X-Client-Ref`) → même
  réponse que `POST v1/mobile/pointages` `{success, sens, heure, message}` ; source `MOBILE` (ou `APPLI`),
  appareil = nom du terminal si connu. **Mêmes contrôles** : QR du moment (`KEY_RH_MOBILE_QR`), position
  (`KEY_RH_MOBILE_GPS`, rayon), refus « moins de 2 minutes », sens automatique (inverse du dernier pointage sur
  16 h), heure du serveur, employé actif rattaché au compte, module activé (`KEY_RH_MOBILE_POINTAGE` ; `KEY_MOBILE_ACTIF` = connexion des téléphones à jeton).
- `GET v1/rh/moi/pointages` → mes pointages des 16 dernières heures (comme `GET v1/mobile/pointages`).
- 401 sans session ; `{success:false, message}` pour un refus métier ; 403 `{interdit:true, msg}` si le
  pointage par téléphone est refusé à ce compte.

**Côté application** (version suivant la livraison de la route) : « Mon pointage » utilisera la session, sans
jeton ni seconde connexion ; route absente (404 Payara vérifié par `/officine`) → voie `v1/mobile` liée au
compte (a), comme en 4.4.0.

**Sécurité / vérification.**
- Le compte pointé est TOUJOURS celui de la session : aucun paramètre ne permet de pointer pour un autre
  employé (test : envoyer `employeId` ou `login` d'un autre compte dans le corps → ignoré, pointage au nom de la
  session).
- Deux sessions (NEMA puis EMMANUEL) sur le même appareil → chaque pointage au nom de sa session.
- Refus < 2 min identique à `v1/mobile` ; QR expiré refusé ; position hors rayon refusée si exigée.

### Demande 52 — Droit distinct « P_RH_POINTER » pour le terminal de pointage (P2)

**Pourquoi.** Aujourd'hui, tout le terminal (`v1/rh/...`) exige `P_SM_RH`, qui ouvre aussi la gestion RH
(planning, absences, tableaux, import, suppression de pointages). Le pharmacien veut qu'un compte « terminal »
puisse seulement pointer.

**Quoi.**
- Nouveau privilège `P_RH_POINTER` (libellé « Pointer au terminal de pointage »), attribuable à un rôle.
- Routes accessibles avec `P_RH_POINTER` **ou** `P_SM_RH` : `GET v1/rh/droits`, `GET v1/rh/employes` (lecture
  seule : id, matricule, nom, prénoms, badge, statut — rien d'autre), `POST v1/rh/pointages` (saisie terminal,
  mêmes contrôles), `POST v1/rh/pointages/{id}/photo`, `GET v1/rh/empreintes` (demande 43, si le partage est
  activé). Toutes les autres routes `v1/rh` restent réservées à `P_SM_RH`.
- `GET v1/rh/droits` → `{success:true, pointer:true, gerer:<P_SM_RH>, valider, photoRetentionJours}` ;
  sans aucun des deux droits : `{success:false, message}` comme aujourd'hui.

**Côté application** (4.4.0, déjà prêt) : `success:true` ouvre le terminal, avec ou sans `pointer`/`gerer`
(un serveur sans `P_RH_POINTER` répond comme avant : repli `P_SM_RH`) ; le message de refus cite les deux droits.
Présences, photos et empreintes restent à l'administrateur de l'application, quel que soit `gerer`.

**Vérification.** Compte avec seulement `P_RH_POINTER` : `GET v1/rh/employes` et `POST v1/rh/pointages` → OK ;
`GET v1/rh/presence`, `GET v1/rh/tableau`, `POST v1/rh/planning`, `DELETE v1/rh/pointages/{id}` → 403.
Compte sans aucun des deux : `GET v1/rh/droits` → `success:false`.

### Réponse à la demande du 19/10/2026 — sécurité des ventes (Prestige Mobile 4.5.1+24, PrestigePOS 1.3.1+10)

Demande reçue : `docs/serveur/DEMANDE_SERVEUR_DROITS_VENTE_2026-10-19.md` (section 0 de `REPONSE_DEMANDES_MOBILES.md`).
**Tout est fait côté application, sans nouvelle demande.**

- **Lecture des droits.** `GET v1/user/droits` est lu après chaque connexion : mot de passe, connexion automatique,
  reconnexion silencieuse et connexion de l'utilisateur borne. Il est relu à chaque retour au premier plan et gardé
  en mémoire seulement.
  - Serveur sans la route (404 / 405) : comportement d'avant.
  - Prestige Mobile n'utilise pas `v1/user/auth-badge` : le badge y sert au pointage, pas à la session.
- **Boutons masqués** (nouvelle et ancienne interface) : « Encaisser » / « Valider » des ventes comptant, assurance
  et carnet, encaissement des préventes, encaissement espèces hors ligne, clôture des ventes en dépôt.
  - Un profil prévente ne voit que « Prévente ».
  - Aucun écran de l'application n'annule une vente : `P_BT_ANNULER_VENTE` est lu mais rien n'est à masquer.
  - Hors ligne, une clôture sans le droit est bloquée à la source (dernière lecture des droits). À l'envoi, un 403
    `interdit` laisse la vente « à vérifier » avec le message du serveur, sans relance automatique.
- **403 `interdit`** sur `cloturer/vno`, `cloturer/assurance`, `clotureVenteDepot` et `paiements-mobile` :
  - le message du serveur est affiché et la vente est gardée ;
  - aucun nouvel essai ni déconnexion : seul 401 = session absente.
- **Borne** (correction du pharmacien : elle termine une vente par mobile money, `cloturer:true`). Sans droit de
  clôture pour l'utilisateur borne, le mobile money n'est pas proposé : seul le ticket pour la caisse reste.
  - Un 403 pendant la demande de paiement affiche « Paiement mobile indisponible, rendez-vous à la caisse avec
    votre ticket » et imprime le ticket de prévente.
  - Vérifié dans `PaiementsMobileRessource.creer` : le droit est contrôlé **avant** `service.creer`. Aucun paiement
    n'est donc initié ni débité en cas de refus.
  - La clôture à la confirmation (`PaiementsMobileService.cloturer`) ne revérifie pas le droit : c'est voulu, la
    demande acceptée valait accord.
  - « Tester la borne » signale « Utilisateur borne sans droit de clôture : paiement mobile désactivé ».
- **Changement d'utilisateur.**
  - Séquence : `POST v1/user/logout`, cookies vidés, puis effacement du panier, de la vente à reprendre, du vendeur
    choisi et des droits.
  - La vente à reprendre porte le compte qui l'a commencée, et une vente hors ligne n'est envoyée que sous la
    session de son compte.
- **`X-Prestige-Utilisateur`** = `str_USER_ID` est envoyé sur toutes les requêtes de la session (aussi la borne et
  « Tester la borne »), mais pas sur `user/auth`.
  - Sur 409 `sessionChangee` : message affiché, `v1/user/account` relu **sans l'en-tête** (sinon le filtre refuse
    aussi cette lecture), droits relus, retour à l'accueil, files hors ligne gardées.
  - L'application lit les noms JSON de l'`AccountInfoDTO` (`lg_USER_ID`, `str_LOGIN`, `str_FIRST_NAME`,
    `str_LAST_NAME`) : merci de ne pas les changer.
- **Réglage d'officine à prévoir** : un utilisateur borne qui doit accepter le mobile money a besoin de
  `P_SM_CLOTURER_CAISSE`, `P_SM_DEPOT_EXTENSION` ou `P_BT_MODIFICATION_DE_VENTE`.

### Suite de la réponse du serveur du 19/10/2026 (Prestige Mobile 4.6.0+25, PrestigePOS 1.4.0+11)

Réponse reçue : `docs/serveur/REPONSE_SERVEUR_2026-10-19.md`. Les points 12, 17 D7, 51 et 52 sont intégrés dans
l'application, avec repli sur un serveur ancien. Le point 38 ne concerne pas Prestige Mobile, qui n'a ni le suivi des
ajustements ni les rappels. Noms des réglages corrigés ci-dessus (`KEY_RH_MOBILE_*`).

**Une question reste : annoncer le contrôle de `P_BL_MOBILE_SCANNER` (P3).** Sur un serveur sans la migration
7.2.3, ce droit n'est dans la liste de personne. L'application ne peut donc pas distinguer :
- « serveur ancien » ;
- « droit retiré au profil ».

Aujourd'hui, elle ne masque le scan des BL qu'après un premier 403 `interdit` sur `add-lot` / `creerbl`. Proposition
rétrocompatible : ajouter à `GET v1/app-vente/capacites` le champ `"droitScannerBl": true` quand le droit est
contrôlé. L'application le lit déjà : le scan serait alors masqué d'emblée pour un compte sans le droit.

### Demandes 53 et 54 — `X-Poste` : nom de l'appareil partout (P3, facultatif)

Depuis la 4.7.0+28 (PrestigePOS 1.5.0+14), l'application envoie `X-Poste` (nom de l'appareil, encodé en URL) sur
toutes les requêtes. Elle fonctionne sans ces deux corrections.

- **53 — Journal des connexions.** La ligne « Authentification … nom poste … » et le journal RH des connexions
  prennent encore le nom réseau, souvent l'adresse IP : `UserServiceImpl.getHostName`, qui appelle
  `NomDePoste.depuis(request)`. Prendre `ContexteRequete.poste()` comme le reste du journal : `X-Poste` s'il est
  envoyé, sinon le nom réseau.
- **54 — Clôture mobile money par la notification du fournisseur.** Quand la vente est clôturée par la notification
  (webhook) du fournisseur, `marquerPosteEncaissement` enregistre comme poste d'encaissement le nom réseau du
  fournisseur. Garder à la place le poste de saisie de la vente, ou celui de l'appareil qui a lancé le paiement.

### Demande 56 — Retrouver le nom de l'appareil après une réinstallation (P2, décision du pharmacien du 25/10)

Depuis la 4.7.1+29 (PrestigePOS 1.5.1+15), le nom de l'appareil (`X-Poste`) est **obligatoire** et gardé sur
l'appareil : une mise à jour le conserve, mais une désinstallation l'efface et il faut le ressaisir. Aucune solution
fiable n'existe côté application seule : Android 11+ empêche de relire un fichier après réinstallation sans
permission spéciale, et la sauvegarde Google manque sur la plupart des Sunmi. Le pharmacien demande donc que le serveur
garde le nom, rattaché à l'appareil.

**Empreinte de l'appareil.** L'application calcule `empreinte = SHA-256(ANDROID_ID + ":" + nom du paquet)`, en
hexadécimal minuscule (64 caractères). `ANDROID_ID` reste le même après une réinstallation (même appareil, même clé
de signature) ; il change seulement après une remise à zéro d'usine. L'identifiant en clair n'est jamais envoyé.
L'empreinte n'est pas un secret d'authentification et ne donne aucun droit.

**Routes proposées :**

| Route | Session | Rôle |
|---|---|---|
| `GET v1/appareil/nom?empreinte=<64 hex>` | **non requise** | → `200 {"nom": "Caisse mobile 1"}`, ou `200 {"nom": null}` si l'empreinte est inconnue |
| `PUT v1/appareil/nom` corps `{"empreinte": "<64 hex>", "nom": "Caisse mobile 1"}` | requise (tout utilisateur connecté) | enregistre ou remplace le nom ; → `200 {"nom": "<nom tel qu'enregistré>"}` |

- **Pourquoi la lecture sans session :** l'étape « Nom de cet appareil » a lieu au premier lancement, avant la
  connexion. Le nom n'est pas un secret (il est déjà affiché dans « Ventes terminées ») et l'empreinte (256 bits) ne
  se devine pas. Limiter le débit de cette route (par exemple 30 requêtes par minute et par adresse) et refuser en
  400 une empreinte qui n'a pas 64 caractères hexadécimaux. Si vous préférez une session pour la lecture aussi,
  l'application relira le nom juste après la connexion : dites-le.
- **Nom :** mêmes règles que `X-Poste` (`ContexteRequete.nettoyer` : lettres, chiffres, espace, point, tiret, souligné ;
  60 caractères au plus) ; nom vide refusé en 400.
- **Journal :** journaliser l'enregistrement (utilisateur, nom, date), jamais l'empreinte en entier (8 premiers
  caractères au plus).
- **Stockage :** une table `empreinte` (clé unique) → `nom`, `date de mise à jour`, `utilisateur`.
- **Sans la route** (404 ou 405), l'application garde son comportement actuel : nom pré-rempli avec la marque et le
  modèle, à confirmer.

**Ce que fera l'application** (dès que la route existe ; rien n'est fait tant que vous ne confirmez pas le format) :
1. À l'enregistrement du nom, puis à chaque connexion si le serveur ne l'a pas encore : `PUT v1/appareil/nom`.
2. Au premier lancement sans nom local : `GET v1/appareil/nom` ; si un nom revient, il est enregistré sur l'appareil
   et l'étape obligatoire est passée (l'utilisateur peut toujours le changer dans les réglages).

**Vérification :** nommer un terminal « Caisse mobile 1 », désinstaller puis réinstaller l'application : au
lancement, l'étape du nom ne s'affiche pas et la vente suivante porte « Caisse mobile 1 » dans « Ventes terminées ».

### Demande 57 — Borne de pointage sans compte : appareil enrôlé (P2, décision du pharmacien du 25/10)

**Besoin (pharmacien) :** « je veux une application spéciale qui n'a pas besoin de compte pour qu'on pointe ; le
terminal est partagé, on ne peut pas connecter ce compte, ensuite le déconnecter et connecter les comptes normaux pour
travailler, c'est trop long ; on doit pouvoir pointer, scanner un badge pour pointer ».

Le même Sunmi sert à la vente (comptes normaux, Prestige Mobile). Le pointage passera par une application séparée,
**Prestige Pointage** (paquet `com.dici.prestigepointage`). Un administrateur l'**enrôle une seule fois** ; ensuite,
plus aucune connexion. Les salariés pointent par QR, code 1D, NFC ou empreinte, avec la photo de contrôle et la file
hors ligne actuelles. La session de vente de Prestige Mobile n'est jamais touchée.

Aujourd'hui, aucune route ne permet de pointer sans session :
- les routes du terminal (demande 52) exigent une session P_SM_RH ou P_RH_POINTER ;
- `v1/user/auth-badge` ouvre une session complète du salarié ;
- les jetons `v1/mobile/*` sont liés à un utilisateur, pour 30 jours au plus.

**1. Enrôlement — `POST v1/rh/bornes`** (session ; P_SM_RH ou administrateur, sinon 403 `{interdit:true, msg}`)
- Corps : `{"empreinte": "<64 hex>", "nom": "Borne entrée"}`.
  - `empreinte` : celle de la demande 56, SHA-256(ANDROID_ID + ":" + paquet).
  - `nom` : nettoyé comme `X-Poste`, 60 caractères au plus, obligatoire.
- Réponse 200 : `{"success": true, "borneId": "<id>", "secret": "<base64url, 32 octets aléatoires>", "creeLe": "<ISO>"}`.
  - Le **secret n'est rendu qu'une fois**.
  - Il est gardé chiffré côté serveur, car le serveur doit pouvoir recalculer la signature. Utiliser la même clé
    AES que les secrets de badge.
  - Il n'est jamais journalisé.
- Erreur : 400 `{"success": false, "code": "INVALIDE", "msg"}` (empreinte ou nom invalide).
- Enrôler à nouveau la même empreinte retire l'ancienne borne et émet un nouveau secret.
- Journal : « Borne de pointage <nom> enrôlée par <utilisateur> » (empreinte : 8 caractères au plus).

**2. Appels de la borne : préfixe `v1/borne-pointage/`, sans session ni cookie** (traité par le filtre comme
`v1/mobile/`)
- En-têtes :
  - `X-Borne: <borneId>` ;
  - `X-Borne-Date: <ISO-8601 UTC>` ;
  - `X-Borne-Empreinte: <64 hex>` ;
  - `X-Borne-Signature: base64url(HMAC-SHA256(secret, CHAINE))` ;
  - `X-Poste`, comme d'habitude.
- `CHAINE` = la méthode, le chemin et les paramètres tels que reçus, la date, l'empreinte et `sha256hex(corps)`,
  séparés par `\n`.
  - Chemin et paramètres : `getRequestURI()`, puis `?` et `getQueryString()` s'il y en a.
  - Corps : les octets bruts du corps, multipart compris ; corps vide → SHA-256 de la chaîne vide.
  - Le **secret ne circule jamais**. C'est voulu : le réseau local est souvent en HTTP simple.
- **Le serveur refuse** si :
  - la borne est inconnue ou n'est pas active ;
  - l'empreinte diffère de celle de l'enrôlement ;
  - l'écart d'horloge dépasse 300 s ;
  - la signature est fausse (comparaison à temps constant) ;
  - la même signature a déjà été vue dans les 10 minutes (anti-rejeu).
- **Réseau :** limité aux adresses de l'officine par défaut, avec le même contrôle que `v1/pointage-affichage`.
  - Paramètre `KEY_BORNE_POINTAGE_RESEAU_LOCAL` : `1` par défaut ; `0` ouvre à Internet.
- **Erreurs :**
  - 401 `{"success": false, "code": "BORNE", "message"}` : inconnue, empreinte, date, signature ou rejeu, sans dire
    laquelle ;
  - 401 `{"code": "REVOQUEE"}` : borne retirée ;
  - 429 `{"code": "TROP_DE_DEMANDES"}` au-delà de 120 appels par minute et par borne, ou après 10 signatures fausses
    par minute et par adresse, avec un blocage croissant comme `LimiteConnexion`.
- **La borne n'a accès à rien d'autre** : toute autre route lui répond 401 (par exemple `v1/vente/search`).

**3. Routes de la borne** (mêmes services et mêmes règles que la demande 52)

| Route | Réponse et règles |
|---|---|
| `GET v1/borne-pointage/moi` | `{success, borneId, nom, statut, empreintesPartagees}` (test de la borne, état affiché à l'administrateur) |
| `GET v1/borne-pointage/employes` | mêmes champs réduits que pour P_RH_POINTER : `id, matricule, nom, prenoms, badge, statut` |
| `POST v1/borne-pointage/pointages` | même corps que `POST v1/rh/pointages` (`employeId, sens, jour?, heure?, motif?, id, controle:{photo, motif}`) ; idempotent par `id` ; refusé si l'heure est plus de 2 min dans le futur ou plus de 72 h dans le passé (file hors ligne) |
| `POST v1/borne-pointage/pointages/{id}/photo` | mêmes limites que `v1/rh/pointages/{id}/photo` (JPEG ≤ 150 Ko, ≤ 1024 px), seulement pour un pointage créé par **cette** borne |
| `GET v1/borne-pointage/empreintes?depuis&format` | comme `GET v1/rh/empreintes` (demande 43), seulement si `KEY_EMPREINTES_PARTAGEES = 1`, `Cache-Control: no-store`, lecture tracée dans `t_empreinte_journal` |

- Pointage enregistré :
  - `source = 'BORNE'`, `saisi_par` vide, et une nouvelle colonne `borne_id` ;
  - journal « Pointage par la borne <nom> pour <employé> », sans contenu de badge ;
  - la colonne « Saisi par » du web affiche « Borne <nom> ».
- **Empreintes (aucune nouvelle route d'enrôlement) :** l'enrôlement des empreintes reste comme aujourd'hui, soumis à
  P_SM_RH.
  - L'administrateur l'ouvre sur la borne par le code administrateur, puis une connexion **temporaire** avec son
    compte.
  - Ce n'est pas la session de la borne : elle est fermée à la fin.
  - Il utilise les routes existantes de la demande 43 si le partage est actif ; sinon les gabarits restent sur la
    borne.
  - Le secret de la borne ne sert **jamais** à enrôler, lire une photo ou gérer les badges.

**4. Page web « RH › Bornes de pointage »** (P_SM_RH)
- Liste : nom, enrôlée par et le, dernière activité et adresse, statut.
- Action **« Retirer »** : effet immédiat (401 `REVOQUEE`), journalisée.
- Une borne retirée ne se réactive pas : elle doit être enrôlée à nouveau.

**5. Tests à faire côté serveur**
- Enrôlement : droits (P_SM_RH ou administrateur, sinon 403), empreinte ou nom invalide (400).
- Secret : rendu une seule fois, absent de tous les journaux.
- Signature : valide, fausse, date hors fenêtre de 300 s, rejeu, empreinte différente.
- Révocation : borne retirée → 401 `REVOQUEE` immédiat.
- Une autre route appelée avec les en-têtes de la borne → 401.
- Horodatage : futur de plus de 2 min et passé de plus de 72 h refusés.
- Photo d'un pointage d'une autre borne refusée.
- Limites : 429.
- Réseau : adresse hors de l'officine refusée avec `KEY_BORNE_POINTAGE_RESEAU_LOCAL = 1`, acceptée avec 0.
- Idempotence par `id` ; `source = 'BORNE'` et `borne_id` enregistrés.
- `empreintes` refusé quand `KEY_EMPREINTES_PARTAGEES = 0`.

**Côté applications**
- Prestige Pointage n'est développée qu'après votre réponse.
- Le mode terminal actuel de Prestige Mobile (compte P_RH_POINTER, demande 52) reste inchangé pour les serveurs sans
  la demande 57.
- Prestige Mobile reçoit seulement un bouton « Pointer » qui ouvre Prestige Pointage.
- Si vous préférez un autre schéma d'authentification (par exemple un jeton à durée de vie longue renouvelé par la
  borne), dites-le avant de coder : l'application suivra votre format.

### Demande 58 — Fiche client : modifier ou effacer la date de naissance (P2, retour du pharmacien du 31/10)

**Besoin (pharmacien) :** « pourquoi on ne peut pas modifier ou ajouter la date de naissance d'un client quand on est
sur sa fiche ? »

**Ce qui existe (vérifié dans le code, ee179bb7)**

| Route | Ce qu'elle fait pour la date de naissance |
|---|---|
| `POST v1/ordonnance-client/client/{id}/identite {naissance, sexe}` (a2bb8cc8, 13/10) | La **complète si elle est vide**, sans jamais l'écraser : « Déjà renseigné » sinon. Prestige Mobile 4.10.1 s'en sert pour **ajouter** une date absente. |
| `POST v1/ordonnance-client/client/{id}/dossier` | Allergies et terrains seulement. |
| `POST v1/client/update-infos-client/{id}` | Ignore `dtNAISSANCE` et suppose un compte tiers payant. |
| `POST v1/client/gestion/update` (formulaire) | Réécrit **toute** la fiche (plafonds, quotas, tiers payant, remise…) : inutilisable depuis le téléphone sans risquer d'écraser d'autres champs. |
| Enregistrement d'une ordonnance (`dateNaissance`) | Reportée sur la fiche du client **standard** seulement, en effet secondaire. |

Aucune route ne permet donc de **corriger** une date fausse ni de l'**effacer** depuis la fiche client.

**Demande : étendre `POST v1/ordonnance-client/client/{id}/identite`**, sans changer le comportement actuel par
défaut :
- Corps : `{"naissance": "AAAA-MM-JJ" | "" | null, "remplacer": true}`.
  - Sans `remplacer` (ou `false`) : comportement actuel (compléter seulement).
  - Avec `remplacer: true` et une date : la date du client est **remplacée**.
  - Avec `remplacer: true` et `naissance` vide ou `null` : la date est **effacée** (`dt_NAISSANCE = NULL`), si vous
    l'acceptez ; sinon, refus explicite « La date de naissance ne peut pas être effacée ».
- Contrôles :
  - ceux de `DateNaissance.valider` : date impossible, date à venir, âge supérieur à `AGE_MAX` ;
  - droit `P_ORDONNANCE_CLIENT_MAJ`, comme aujourd'hui.
- Réponse : `{success:true, message:"Date de naissance modifiée." | "Date de naissance effacée.", naissance:"AAAA-MM-JJ" | ""}`.
- Journal : « Date de naissance du client <id> modifiée par <utilisateur> ». Ni l'ancienne ni la nouvelle date dans
  le message (donnée de santé).
- `t_client.dt_UPDATED = NOW()`, comme pour la complétion.

**Capacité, pour que l'application n'affiche « Modifier » que sur un serveur qui la gère :**
- ajouter `"naissanceModifiable": true` dans la réponse de `GET v1/ordonnance-client/client/{id}/dossier` (objet
  `client`) ou de `GET v1/ordonnance-client/droits` ;
- à vous de choisir l'emplacement, l'application lit les deux.

**Question au serveur :** la modification vaut-elle pour **tous** les types de client (assurance et carnet compris),
ou seulement pour le client standard ? Dans le code de l'ordonnance, la date d'un client assurance ou carnet est
« gérée par son propre écran ». Si seul le client standard est autorisé, renvoyer pour les autres types
`naissanceModifiable: false` et, en cas d'envoi, le refus « Date gérée par la fiche assurance du client ».

**Côté application (Prestige Mobile 4.10.1, déjà livré) :**
- Ajout d'une date absente : bouton « Ajouter » de la fiche client, saisie JJ/MM/AAAA ou calendrier, pas de date à
  venir, rien avant 1900. Envoi par la route `identite` actuelle.
- Une date déjà renseignée s'affiche JJ/MM/AAAA, sans bouton.
- Après votre réponse : bouton « Modifier » (et « Effacer » si accepté) seulement si `naissanceModifiable` vaut
  `true`, avec `remplacer: true`.
- Aucune date n'est journalisée ni gardée sur le téléphone.

---

### Plan du 08/11 (Prestige Mobile 4.11.0) — routes vérifiées dans le code (`274ee1ba`)

Le reste du plan du 08/11 se fait sans le serveur, avec ces routes :
- **Nombre de lignes des commandes** (Réception) : `int_LINE` de `GET v1/commande/list` et `GET v1/commande/list/passees`.
  `int_NBRE_PRODUIT` y est la quantité totale.
- **Réserve, saisie manuelle :** `POST v1/suggestion-reserve/creer {categorie, motifId, commentaire, items}`, qui
  respecte `X-Client-Ref`.

### Demande 59 — Réception BL : terminer un BL incomplet (entrer ce qui a été vu, écart au rapport) (P1, plan du 08/11)

**Besoin (pharmacien) :**
« saisie incomplète, permettre de continuer vu qu'on est censé saisir ce qu'on a vu à la réception ; la différence
vient en rapport et on a la possibilité de créer un retour fournisseur en attente ».

**Ce qui existe (vérifié, `CommandeServiceImpl.cloturerBonLivraison(id, avecEcart)`)**

Route : `PUT v1/commande/validerbl/{id}?avecEcart=`.

- **Sans `avecEcart`** :
  - une ligne **commencée** dont les lots sont inférieurs à la quantité commandée est refusée
    (`code: PRODUITS_NON_SAISIS`, produits nommés) ;
  - une ligne **sans aucun lot** est entrée à la **quantité commandée** (`createTLot(..., int_QTE_CMDE)`). Cela crée
    en stock des boîtes que personne n'a vues.
- **Avec `avecEcart=true`** : le contrôle est **plus strict**. Les lignes sans lot sont aussi refusées. Le paramètre ne
  permet donc pas de terminer un BL incomplet.
- **Plus loin dans la boucle** : `cmde < int_QTE_CMDE` provoque un rollback et le refus « La réception de certains
  produits n'a pas été faite ».

Aujourd'hui, aucun chemin ne permet donc d'entrer en stock **seulement** ce qui a été reçu.

**Demande : un mode « entrer le reçu » de la clôture**, sans changer les modes actuels :

`PUT v1/commande/validerbl/{id}?mode=RECU` (nom libre ; `avecEcart` garde son sens actuel). Comportement :

- **Lignes avec lots** : entrée de la **somme des lots** (UG comprises, comme aujourd'hui), même si elle est
  inférieure à la quantité commandée. On écrit :
  - `int_QTE_RECUE` = somme des lots ;
  - `int_QTE_MANQUANT` = commandé − reçu ;
  - `int_QTE_UG`.
- **Lignes sans lot** : rien n'entre en stock (**0**, jamais la quantité commandée), et `int_QTE_MANQUANT` =
  commandé.
- **Péremption obligatoire** (`KEY_ACTIVATE_PEREMPTION_DATE`) : la règle actuelle s'applique aux lots saisis
  seulement. Une ligne non reçue n'a pas de lot à contrôler.
- **Droit** : `P_ENTREE_EN_STOCK`, comme aujourd'hui.
- **Anti-doublon** : `X-Client-Ref`. Une seconde clôture du même BL est déjà refusée.
- **Réponse** :
  ```json
  {success:true, msg, ecarts:[{detailId, cip, nom, commande, recu, ug, manquant}], totalManquant}
  ```
  `ecarts` liste les lignes où reçu < commandé. La liste est vide si le BL est complet.
- **Journal** : « BL <ref> entré avec écart : n ligne(s), m boîte(s) manquante(s), par <utilisateur> ».
- **Rapport** : l'écart doit se retrouver **dans les rapports qui existent déjà**. Ce sont les « produits en avoir »
  de `GET v1/avoirs-bon/{bonId}` (et son PDF), et l'état de contrôle des achats. Ainsi le web et le mobile montrent
  la même chose. Si `avoirs-bon` ne couvre pas les manquants, ajouter `GET v1/reception/{blId}/ecarts` qui renvoie
  la même liste.

**Capacité.** Ajouter `"clotureRecu": true` dans `GET v1/reception/parametres`. Sans ce champ, l'application garde
le comportement actuel. Elle affiche quand même la liste des lignes incomplètes : elle permet de **quitter en
laissant le BL ouvert** (rien n'est entré) et d'enregistrer une anomalie (`POST v1/reception/anomalies`, D13). Elle
n'essaie jamais d'entrer un BL incomplet.

**Retour fournisseur « en attente » des manquants : le pharmacien a choisi l'option (a) le 08/11.** Un retour
fournisseur (`POST v1/retourfournisseur/new`, puis `mettre-en-attente`) **sort du stock** à la validation. Or les
boîtes manquantes ne sont **jamais entrées**. Un retour classique les sortirait une seconde fois, et le stock
deviendrait faux.

**Décision : le retour des manquants est une réclamation sans mouvement de stock.**
- **Création :** un retour en attente créé depuis le BL (`blId`), avec `motif: "MANQUANT"` ou un indicateur
  `sansSortieStock: true`. Les lignes et quantités sont celles de `ecarts`.
- **Validation :** elle n'enlève **rien** du stock. Elle sert seulement à la réclamation et à l'avoir.
- **Retours classiques :** le retour fournisseur habituel (boîtes reçues puis renvoyées : casse, péremption
  courte…) ne change pas.
- **Route :** par exemple `POST v1/reception/{blId}/retour-manquants`, qui renvoie `{success, retourId, ref}` et
  respecte `X-Client-Ref`. Un second appel sur le même BL renvoie le retour déjà créé. Le nom de la route est
  libre ; donnez-le dans la réponse.
- **Capacité :** l'application proposera « Créer un retour en attente » après la clôture seulement si le serveur
  l'annonce, avec `"retourManquants": true` dans `GET v1/reception/parametres`.
- **Tests :**
  - le stock ne bouge pas à la création ni à la validation ;
  - le retour est visible sur le web comme les autres retours en attente, avec le motif « Manquant » ;
  - un second appel ne crée pas de doublon.

**Tests attendus (CLAUDE.md) :**
- **Rapprochement** : la réponse `ecarts`, `avoirs-bon` (ou la route `ecarts`), l'état de contrôle et la base
  (`int_QTE_RECUE`, `int_QTE_MANQUANT`, `t_lot`, stock) sont identiques.
- **Bilan avant / après** : le stock augmente exactement de la somme des lots ; une ligne sans lot ne bouge rien ;
  une seconde clôture ne change rien.
- **Cohérence** : sur des BL tirés au hasard (lignes complètes, partielles, vides, avec UG), stock après = stock avant
  + reçu, et manquant = commandé − reçu, jamais négatif.
- **Non-régression** : les modes sans paramètre et `avecEcart=true` gardent exactement leur comportement.

---

### Demande 60 — Réserve : droit « Voir les suggestions de réserve » (onglet Suggestions et mobile) (P2, plan du 08/11)

**Besoin (pharmacien) :**
« ajouter un privilège sur l'onglet suggestion qui servira aussi sur le mobile ; celui qui n'a pas ce privilège ne
pourra pas voir les suggestions sur le mobile ni donc ouvrir une suggestion créée ».

**Ce qui existe (vérifié)**
- Privilèges réserve dans les migrations :
  - `P_SM_RESERVE` : le menu ;
  - `P_TRAITER_RESERVE` : V7.0.9 ;
  - `P_ANNULER_MOUVEMENT_RESERVE`.
  - **Aucun** privilège ne contrôle la **lecture** des suggestions.
- Lectures **sans droit** (session seule) :
  - `GET v1/suggestion-reserve/liste` ;
  - `en-attente` et `en-attente/count` ;
  - `{id}` ;
  - `produits` ;
  - `{id}/compte-rendu`.
- Écritures : `creer`, `ouvrir`, `traiter`… demandent `P_TRAITER_RESERVE` ou `P_SM_RESERVE`.
- `GET v1/reserve/droits` renvoie `{success, traiter, annulerMouvement}`. L'application le lit déjà.

**Demande**
1. **Nouveau privilège** `P_RESERVE_SUGGESTION`, décrit « RÉSERVE - Voir et ouvrir les suggestions de réserve
   (onglet Suggestions, mobile) ». Migration idempotente, comme V7.0.9. Les rôles qui ont déjà `P_SM_RESERVE` le
   reçoivent, pour que personne ne perde ce qu'il voit aujourd'hui. Vous pouvez choisir un autre nom : l'application
   ne lit que le booléen du point 3.
2. **Contrôle serveur**, 403 `{interdit:true, msg:"Droit manquant : Voir les suggestions de réserve"}` sans le
   privilège, sur :
   - `liste`, `en-attente`, `en-attente/count`, `{id}`, `produits`, `{id}/compte-rendu` ;
   - `{id}/ouvrir`, `{id}/traiter`, `{id}/reessayer`, lignes, suppression.
   
   Sur le web, l'onglet Suggestions et la cloche des suggestions sont masqués sans ce privilège.
3. **Capacité mobile** : ajouter `"voirSuggestions": <bool>` dans `GET v1/reserve/droits`. Champ absent (serveur
   actuel) : l'application garde le comportement actuel.
4. **Création sans le privilège : permise (décision du pharmacien du 08/11).** Un magasinier sans
   `P_RESERVE_SUGGESTION`, mais avec `P_TRAITER_RESERVE` ou `P_SM_RESERVE`, **peut créer** une suggestion manuelle
   (« demande de sortie » ou « rangement en réserve ») que d'autres traiteront.
   - `POST creer` reste soumis aux droits actuels, **pas** à `P_RESERVE_SUGGESTION`.
   - La réponse garde `{lg_SUGGESTION_RESERVE_ID, str_REF}`.
   - L'application affiche « Demande <ref> créée : elle sera traitée par une personne habilitée » et n'ouvre pas la
     suggestion. Les routes de lecture et d'ouverture lui répondent 403.

**Tests attendus :**
- profil avec et sans le privilège, sur chaque route listée (200 / 403) ;
- la migration donne le privilège aux rôles qui ont `P_SM_RESERVE`, et une seconde exécution ne change rien ;
- rapprochement : `voirSuggestions` de `v1/reserve/droits` égale la présence du privilège en base.

---

## 3. Prestige Pharmacien (`prestige_app`, 3.10.1+42)

### Réponses aux questions

**N° 2 — `POST pharma/reponses`.** L'application n'utilise aucune route `pharma/…` (aucune commande PharmaML
depuis le mobile). Avis : droit des commandes (voir § 1).

**N° 26 — `checked` de Visualisation BL : rien à faire côté serveur.**
- L'ancienne interface envoie `checked` = `TERMINE`, `NON_TRAITE` ou `EN_COURS` (texte, statut du contrôle du BL).
- La nouvelle interface envoie `checked` vide et utilise `statutControle=CONTROLE|NON_CONTROLE`, ce qui est exactement le
  filtre attendu (`TERMINE` ↔ `CONTROLE`, `NON_TRAITE` + `EN_COURS` ↔ `NON_CONTROLE`).
- `userId` est utilisé (filtre « Utilisateur » remis, seulement sur un serveur récent).

### Ce que l'application utilise (avec repli)

| N° | Utilisation |
|---|---|
| 9 | `user/droits` non utilisée : le `role` reçu à la connexion suffit |
| 22 | `?marquerLu=false` : bouton « Actualiser » du détail d'un avis |
| 23 | « Commandes en cours à jour le … » dans Prévisions |
| 25 | `detailMobile` : Mobile Money par opérateur dans le CA Global et le Détail CA |
| 26 | `userId`, `groupeId` sur `etat-control-bon/list` |
| 29 | routes `/nombre` non utilisées (aucun écran ne charge une liste pour compter) |

**Annulation.** L'ancienne idée « Pointage BL : tous les grossistes » (`tous=true`) est **annulée** ; elle
n'avait pas été transmise. Le pharmacien raisonne par grossiste ou par groupe de grossistes.

### Demande 45 — Pointage BL : grossiste sur chaque pièce et montant de chaque grossiste d'un groupe (P2)

**Pourquoi.** `GET /pointage-bl?groupe=<id>` fonctionne déjà (`PointageBLRessource.criteres`,
`PointageBLService.grossistesDuGroupe`, groupes par `GET /common/groupefournisseurs`). Mais les pièces ne disent
pas à quel grossiste elles appartiennent, et la réponse ne donne que le total du groupe. Le pharmacien doit
refaire la recherche grossiste par grossiste.

**A. Sur chaque pièce** (recherche par grossiste ou par groupe) : `grossisteId` (`t_grossiste.lg_GROSSISTE_ID`)
et `grossiste` (`str_LIBELLE`). Le grossiste est connu dans la boucle
`for (String g : grossistes) toutes.addAll(pieces(g, …))` de `PointageBLService.liste`.

**B. Recherche par groupe seulement** (`groupe` sans `grossiste`) : tableau `parGrossiste`, un élément par
grossiste du groupe ayant au moins une pièce sur la période, trié par libellé :

```json
"parGrossiste": [
  {"grossisteId": "G1", "libelle": "COPHARMED", "totalBl": 1250000, "totalAvoirs": -35000, "net": 1215000,
   "pieces": 14, "pointes": 9, "nonPointes": 5}
]
```

Règles :
- mêmes règles que les totaux actuels : montants HT entiers, avoirs en négatif, `net = totalBl + totalAvoirs` ;
- pièces `RECEPTION` comptées dans les montants et dans `pieces`, pas dans `pointes` / `nonPointes` ;
- calcul sur toutes les pièces de la période **quel que soit `etat`** ;
- les sommes égalent les totaux du groupe ;
- recherche par grossiste : pas de `parGrossiste`.

**C. Facultatif** : dans `GET /pointage-bl/pdf` d'un groupe, une colonne « Grossiste » et un sous-total par
grossiste.

**Compatibilité.** L'application 3.10.0 et suivantes est déjà prête : elle affiche « Par grossiste du groupe »
si `parGrossiste` est présent. Sinon, elle le calcule à partir de `grossisteId`. Sinon, elle indique que ce
serveur ne le fournit pas encore.

**Vérification.**
```
curl -s -b cj "$B/pointage-bl?groupe=<groupe de 2 grossistes>&du=2026-10-01&au=2026-10-15&etat=TOUS"
curl -s -b cj "$B/pointage-bl?groupe=<même groupe>&du=2026-10-01&au=2026-10-15&etat=NON_POINTES"
curl -s -b cj "$B/pointage-bl?grossiste=<un grossiste du groupe>&du=2026-10-01&au=2026-10-15&etat=TOUS"
```

Résultats attendus :
- chaque pièce a son grossiste ;
- les sommes de `parGrossiste` égalent les totaux ;
- `parGrossiste` est identique entre `TOUS` et `NON_POINTES` ;
- la recherche par grossiste n'a pas de `parGrossiste`, et ses montants égalent l'élément du même grossiste.

---

### Demande 55 — Péremptions courtes : dire si le compte peut changer le statut (P3, facultatif)

L'écran « Péremptions courtes » de Prestige Pharmacien 3.15.0 lit
`GET v1/reception/peremptions-courtes?du=&au=[&grossiste=][&statut=]` → `{total, valeur, data: [...]}`. Il change le
statut par `PUT v1/reception/peremptions-courtes/{id}/statut?statut=A_TRAITER|RECLAME|AVOIR_RECU`, que le serveur
réserve au droit `P_BL_MOBILE_ACCEPTER_PEREMPTION_COURTE`.

Aujourd'hui, l'application ne sait qu'après un premier 403 que le compte n'a pas ce droit ; elle masque alors
l'action. Proposition rétrocompatible : ajouter à la réponse de la liste `"peutChangerStatut": true|false`, au même
niveau que `total` et `valeur`. L'application masquera l'action d'emblée. Sans ce champ, elle garde son comportement
actuel.

---

## 4. Prestige Inventaire (`prestinv`, 4.15.0+14)

### Ce que l'application utilise (avec repli)

| N° | Utilisation |
|---|---|
| 10 | `droits.creerInventaire` décide qui crée ; 403 `interdit` → « Droit manquant : Créer un inventaire » |
| 20 | `lgInventaireId` utilisé directement |
| 21 | 500 → « Erreur du serveur », jamais une liste vide |
| 30 | `rayons/etat` : emplacements et état de tous les rayons en une requête |
| 37 | versement en lots de 200 avec `cle` gardée sur le terminal ; `inconnu` / `ambigu` repris produit par produit |
| 8 | 404 / 409 / 400 / 403 de `PUT ws/inventaires/details` : refus lisible, jamais renvoyé en boucle |

**Contradiction 3 (PUT details exige une session) : vérifié.**
- Depuis la 4.9, une quantité est écrite sur le terminal avant l'envoi, et un 401 la garde en attente jusqu'à la reconnexion.
- Les terminaux antérieurs à la 4.9 doivent être mis à jour.

**Inventaire créé depuis une collecte (décision du pharmacien).** « 4 produits de 4 emplacements → comme
Prestige : emplacement = tous, l'inventaire des 4 produits, et à l'ouverture seulement leurs emplacements. »
L'application reprend la méthode de l'**inventaire unitaire** de Prestige :
1. recherche de chaque code (`GET v1/produit-search/fiche`) ;
2. création sur les emplacements de ces produits, toutes les lignes non retenues ;
3. `POST v1/inventaire/lignes/retenue` des seuls produits collectés.

Sur un serveur sans `lignes/retenue`, l'application **refuse la création** (décision du pharmacien).

### Demande 46 — Créer un inventaire limité à une liste de produits, en une requête atomique (P1)

**Constat.**
- La méthode actuelle demande 3 requêtes et n'est pas atomique : une coupure entre la création et la retenue laisse un inventaire vide.
- Elle insère aussi tous les produits des emplacements concernés : des milliers de lignes inutiles pour 4 produits.

**Demande.** Champ facultatif `produits` dans `POST v1/inventaire/creation` :

```json
POST /api/v1/inventaire/creation
{"str_NAME":"Collecte du 15-10-2026 09.30","str_TYPE_TRANSACTION":"Emplacement",
 "produits":["<lg_FAMILLE_ID>","3400930000001","8050457"]}
→ {"success":1,"lignes":2,"lgInventaireId":"…","libelle":"…","inconnus":["8050457"]}
```

- `produits` non vide : l'inventaire ne contient que ces produits.
  - une ligne par produit, à l'emplacement de stock de l'utilisateur, stock théorique repris ;
  - les lignes sont retenues dans la même transaction ;
  - chaque élément est un `lg_FAMILLE_ID` ou un code tel que scanné, avec les mêmes règles que le versement (37).
- `inconnus` liste les éléments non retrouvés ou ambigus. S'ils sont tous inconnus : refus, aucun inventaire.
- `produits` absent : comportement actuel. `valeurs` reste possible en plus (intersection).
- Limite de 500 produits (413 au-delà). Droit `P_CREER_INVENTAIRE`.
- Détection par l'application : la réponse contient `inconnus`, même vide.

### Demande 47 — `ws/inventaires/rayons` et `inventaire/criteres` : seulement les rayons à compter (P2)

**Constat.** `fetchRayon` et `criteresInventaire` groupent toutes les lignes, retenues ou non. Un inventaire
unitaire fait dans Prestige montre donc tous les emplacements de l'officine, presque tous vides.

**Demande.**
- Ajouter `AND o.boolINVENTAIRE = true` à `fetchRayon`.
- Pour `rayons/etat` : `HAVING totalProduits > 0`, ou un paramètre `aCompter=1`.

Sans effet sur les inventaires ordinaires.

### Demande 48 — `POST v1/inventaire/lignes/retenue` : droit et session (P1, sécurité)

**Constat.**
- La route ne vérifie aucun droit : toute session peut retenir ou écarter des lignes de n'importe quel inventaire ouvert, et donc changer ce qui sera clôturé.
- Sans session, elle répond 200 au lieu de 401.

**Demande.**
- Droit `P_CREER_INVENTAIRE`, ou celui du menu « Travaux d'inventaire » → 403 `{interdit:true, msg}`.
- Inventaire clôturé → 409 `INVENTAIRE_CLOTURE`.
- Sans session → 401.

L'application gère déjà ces trois réponses.

### Demande 49 — Versement en lot (37) : autres formes du code (P3, facultatif)

Avant de répondre `inconnu`, essayer aussi l'EAN-13 tiré d'un GTIN-14 (`0` + EAN-13), et le CIP7 tiré d'un
EAN-13 `34009 + CIP7 + clé`.

Exemple : `3400935955838` d'un produit au CIP7 `3595583` → `ok`.

### Demande 50 — Rappel de la demande 27 : lecture de l'auteur des saisies (P2)

Toujours attendu : `auteurId`, `auteurLogin`, `auteurNom` dans les 7 routes `ws/inventaires/details*`
(l'écriture est faite). L'application les affichera dans l'historique et les écarts.

### Tests serveur suggérés (Inventaire)

1. **46** :
   - listes `produits` de 1, 4 (sur 4 emplacements) et 500 éléments → exactement ces lignes, retenues ;
   - `rayons` → leurs emplacements seulement ;
   - coupure au milieu → aucun inventaire ;
   - 501 éléments → 413.
2. **47** :
   - inventaire unitaire avec 3 lignes retenues sur 2 emplacements → `rayons` = ces 2 emplacements ;
   - inventaire ordinaire → inchangé.
3. **48** : sans le droit → 403 ; inventaire clôturé → 409 ; sans session → 401.
4. **49** : `3400935955838` → `ok`.

### Demande 61 — Suites des demandes 59 et 60 (P1 pour le point 1, P2 pour les autres)

**1. Fusion et déploiement (P1)**

Les deux branches ne sont pas fusionnées dans `claude/new-session-xm8ptu`. Tant qu'elles ne le sont pas et que les
migrations `V7.2.60`, `V7.2.61` et `V7.2.70` ne sont pas passées sur le poste de l'officine, l'application ne
propose aucune de ces fonctions.

Conséquence de la migration `V7.2.70` manquante : toutes les routes de lecture et d'action des suggestions répondent
403 à tout le monde, alors que la clôture tolère l'absence du droit en base. Demande : appliquer la même tolérance
aux routes (droit absent de la base = pas de contrôle, comme pour la clôture), ou garantir que `V7.2.70` passe avec
le code.

Sur les actions, le contrôle du droit passe aussi avant celui de la session. Une requête sans session doit répondre
401, pas 403.

**2. Retour des manquants abandonné (P2)**

`POST v1/reception/{blId}/retour-manquants` cherche un retour existant en excluant seulement les retours supprimés
(`delete`). Un retour des manquants **abandonné** (`is_Abandoned`) est donc renvoyé avec `deja:true`, et on ne peut
plus jamais réclamer les manquants de ce BL.

Demande : un retour abandonné ne compte plus ; un nouvel appel crée un nouveau retour. Le refus (`is_Refused`)
reste, lui, renvoyé avec `deja:true`, puisqu'il se corrige.

**3. Réponse `deja:true` (P2)**

La réponse `deja:true` ne contient ni `lignes` ni `totalManquant`. Demande : la même forme que la création
(`{success, deja, retourId, ref, statut, lignes, totalManquant, route, msg}`).

**4. Notices contradictoires (P2)**

La notice de la demande 60 dit que la fenêtre « Réserve après entrée » n'est pas traitée. Pourtant, la branche de
la demande 59 renvoie déjà `reserve: []` sans le droit. Dites-nous laquelle fait foi après la fusion. Le mobile ne
lit pas ce champ, donc ce point ne le concerne pas.

**Tests attendus :**
- un retour abandonné puis un nouvel appel → un nouveau retour (`deja:false`) ;
- `deja:true` → mêmes champs que la création ;
- sans session → 401 sur toutes les routes de `suggestion-reserve` ;
- base sans `P_RESERVE_SUGGESTION` → comportement d'avant la demande 60.

### Demande 62 — Client des ventes comptant et paiement mobile money de la borne (P2 ; P1 pour le point 3)

Code lu en lecture seule : `integration/recette-2026-10-29` (810d114a), `plan0911` (238d5a86), `main` (4cf690f2).
Applications : Prestige Mobile 4.13.1+44, PrestigePOS 1.11.1+30.

**1. Recherche d'un client par son numéro (P2)**

`POST v1/client/add/lambda` range le téléphone dans `strADRESSE` (`ClientServiceImpl.createClient` :
`tc.setStrADRESSE(...)`, `strTELEPHONE` jamais rempli). Mais `GET v1/client/lambda?query=` ne cherche les numéros que
dans `strTELEPHONE` (`ClientServiceImpl.findClientLambda` : `cb.like(sansSeparateurs(cb, root.get(TClient_.strTELEPHONE)),
numero)`, motif de `RechercheClient.motifChiffres`). Un client créé depuis le poste (fenêtre « client rapide »), le
téléphone ou la borne n'est donc **jamais retrouvé par son numéro**, alors qu'il l'est par son nom.

Demande (recommandée) : à la création rapide, recopier aussi le numéro dans `strTELEPHONE` quand `strADRESSE`
ressemble à un numéro (même règle que `SalesServiceImpl.telephoneVente` : chiffres, `+`, espaces, points, tirets,
au moins 6 chiffres), et rattraper les fiches existantes (type 6, `strTELEPHONE` vide, `strADRESSE` numérique). Si vous
préférez ne pas toucher aux fiches : chercher aussi dans `strADRESSE` (même `sansSeparateurs`, mêmes conditions).
La première option garde une seule source pour le téléphone (ventes, ordonnancier, SMS) ; la seconde suffit à la
recherche.

**2. Type du client rapide (P2)**

Le pharmacien a confirmé que les applications envoient `lgTYPECLIENTID: "6"` (client standard) à la création,
comme le formulaire du poste. Sans type, `createClient` pose `new TTypeClient(null)` : le client est créé sans type
(ou la création échoue selon la base) et `findClientLambda` (filtre `lgTYPECLIENTID = STANDART_CLIENT_ID`) ne le
trouve pas. Demande : **type 6 par défaut** quand `lgTYPECLIENTID` est absent ou vide (`controleClientRapide` /
`createClient`).

**3. Paiement mobile money de la borne avec un compte borne au profil prévente (P1)**

Constat (retour du pharmacien du 15/11) : l'option des applications « Proposer le paiement mobile money » était
active, mais la borne ne le proposait pas. Le serveur n'a **aucun droit ni paramètre propre** à la validation par
mobile money : `PaiementsMobileRessource.creer` exige, pour `cloturer:true`, le droit « Terminer une vente »
(`Constant.PRIVILEGES_CLOTURE_VENTE` : P_SM_CLOTURER_CAISSE, P_SM_DEPOT_EXTENSION, P_BT_MODIFICATION_DE_VENTE), que le
compte de la borne (profil prévente) n'a pas — et qu'on ne veut pas lui donner (il ouvrirait la caisse et les autres
clôtures).

Depuis Prestige Mobile 4.13.1 / PrestigePOS 1.11.1, la borne propose le mobile money à ce compte avec
`cloturer:false` (permis par le serveur) : le client paie, la vente reste une **prévente payée**, terminée au
comptoir. Demandes :

- a. un droit dédié, par exemple `P_BORNE_PAIEMENT_MOBILE` (« Clôturer une vente payée par mobile money »), accepté
  par `creer` pour `cloturer:true` **en plus** de `PRIVILEGES_CLOTURE_VENTE`, et la clôture automatique
  (`PaiementsMobileService.cloturer`) faite pour ce compte ; il figure dans `GET v1/user/droits` comme les autres
  (les applications l'utiliseront dès qu'il apparaît : `cloturer:true` si ce droit OU « Terminer une vente ») ;
- b. tant que la vente n'est pas clôturée : que le poste montre, dans « Préventes à encaisser », qu'une prévente est
  **déjà payée** par mobile money (montant, opérateur, n° de paiement) et la termine avec ce mode, sans redemander
  l'argent — dites-nous si c'est déjà le cas ;
- c. dans la clôture automatique, `clientId` reçoit le code de l'opérateur (`op.code()`, ex. « wave ») : même défaut
  que celui corrigé dans les applications (sans effet, client inconnu). Demande : envoyer le client de la vente
  (`tp.getClient()`) ou rien, pour que le client rattaché à la borne garde nom et téléphone sur la vente.

**Tests attendus :**
- `POST v1/client/add/lambda {strFIRSTNAME, strLASTNAME, strADRESSE:"07 00 00 99 99"}` → retrouvé par
  `GET v1/client/lambda?query=0700` et par `?query=07000099` ; fiche existante rattrapée retrouvée de même ;
- création sans `lgTYPECLIENTID` → client de type 6, retrouvé par son nom ; type inconnu → toujours refusé ;
- compte avec `P_BORNE_PAIEMENT_MOBILE` seul : `cloturer:true` accepté, vente clôturée à la confirmation ; sans aucun
  des droits : `cloturer:true` → 403 `interdit`, `cloturer:false` → paiement créé (inchangé) ;
- `GET v1/user/droits` du compte borne → contient `P_BORNE_PAIEMENT_MOBILE` ;
- prévente payée par mobile money (`cloturer:false`) → signalée payée au poste, terminée avec le mode de l'opérateur,
  une seule fois ;
- clôture automatique d'une vente avec un client rattaché → `lg_CLIENT_ID` et nom du client gardés.

État au 16/11 (intégration 1991fe41) : non traité — createClient remplit seulement strADRESSE (ClientServiceImpl.java:109,164), findClientLambda cherche dans strTELEPHONE (:255), type sans défaut (:110,:165), PaiementsMobileRessource inchangé.

**État au 19/11 : traitée sur `correctif/demande62-1911` (fb0a3cc2), en attente de fusion** dans
`integration/recette-2026-10-29` (l'officine n'en dispose pas encore).
**Mise à jour du 19/11 (soir)** : fusionnée dans `integration/recette-2026-10-29` (76aa5fc1, avec la demande 63) et
déployée en officine ; contrat inchangé (vérifié). Code vérifié en lecture seule ; applications
Prestige Mobile 4.15.0+46 et PrestigePOS 1.13.0+32, qui ne l'utilisent que si le serveur le fournit :

- points 1 et 2 : recherche aussi dans `strADRESSE` (fiches non reprises), type 6 par défaut — rien à changer dans les
  applications (elles envoient déjà `"6"`) ;
- point 3a : `P_BORNE_PAIEMENT_MOBILE` (migration V7.6.41.1911, donné à aucun rôle) accepté pour `cloturer:true`, lu
  dans `GET v1/user/droits` ; les applications envoient `cloturer:true` avec ce droit ou « Terminer une vente »,
  sans ouvrir « Terminer une vente » ; un 403 est refusé avant toute création, d'où un seul nouvel essai
  `cloturer:false` ; « vente terminée » seulement sur `cloture:true` (sans caisse ouverte pour le compte de la borne :
  ticket « PAYÉE ») ;
- point 3b : `paiementMobile` et `typeReglementAttente` lus (`ventestats/{id}`, `ventestats/preventes`), mode imposé,
  refus `paiementMobile:true` affiché tel quel ;
- point 3c : `clientId` de la vente dans la clôture automatique : vérifié, rien côté applications.

Remarques : le droit n'est lu qu'à la connexion (reconnecter la borne après l'avoir donné) ; une prévente payée dont
le net a **baissé** sous le montant payé n'a pas de chemin de clôture (retour du 19/11 transmis à
part) ; `cloturer/assurance` n'est pas contrôlé (dit dans la notice).

### Demande 63 — Ticket 58 / 80 mm dessiné par le serveur et remise sur les ventes du mobile (P1 pour les points 1 et 2, P2 pour les autres)

Code lu en lecture seule le 19/11/2026 : `integration/recette-2026-10-29` (f0282bf0, et 1991fe41 envoyé en officine),
`main` (4cf690f2), `claude/ticket-finalisation` (8b510a5b), `plan/14112026` (eacb21a3) et la `SalesRessource` de toutes
les branches du dépôt. Applications : Prestige Mobile 4.14.0+45, PrestigePOS 1.12.0+31.

**1. Route de l'image du ticket : absente du serveur (P1)**

La demande de la session principale du 19/11 (« ticket 58 mm (terminal) et 80 mm (tablette), identique au web »)
décrit `GET v1/vente/ticket/{type}/{id}/image?largeur=58|80&dpi=203`
→ `{success, largeur, tickets:[{modele, png, largeurPoints, hauteurPoints}]}`. **Aucune branche ne l'a** :
`SalesRessource` n'a que `ticket/vno`, `ticket/vno/{id}`, `ticket/prevente/{id}`, `ticket/vo`, `ticket/vo/{id}` (qui
impriment sur l'imprimante du serveur) et les aperçus JSON `ticket/vo/{id}/apercu`, `apercu-combine`,
`ticket/vo/apercu-cloture`, `ticket/vno/{id}/apercu` ; seul `ModeleTicketRessource.apercu` dessine une image PNG
(exemple, pas une vente). Les applications 4.14.0 / 1.12.0 appellent déjà la route (type `vno`, `vo`, `prevente`) :
404 / 405 → gabarit local corrigé (pas de régression), réponse conforme → impression des PNG telles quelles. Demandes :

- a. créer la route comme décrite (lecture seule, rien vers le spouleur, 401 / 403 `interdit` / `success:false`) ;
- b. type `prevente` : le ticket de prévente avec son QR code (`TicketPrevente`, `ModeleTicket.PREVENTE`) ;
- c. vente au comptant différée et ventes à crédit (carnet) : même route (types `vno` / `vo`), le règlement différé
  n'est pas imprimé par les applications ;
- d. dites-nous la date de déploiement en officine : le gabarit local du mobile sera alors retiré (une seule mise en
  page), comme le demande la session principale.

**2. Remise sur une vente : aucun droit dédié (P1)**

`POST v1/vente/remise {venteId, remiseId}` (`RemiseServiceImpl.addRemise`) n'est contrôlée que par la session : tout
compte connecté peut remiser une vente, au poste comme depuis une application. Les applications 4.14.0 proposent la
remise (mêmes choix que le web, `GET v1/common/remises-client`) aux comptes qui peuvent **terminer une vente**
(repli prudent), ou à un droit dédié s'il apparaît. Demande : un droit `P_REMISE_VENTE` (« Remise sur une vente »)
contrôlé par `vente/remise` (403 `interdit` sans le droit) et listé dans `GET v1/user/droits`. Les applications le
lisent déjà.

**3. Retrait d'une remise quand le client a une remise sur sa fiche (P2)**

`SalesNetComputingServiceImpl.calcule` prend `op.getRemise()`, **à défaut `op.getClient().getRemise()`** : après
`vente/remise {remiseId:null}`, la remise de la fiche du client s'applique de nouveau à la vente assurance / carnet.
Le vendeur ne peut donc pas retirer la remise d'un client qui en a une. Dites-nous si c'est voulu (règle de
l'officine) ; sinon, une façon de dire « sans remise » pour la vente (par exemple `remiseId:"0"`).

**4. net/vno sans `remiseId` efface la remise de la vente (P2, information)**

`shownetpayVno(SalesParams)` remet `intPRICEREMISE` à 0 quand `remiseId` est vide (audit VC-06) ; les applications
envoient donc la remise choisie à chaque calcul du net. À garder tel quel ; signalez-nous tout changement.

**5. Réponse de `vente/remise` (P2)**

`addRemise` répond toujours `success:true` (même pour un `remiseId` inconnu : la remise devient nulle) et
`{success:false, msg:"Erreur::: L'Opération n'a pas aboutie"}` pour une vente inconnue. Demande : refuser un
`remiseId` inconnu et une vente déjà clôturée avec un message clair, et renvoyer le net recalculé
(`data` de `net/vno` ou `net/assurance`) pour éviter le second appel.

**Tests attendus :**
- `GET v1/vente/ticket/vno/{id}/image?largeur=58` → un PNG de 384 points ; `largeur=80` → 576 ; `largeur=57` → 384 ;
  `largeur=100` → 576 ; `type=vo` d'une vente assurance à deux organismes → tickets dans l'ordre d'impression ;
  `type=prevente` → QR dans l'image ; rien en base, rien vers l'imprimante du serveur ;
- compte sans `P_REMISE_VENTE` : `vente/remise` → 403 `interdit` ; avec : `success:true` ; `GET v1/user/droits` le liste ;
- vente assurance d'un client avec remise sur sa fiche, `remiseId` « sans remise » → remise 0 ;
- `vente/remise` avec un `remiseId` inconnu ou sur une vente clôturée → `success:false` et message.

**Tests côté applications (faux serveur, contrat ci-dessus) :** `test/ticket_vente_serveur_test.dart`,
`test/remise_ticket_vo_test.dart`, `test/remise_ticket_integration_test.dart`, `test/remise_ticket_e2e_test.dart`,
`test/reseau/remise_ticket_reseau_test.dart`.

**État au 19/11 : traitée sur `correctif/demande63-1911` (bb6b4604), en attente de fusion** dans
`integration/recette-2026-10-29` (l'officine n'en dispose pas encore ; date de déploiement à fixer par le pharmacien).
**Mise à jour du 19/11 (soir) : fusionnée** avec la demande 62 dans `integration/recette-2026-10-29` à 76aa5fc1 et
**déployée en officine** (WAR `prestige-officine-2026-11-19-76aa5fc1b`). Contrat vérifié inchangé après la fusion
(`Constant.java` garde `P_BORNE_PAIEMENT_MOBILE` et `P_REMISE_VENTE`). Les applications gardent la détection et le
gabarit local en repli 404 / 405 (autres officines, sauvegardes plus anciennes) ; retrait du gabarit prévu dans une
version suivante.
Code vérifié en lecture seule (`git diff o/integ...o/d63`, notice `REPONSE_DEMANDE63_2026-11-19.md`) ; applications
Prestige Mobile 4.15.1+47 et PrestigePOS 1.13.1+33, qui ne l'utilisent que si le serveur le fournit (sinon tout reste
comme en 4.15.0 / 1.13.0) :

- point 1 : route `GET v1/vente/ticket/{vno|vo|prevente}/{id}/image` lue à sa forme exacte (`dpi` en plus, ignoré) ;
  pas de `vo-combine` (retiré des applications) ; 400 → gabarit local ; 200 `{success:false}` → message affiché tel
  quel avec « Réimprimer », « Ticket de l'application », « Fermer » ; 404 / 405 → gabarit local ;
- point 2 : `P_REMISE_VENTE` lu dans `GET v1/user/droits` ; 403 « Droit manquant : Remise sur une vente » affiché tel
  quel ; zone Remise masquée seulement quand les droits sont lus ET que le serveur est prouvé (droit vu dans une liste,
  403, réponse JSON de la route image, `data` de `vente/remise`) — jamais sur la seule absence du droit ;
- point 3 : « Retirer » et « SANS REMISE » envoient `remiseId:"0"` à un serveur prouvé, `null` sinon ;
- point 5 : refus `{success:false, msg}` affichés tels quels ; `data` du comptant utilisé (pas de second `net/vno`) ;
  `net/assurance` relu pour l'assurance / le carnet.

Remarques :
- **Image en niveaux de gris, pas 1 bit** (`TYPE_BYTE_GRAY`, texte lissé), contrairement à la demande : les
  applications la convertissent en 1 bit (seuil 128, sans tramage, testé sur le texte et le QR) avant `GS v 0`, Sunmi
  compris. Si vous préférez fournir le 1 bit vous-mêmes, dites-le : la conversion d'un PNG déjà noir et blanc ne change
  rien.
- Bord : `BORD_IMAGE = 1` est en unités du dessin (1/72 pouce), soit ≈ 2,8 points d'imprimante à 203 dpi de chaque
  côté, pas 1 point ; sans effet pour les applications (largeur totale exacte 384 / 576).
- `success:false` des ventes inconnues ou non terminées : « Ticket introuvable : » suivi du message brut de l'exception
  Java, affiché tel quel au vendeur ; un message rédigé (comme pour `vente/remise`) serait plus clair.
- Sur l'intégration d'aujourd'hui, `remiseId:"0"` est accepté (`success:true`), écrit tel quel dans `lg_REMISE_ID` et
  ne retire pas la remise de la fiche (et `VenteDTO.remiseDepot` vaut alors 0 au lieu de null) : les applications ne
  l'envoient donc qu'à un serveur prouvé. `ventestats/{id}` relit une vente « 0 » avec `lgREMISEID` vide (remise de la
  vente nulle) : géré.
- `data` de `vente/remise` vient de `shownetpayVno(vente)` : mêmes montants que `net/vno`, mais sans
  `lgPREENREGISTREMENTID` ni `strREF` au premier niveau, et la variante « sans remise » ne remet pas `intPRICEOTHER`
  comme le fait `net/vno` ; sans effet pour les applications.
- `GET v1/user/droits` ne liste que les droits de la session : aucun moyen direct de savoir si le serveur connaît
  `P_REMISE_VENTE` pour un compte qui ne l'a pas. Une capacité (par exemple `remiseVente:true` dans
  `GET v1/app-vente/capacites`) permettrait de masquer la zone dès la connexion au lieu d'attendre un 403.

### Demande 64 — Prévente payée par mobile money dont le net a baissé (P2)

**État au 19/11 : traitée sur `correctif/demande64-1911` (d6cf51fa5), en attente de fusion.** **Mise à jour du 19/11
(soir) : fusionnée dans l'intégration (5f0ab46f, fusion 67efe9cd), déploiement en officine non confirmé.** Contrat
vérifié inchangé à 5f0ab46f. Règle du pharmacien : payer à la borne par
mobile money termine la vente (ni avoir, ni remboursement). Contrat vérifié dans le code :
- `POST v1/paiements-mobile` `cloturer:true` → refus `{success:false, message:"Paiement mobile money impossible : …"}`
  (HTTP 200) avant toute création ;
- panier verrouillé (payé, ou en cours non expiré) → `{success:false, msg}` ;
- `remove/vno/item` répond aussi `{success:false, msg}` (avant : 500 sur une vente terminée).

Prestige Mobile 4.15.2+48 / PrestigePOS 1.13.2+34 :
- borne : toujours `cloturer:true`, plus aucun repli `cloturer:false`, et pas de mobile money sans droit de clôture ;
- refus « paiement impossible » → ticket de prévente et « payez à la caisse » ;
- comptoir : refus du verrou affichés tels quels, ancienne interface comprise.

Remarques : `TRANSMISSION_SERVEUR_2026-11-19_demandes64_65_retour.md`.

Cas : la borne a encaissé 4 125 F (`statut = paye`, non clôturée), puis le comptoir retire un article : le net passe à
3 000 F, sous le montant payé.

- `ClotureComptoir.refus` exige que le mode de l'opérateur porte **exactement** le montant payé (4 125 F).
- Une clôture qui le fait porte donc plus que le net. Ce que fait alors `updateVenteClotureComptant` (montant rendu ?
  refus ?) n'est pas défini.
- Il n'existe aucun chemin pour rembourser l'écart ou faire un avoir.

Prestige Mobile 4.15.0+ bloque ce cas avec un message : « Remettez le panier au montant payé, ou voyez le responsable ».

Demande : dire la conduite à tenir. Soit refuser explicitement toute modification du panier d'une prévente payée
(ajout seulement), soit prévoir l'écart (avoir ou remboursement).

Tests attendus : prévente payée de 4 125 F ramenée à 3 000 F, puis clôture avec Wave 4 125 F → réponse définie
(refus avec message, ou avoir de 1 125 F), rien d'écrit à moitié.

### Demande 65 — Image du ticket : ne pas dépendre de l'imprimante du poste serveur (P1, avant la fusion de `plan/support-1811`)

**État au 19/11 : traitée sur `plan/support-1811` (f8ef5afa6), en attente de fusion.** **Mise à jour du 19/11
(soir) : fusionnée dans l'intégration (5f0ab46f), déploiement en officine non confirmé.** À 5f0ab46f,
`sansImprimante` exclut aussi `PAPIER_IMAGE` : l'image n'est jamais refusée faute d'imprimante. Vérifié sur la branche :
`sansImprimante(ps) = ps == null && APERCU.get() == null` dans les 11 contrôles R1. Le contrat de la route image ne
change pas : aucun changement dans les applications. La route image (demande 63) n'est pas sur `plan/support-1811`.
Elle sera couverte à la fusion : un seul conflit annoncé, dans `GenerateTicketServiceImpl`.

Code lu : `plan/support-1811` (20c8f515, 19/11), pas encore fusionnée ; intégration `76aa5fc1` (déployée le 19/11).

- `GET v1/vente/ticket/{type}/{id}/image` (`SalesRessource.imageTicket`) construit les tickets par
  `GenerateTicketServiceImpl.documentsTicket`, qui rejoue `lunchPrinterForTicket`, `lunchPrinterForTicketVo` et
  `imprimerTicketPrevente` en mode aperçu (`APERCU`, `PAPIER_IMAGE`). Sur `76aa5fc1`, ces méthodes vont jusqu'au bout
  même sans imprimante (`findImprimanteByName(null)` renvoie `null`) : l'image ne dépend pas d'une imprimante.
- Le correctif R1 de `plan/support-1811` (2bf92aba) ajoute dans ces mêmes méthodes, **avant** la construction du
  ticket : `if (printService == null) return imprimanteAbsente();`.
- Une fois fusionné, sur un poste serveur sans imprimante (cas du 16/11, Payara en service sans imprimante par
  défaut), aucun document n'est capturé : `apercu` lève « Imprimante … » et la route renvoie
  `{success:false, msg:"Ticket introuvable : …"}`. **Le mobile et la borne ne recevraient plus aucune image**, alors
  qu'ils impriment sur leur propre imprimante. Prestige Mobile 4.15.1 afficherait alors le message, avec
  « Ticket de l'application » en secours. Le ticket ne serait donc plus identique au web.
- La branche part de `f0282bf0` : elle ne contient pas la demande 63. La fusion devra réunir les deux `ChoixImprimante`
  (`rest.service.impl` et `rest.service.ticket`).

Demande : en mode aperçu ou image (`APERCU.get() != null` ou `PAPIER_IMAGE.get() != null`), ne pas faire le contrôle
`imprimanteAbsente` : il ne vaut que pour une impression réelle sur l'imprimante du serveur.

Tests attendus : poste serveur sans aucune imprimante (ni par défaut, ni installée, ni déclarée) →
`GET …/vno/{id}/image`, `…/vo/{id}/image` et `…/prevente/{id}/image` renvoient `success:true` en 58 et 80 mm ;
`POST ticket/vno/{id}` renvoie `imprimanteAbsente:true` (correctif R1 gardé) ; mêmes résultats pour les aperçus JSON.

### Demande 66 — Taux des organismes : jamais plus de 100 % au total, sur TOUS les tickets (P2)

**Transmise le 20/11** (Prestige Mobile V3 5.1.0+51, PrestigePOS 1.14.0+37 ; fichier autonome
`TRANSMISSION_SERVEUR_2026-11-20_demande66.md`). Code lu : intégration 5f0ab46f.

Cas du 20/11 : un client a deux organismes, 80 % (principal) et 30 % (complémentaire). Le ticket imprime
« 80 % » et « 30 % » (110 %). Le pharmacien veut, comme sur le web : principal 80 %, complémentaire **20 %**. Les
parts (montants) ne changent pas, seul le taux affiché change.

Ce qui est déjà juste (vérifié à 5f0ab46f) :

- Ticket de vente assurance (`lunchPrinterForTicketVo`, image `GET v1/vente/ticket/vo/{id}/image` comprise) : le
  bloc client passe par `ConversionTicket.clients` (`rest/service/ticket/ConversionTicket.java`, l. 369-395), qui
  applique `CreditLigne.tauxAffiches` (`rest/service/ticket/CreditLigne.java`, l. 207-228, retour du 05/11) aux taux
  lus dans `generateDataTiersPayant` (« NOM   80% :: … »). Résultat : 80 % et 20 %.
- Lignes produit (« Taux … % : part ») : bornées ligne par ligne dans `GenerateTicketServiceImpl` (l. 420-431,
  même règle).

Ce qui imprime encore le taux brut du contrat :

1. **Ticket de prévente assurance / carnet** (`imprimerTicketPrevente`, image `GET v1/vente/ticket/prevente/{id}/image`
   comprise) : `TicketPrevente.lignes()` (`rest/service/impl/TicketPrevente.java`, l. 133-138) écrit
   `intitule + " " + o.taux + "%"` pour chaque organisme, avec `o.taux = t.getIntPERCENT()` brut
   (`GenerateTicketServiceImpl`, l. 939-946). Avec 80 % + 30 % : « Assurance 80% » et « Assurance 30% ».
2. **Ticket client combiné** (vente assurance liée à une vente comptant, `ModeleTicket.VENTE_MIXTE`, aussi rendu par
   la réimpression de la vente assurance et donc par l'image `…/vo/{id}/image` d'une vente liée) :
   `GenerateTicketServiceImpl.imprimerTicketCombine` (l. 531-541) passe `getIntPERCENT()` brut, et
   `TicketCombine.construire` (`rest/service/ticket/TicketCombine.java`, l. 71-72) écrit `tp[0] + " " + tp[1] + " %"`.
   Avec 80 % + 30 % : « … 80 % » et « … 30 % ».
3. Pour mémoire : l'ancien ticket (repli de `brancherVente` quand le nouveau modèle échoue) imprime aussi les lignes de
   `generateDataTiersPayant` (l. 1261-1297) sans `ConversionTicket` : taux bruts. Cas rare, même correction souhaitée
   si elle est simple.

Demande : appliquer `CreditLigne.tauxAffiches` (même règle, mêmes organismes, dans l'ordre de `parPriorite`) :

- dans `TicketPrevente.lignes()` : taux affichés calculés sur la liste `organismes` (les `null` restent sans taux) ;
- dans `imprimerTicketCombine` (ou `TicketCombine.construire`) : taux de `e.tiersPayants` bornés avant l'écriture
  (attention : les organismes masqués par `masquerPartNulle` sont retirés AVANT ; garder le même ordre que le bloc
  client du ticket de vente, pour que les deux tickets d'une même vente affichent les mêmes taux) ;
- si simple : le repli de l'ancien ticket.

Rien ne change dans les montants, les parts, les taux enregistrés ni les réponses JSON : seulement le texte imprimé.

Côté applications (déjà livré, sans attendre le serveur) : Prestige Mobile V3 5.1.0 et PrestigePOS 1.14.0 appliquent
la même règle (`tauxAffiches`, copie de `CreditLigne.tauxAffiches`, y compris le reste exact du dernier organisme à
1 ou 2 points de 100 %) à leur ticket local (gabarit, quand l'image du serveur n'est pas disponible) et aux
récapitulatifs de la vente (répartition, carte client) ; les écrans de choix du client et du contrat gardent le taux
du contrat. L'image du serveur est imprimée telle quelle : pour la prévente et le ticket combiné, elle montrera 20 %
dès que cette demande sera déployée.

Tests attendus :

- `TicketPreventeTest` : organismes 80 % + 30 % → « Assurance 80% » et « Assurance 20% » ; 70 % + 29 % → 70 % et
  30 % ; un seul organisme à 80 % → 80 % ; carnet 100 % + 30 % → 100 % et 0 % ; montants et « Part organismes »
  inchangés.
- `TicketCombineTest` : section assurance 80 % + 30 % → « … 80 % » et « … 20 % », parts inchangées ; organisme à part
  nulle toujours masqué.
- Route image : vente assurance 80 % + 30 % → `…/vo/{id}/image` (déjà juste, non-régression), `…/prevente/{id}/image`
  et `…/vo/{id}/image` d'une vente liée à une vente comptant : 20 % pour le complémentaire, en 58 et 80 mm.
- Web : ticket de prévente et ticket combiné réimprimés depuis le web : mêmes taux que l'image.

### Demande 69 — Réédition des ventes de chaque terminal : NON ÉMISE (routes existantes suffisantes)

**20/11 (soir)** (Prestige Mobile V3 5.4.0+54, PrestigePOS 1.17.0+40 ; fichier autonome
`TRANSMISSION_SERVEUR_2026-11-20_demande69.md`, qui contient aussi la demande 70). Code lu : 76aa5fc1 et 5f0ab46f.

Besoin du pharmacien : « rééditer les ventes (comptant, assurance, carnet) effectuées sur chaque terminal ».
Vérifié dans le code déployé (76aa5fc1), tout existe :

- liste : `GET v1/ventestats` (`SalesStatsRessource.getAlls`) avec `dtStart`, `dtEnd`, `hStart`, `hEnd`, `query`
  (début du n° de ticket, de la référence ou d'un produit), `lgTypeVenteId` (1, 2, 3) et `poste`
  (`SalesStatsServiceImpl.buildWhereClose` : `str_POSTE`, `str_POSTE_SAISIE` ou `str_IP`) ; droits de l'écran
  « Ventes terminées » appliqués (`str_SHOW_VENTE`, `P_SHOW_ALL_ACTIVITY`) ;
- ticket : `GET v1/vente/ticket/{vno|vo}/{id}/image` (demande 63), la route de la réimpression du poste.

Un nom de poste n'étant pas un identifiant unique (deux terminaux peuvent porter le même nom ; un nom changé ne
retrouve plus les ventes d'avant), l'application garde aussi, sur l'appareil, les identifiants des ventes clôturées
sur ce terminal (identifiants seulement). Rien à faire côté serveur.

Pour information (aucune demande) : ni la route image ni la réimpression du poste n'impriment de mention
« DUPLICATA » ; l'application n'en ajoute pas. Si le pharmacien la souhaite un jour, ce sera une demande à part.

### Demande 70 — Ticket image 58 mm : textes normaux trop fins pour une tête thermique de 203 dpi (P2)

**Transmise le 20/11 (soir)** (même fichier autonome que la demande 69).

**Constat** (SUNMI V3, 58 mm, ticket assurance imprimé depuis `GET v1/vente/ticket/vo/{id}/image`) : les libellés de
gauche (« Matricule assuré », « Bénéficiaire », « Bon N° », « Part du client », noms des organismes,
« 1 ligne · 1 article », « Total ») sortent fins et pâles, comme tramés ; les valeurs de droite un peu mieux ; les gras
(TICKET N°, produit, Vente à terme, NET) sont nets. Les taux sont justes.

**Cause** (mesurée sur un ticket FICTIF dessiné par `RenduTicket.imageImprimante`, mêmes classes, police métriquement
identique à « Arial Narrow ») :

- rien n'est gris volontairement : tout est dessiné en `Color.BLACK` (`RenduTicket.java`, l. 178) ;
- mais la taille de base est de **8 points en 58 mm** (`tailleBase`, l. 74-76 ; 9 en 80 mm), en **« Arial Narrow »
  ordinaire** (`POLICE_REPLI`, l. 36 ; `police()`, l. 308-326, `Style.NORMAL` et `PETIT` = `Font.PLAIN`, `PETIT` à
  7 points), lissée (`VALUE_TEXT_ANTIALIAS_ON`, l. 179), puis mise à l'échelle de 2,78 points d'imprimante par point
  (`echelleImage`) : un trait vertical de lettre fait environ 1,5 point d'imprimante, réparti en deux colonnes grises ;
- converti en noir et blanc (obligatoire sur une tête thermique), **74 % des traits verticaux de ces textes ne font
  plus qu'UN point** de large (seuil 128) ; une colonne d'un seul point chauffe mal : trait pâle, pointillé.
  En 80 mm (9 points), 6 % seulement : le problème touche surtout le 58 mm (SUNMI V2s / V3).

**Ce que fait l'application dès la 5.4.0** (sans attendre le serveur) : seuil 160 et doublement des traits verticaux
d'un seul point avant l'impression (réglage « Contraste d'impression », Renforcé par défaut), code-barres et QR
inchangés (vérifiés lisibles). C'est un rattrapage : le serveur peut dessiner directement un ticket net.

**Demande** — dans `RenduTicket.imageImprimante` / `dessinerImage` seulement (l'aperçu du web et le ticket du poste
ne changent pas), pour les images à 203 dpi en 58 mm au moins :

1. aucun texte sous 2 points d'imprimante d'épaisseur : soit **9 points au minimum** pour `NORMAL` et `PETIT` en 58 mm
   dans l'image (au lieu de 8 et 7), soit dessiner ces textes une seconde fois **décalés d'un point d'imprimante**
   (1/203 pouce) vers la droite (même largeur de texte, aucun débordement nouveau), soit une police non « Narrow »
   (« Arial ») en 58 mm ;
2. garder `Color.BLACK` partout (aucun gris), fond blanc, largeur exacte 384 / 576 points ;
3. ne pas toucher au code-barres ni au QR (dessinés au plus proche voisin : barres et modules nets).

L'application garde son renforcement : sur un ticket déjà épais il ne fait rien (il ne double que les traits d'un seul
point ; le texte gras et les barres ne bougent pas).

Tests serveur suggérés : image `…/vo/{id}/image?largeur=58&dpi=203` d'une vente assurance fictive à deux organismes :
après seuil 128, moins de 15 % des suites noires horizontales des textes normaux d'un seul point ; mêmes largeurs de
textes (aucun débordement nouveau) ; code-barres relu (Code 128), QR de la prévente relu ; 80 mm inchangé.


### Retour plan 24/11 — heure du serveur fausse (`plan/24112026`) : pris en compte (Prestige Mobile 5.5.0+55, Prestige Pointage 1.2.0+3, PrestigePOS 1.18.0+41)

**Aucune nouvelle demande.** Ce que fait l'application avec la transmission du 24/11 :

1. **HTTP 423 `{success:false, horlogeBloquee:true, msg}`** (toute écriture sauf `v1/user/auth`, `auth-badge`,
   `logout`, `v1/horloge/*`) : reconnu sur **tous** les clients HTTP de l'application (intercepteur posé avec celui du
   déploiement, `lib/serveur/horloge_serveur.dart`) ; le `msg` est affiché **tel quel**, jamais comme « serveur
   injoignable », « erreur du serveur (code 423) » ni « erreur inconnue » ; **aucune relance automatique** ; aucun
   contournement proposé. Journal du terminal : la catégorie seulement (« Heure du serveur fausse (HTTP 423
   horlogeBloquee) »), jamais le `msg`.
   - Écritures concernées utilisées par l'application : `v1/mobile/connexion`, `v1/mobile/pointages`,
     `v1/rh/moi/pointages`, `v1/rh/pointages` (terminal), `v1/borne-pointage/*` (Prestige Pointage), photo de contrôle
     `v1/rh/pointages/{id}/photo`, empreintes partagées, photos des produits, ventes (`vente/add/*`, `net`, `remise`,
     `update/*`, `terminerprevente`, `cloturer/*`), clients, paiements mobile money, réceptions (`commande/add-lot`,
     `validerbl`, retours fournisseurs, `reception/{id}/retour-manquants`), stock hors ligne, Réserve / Fiche client,
     centre de support.
   - **Files avec `X-Client-Ref`** (ventes hors ligne, stock hors ligne, pointages du terminal et de la borne,
     empreintes partagées, photos de contrôle, anomalies du centre de support) : l'opération **reste dans la file**
     (jamais « à vérifier » ni « refusée »), l'envoi s'arrête sur le message du serveur ; un pointage refusé en ligne
     est gardé en file (heure de lecture conservée). Après le déblocage, l'envoi est de nouveau proposé (confirmation
     habituelle, rien sans accord) et part avec la **même clé**.
   - Déblocage constaté par la première écriture acceptée, ou par `GET v1/horloge/public` (OK / REGULARISATION), lu
     **seulement après un 423**, à la cadence existante de la surveillance (30 s) ; jamais d'écriture rejouée seule.
   - Facultatif retenu : bandeau « Heure du serveur fausse » sur l'écran de connexion quand `GET v1/horloge/public`
     répond `BLOQUE` (avec l'heure `serveur`) ; OK ou REGULARISATION : rien. Lu seulement après un 423 déjà constaté
     (aucune requête de plus au démarrage d'un serveur normal ou ancien).
2. **Dates futures** (`vente/update-created-date`, `reglement/reglementdiffere`, `reglementdiffere-all`) : routes
   **non utilisées** par l'application (vérifié dans le code), rien à faire.
3. **Ventes en attente** : `POST v1/vente/rappel/{id}` et `PUT v1/ventestats/update/{id}/is_Trash` **non utilisées** ;
   `POST v1/ventestats/remove/{id}` est utilisée (vente dépôt vide, proforma vide) : le refus (`success:false`, vente en
   saisie sur un poste) et le 423 affichent désormais le `msg` du serveur, rien n'est supprimé. Aucune nouvelle route
   (`vente-saisie/signal` non implémentée, comme demandé).

Point à confirmer côté serveur : le refus 423 doit rester **avant** la mémoire des réponses par `X-Client-Ref`.
**Vérifié le 25/11** dans `plan/24112026` (2671ca6) : `filter/HorlogeBlocageFilter` refuse par `abortWith` avant la
méthode de la ressource, donc avant tout enregistrement de la clé ; le renvoi après correction est réellement traité.

### Demande 73 — Refus 423 : message propre aux applications (P3)

**Constat.** Le `msg` du 423 (`HorlogeBlocageFilter.refus`) est : « Opération refusée : l'heure du serveur est fausse.
Faites « Mettre à jour » ou appelez l'administrateur pour remettre l'heure dans Windows. » Le bouton « Mettre à jour »
n'existe que sur le web : sur un terminal, une tablette ou un téléphone, la consigne est fausse. Les applications
affichent le `msg` tel quel (transmission du 24/11), elles ne doivent pas le réécrire.

**Demande.** Ajouter au corps du 423 un champ **`msgAppli`**, sans rien changer d'autre (`success`, `horlogeBloquee` et
`msg` inchangés pour le web) :

```json
{"success": false, "horlogeBloquee": true,
 "msg": "Opération refusée : l'heure du serveur est fausse. Faites « Mettre à jour » ou appelez l'administrateur pour remettre l'heure dans Windows.",
 "msgAppli": "Opération refusée : l'heure du serveur Prestige est fausse. Demandez à l'administrateur de la remettre à l'heure."}
```

- Texte libre côté serveur, mais **sans** action propre au web (« Mettre à jour », fenêtre, menu) ni cause, écart ou nom.
- Un champ plutôt qu'une détection de l'application (en-tête, `User-Agent`) : aucune règle fragile, le web n'est pas
  touché, et un ancien serveur sans le champ reste compris.
- Côté applications (Mobile, PrestigePOS, Prestige Pointage, Inventaire, Pharmacien) : `msgAppli` affiché s'il est
  présent et non vide, sinon `msg` comme aujourd'hui. Chaque application ajoute déjà son propre contexte (« Pointage
  gardé sur le terminal… », « N saisies en attente d'envoi. », etc.).
- Tests attendus côté serveur : `refus(true, "POST", …)` contient `msgAppli` ; lectures, `v1/user/auth*`, `logout` et
  `v1/horloge/*` toujours permis ; `msg` inchangé.

Réponse attendue : branche et commit, texte exact retenu.

---

### Demande 74 — Réserve : code géographique de la RÉSERVE dans les routes du mobile (P2, retour du pharmacien du 29/11)

**Besoin (pharmacien) :** « afficher le code géographique (emplacement) de la réserve dans les deux sens : Réserve →
Rayon et Rayon → Réserve ».

**Ce qui existe (vérifié dans le code, branche `plan/24112026`)**
- La colonne existe : `t_famille.str_CODE_GEO_ARTICLE_RESERVE` (migration `V6.9.78__fiche_article_code_geo_reserve.sql`,
  « localisation dans la RESERVE », `TFamille.strCODEGEOARTICLERESERVE`), saisie dans la fiche article du web.
- Elle n'est renvoyée par **aucune** route utilisée par le mobile :
  - `GET v1/reserve/articles` (`ReserveServiceImpl.buildArticleJson` et la requête native `lignesSuggestions`) :
    seulement `lg_ZONE_GEO_ID` (libellé de la zone du **rayon**) ;
  - lignes des suggestions (`SuggestionReserveServiceImpl.ligneJson`) de `PUT v1/suggestion-reserve/{id}/ouvrir`,
    `GET v1/suggestion-reserve/{id}`, `PUT {id}/traiter`, `PUT {id}/reessayer` et `GET {id}/compte-rendu` : ni la
    zone du rayon, ni l'emplacement de la réserve.
- Le contrôle des suggestions traitées (5.6.0 du mobile, comme l'onglet Suggestions du web) n'a besoin d'**aucune**
  nouvelle route : `GET liste?statut=TRAITEE&controle=N|O`, `GET {id}` et `PUT {id}/controler {observation}` existent
  et sont utilisés tels quels (mêmes droits que le web).

**Demande**
1. `GET v1/reserve/articles` (les deux chemins de `ReserveServiceImpl`) : ajouter
   `"str_CODE_GEO_ARTICLE_RESERVE": "<texte>"` (`""` si la fiche ne le porte pas).
2. Lignes de suggestion (`ligneJson`, donc `ouvrir`, `{id}`, `traiter`, `reessayer`, `compte-rendu`) : ajouter le même
   champ **et** `"lg_ZONE_GEO_ID": "<libellé de la zone du rayon>"`, comme `GET v1/reserve/articles`
   (`zoneLibelle(f)`).
3. Rien d'autre ne change (noms existants, calculs, droits, verrou).

**Côté application (Prestige Mobile 5.6.0+56, déjà livré, tolérant)** : le champ est lu dès qu'il existe et affiché
dans le panier, la liste des produits proposés, le traitement, le compte rendu et le contrôle, dans l'ordre du
mouvement (« Réserve : R-03 → Rayon : A12 » pour Réserve → Rayon, « Rayon : A12 → Réserve : R-03 » pour Rayon →
Réserve) ; présent mais vide : « Réserve : non renseigné » ; absent (serveur actuel) : rien, comme avant.

**Tests attendus :** champ présent sur les cinq routes ; `""` quand la fiche est vide ; aucun autre champ modifié ;
une ligne d'un produit sans zone rayon renvoie `"lg_ZONE_GEO_ID": ""`.

Réponse attendue : branche et commit.

---

### Demandes 73 et 74 : livrées (`integration/recette-2026-10-29`, commit `936be80`), prises en compte en 5.6.1

Prestige Mobile 5.6.1+57 (Prestige Pointage 1.2.1+4, PrestigePOS 1.19.1+43) : 423 → `msgAppli` affiché s'il est
présent et non vide, sinon `msg` comme avant ; `str_CODE_GEO_ARTICLE_RESERVE` et `lg_ZONE_GEO_ID` (`""` : pas de zone
rayon) lus sous les noms livrés. Aucune nouvelle demande.

---

### Retour du 30/11 — QR des modes de règlement : changement du serveur du 26/11 pris en compte (aucune demande)

Le journal support du 26/11 (J26-7, commit serveur `56e0e1c` du 26/11, fusionné dans `plan/24112026` par `ec9bdfa` le
26/11 puis dans `integration/recette-2026-10-29` par `3bcae89` le 28/11) a retiré les octets des QR codes de
`GET v1/modereglement/all` (5,7 Mo → 1,3 Ko) : chaque mode porte `qrCodeUrl` =
`../api/v1/modereglement/{id du mode}/qrcode?v=<taille>` (null sans QR), l'image est servie par
`GET v1/modereglement/{id}/qrcode` (`image/png`, cache privé 24 h, 404 sans image, 401 sans session). Les applications
ne lisaient que `qrCode` : plus aucun QR. Prestige Mobile 5.7.0 / PrestigePOS 1.20.0 lisent les deux formes (octets
de l'ancien serveur, adresse du nouveau) avec la session de l'application. Aucune demande au serveur.

---

### Demande 75 — Contrôle des BL : réglage commun et droits au profil (P2, retour du pharmacien du 30/11)

#### Besoin du pharmacien

> « Je veux un paramètre unique pour le contrôle des BL, "comparaison stock BL" : 0 - Théorique, 1 - Machine. Comme
> ça, pas besoin de le faire sur chaque terminal. Pareil pour "modifier le contrôle livraison" et "modifier pointage
> BL" : il faut un droit au profil. »

#### Ce qui existe aujourd'hui

**Côté application.** Ces trois réglages sont enregistrés sur chaque terminal (préférences locales) et doivent être
refaits sur chacun :

| Réglage du terminal | Effet dans l'application | Écriture concernée |
|---|---|---|
| « Comparaison stock BL » : Théorique (défaut) / Machine | stock comparé dans le contrôle et le rapport du BL : `stockFinalTheorique` ou `stockFinal` | aucune, affichage seulement |
| « Modifier le contrôle livraison » (défaut : oui) | quantités contrôlées modifiables dans le Contrôle livraison | `POST v1/commande/item/checked-quantities` |
| « Modifier le pointage BL » (défaut : oui) | quantités pointées modifiables dans le Pointage BL | `POST v1/commande/bon/items/checked-quantities` |

**Côté serveur.**
- `GET v1/reception/parametres` (`ReceptionMobileRessource.parametres` → `ReceptionMobileService.parametres`, D10)
  sert déjà au mobile les paramètres de réception lus dans `t_parameters` : `peremptionObligatoire`,
  `moisPeremptionCourte`, `motifObligatoirePeremptionCourte`, `scansRepetesActifs`, `clotureRecu`, `retourManquants`.
- `GET v1/user/droits` donne au mobile les privilèges de l'utilisateur.
- Aucun paramètre « comparaison stock BL » ni aucun privilège dédié à la modification du contrôle livraison ou du
  pointage BL n'a été trouvé. Le menu Pointage BL du web utilise `P_SM_POINTAGE_BL`, qui ne concerne pas les deux
  écritures du mobile ci-dessus.

#### Demande

1. **Paramètre commun `KEY_BL_COMPARAISON_STOCK`** dans `t_parameters` (migration) :
   - valeurs `0` = Théorique, `1` = Machine ; défaut `0`, comme aujourd'hui sur les terminaux ;
   - modifiable sur le web, dans l'écran des paramètres existant, avec le libellé « Comparaison stock BL (0 : Théorique,
     1 : Machine) » ;
   - servi au mobile dans `GET v1/reception/parametres` sous la forme
     `"comparaisonStockBl": "THEORIQUE" | "MACHINE"`. Toute valeur autre que `1` vaut `THEORIQUE`.
2. **Deux privilèges** (migration, noms proposés ; tout autre nom convient s'il est indiqué dans la réponse) :
   - `P_BL_MODIFIER_CONTROLE_LIVRAISON` : « Modifier le contrôle livraison (quantités contrôlées) » ;
   - `P_BL_MODIFIER_POINTAGE` : « Modifier le pointage BL (quantités pointées) ».

   Exigences :
   - **attribués par la migration à tous les profils qui ont aujourd'hui accès au contrôle livraison / au pointage BL**,
     pour que personne ne perde rien à l'installation ; le pharmacien les retire ensuite profil par profil sur le web ;
   - listés par `GET v1/user/droits` ;
   - **vérifiés par le serveur** sur les écritures :
     - `POST v1/commande/item/checked-quantities` exige `P_BL_MODIFIER_CONTROLE_LIVRAISON` ;
     - `POST v1/commande/bon/items/checked-quantities` exige `P_BL_MODIFIER_POINTAGE` ;
     - refus : 403 `{"success": false, "msg": "Vous n'avez pas le droit de modifier le contrôle livraison."}` (et
       l'équivalent pour le pointage), 401 avant 403 comme les autres routes ;
   - le web applique les mêmes droits à ses écrans équivalents, si ces routes y sont utilisées.
3. **Capacité** dans `GET v1/reception/parametres` : `"controleBlCentralise": true`. Elle indique au mobile que le
   paramètre et les droits viennent du serveur. Un serveur sans ce champ est un ancien serveur.
4. Rien d'autre ne change : calculs, quantités, routes, réponses existantes.

#### Côté application (Prestige Mobile 5.7.0, tolérant)

- **Avec `controleBlCentralise: true` :**
  - « Comparaison stock BL » suit le paramètre du serveur ;
  - « Modifier le contrôle livraison » et « Modifier le pointage BL » suivent les droits du profil ;
  - les trois réglages du terminal sont affichés en lecture seule, avec « Défini sur le serveur » ;
  - un refus 403 du serveur affiche son `msg` tel quel.
- **Sans ce champ (ancien serveur) :** les réglages du terminal restent comme aujourd'hui. Aucun droit n'est retiré.

#### Tests attendus côté serveur

- `GET v1/reception/parametres` : `comparaisonStockBl` vaut `THEORIQUE` avec la valeur 0, absente ou autre ;
  `MACHINE` avec 1 ; `controleBlCentralise: true`.
- Migration : chaque profil qui avait accès au contrôle livraison / pointage BL reçoit les deux privilèges ; aucun
  autre profil n'est modifié.
- `POST v1/commande/item/checked-quantities` et `POST v1/commande/bon/items/checked-quantities` :
  - 200 avec le privilège ;
  - 403 sans lui, avec la quantité inchangée en base ;
  - 401 sans session.
- `GET v1/user/droits` liste les deux privilèges pour un profil qui les a.

Réponse attendue : branche, commit, noms définitifs de la clé et des privilèges.

### Demande 75, partie B — Prestige Inventaire : droits au profil et réglage commun (P2, retour du pharmacien du 30/11)

#### Besoin du pharmacien

> « Je souhaite qu'il y ait un privilège pour "Afficher le stock théorique", pour "Cumul de quantité", pour "Masquer
> la quantité déjà comptée", pour "Autoriser la création d'inventaire". »

#### Ce qui existe aujourd'hui

**Côté application.** Prestige Inventaire V3 5.0.5, écran Configuration : quatre réglages enregistrés sur chaque
appareil.

| Réglage de l'appareil | Effet |
|---|---|
| « Afficher le stock théorique » | stock théorique visible à la saisie, aux écarts, au récapitulatif et à l'analyse, à l'écran comme dans les PDF / CSV |
| « Cumul de quantité » | produit déjà compté : l'appli propose « Remplacer » ou « Ajouter » |
| « Masquer la quantité déjà comptée » | la quantité déjà comptée est cachée à la saisie, aux écarts et dans les PDF / CSV des écarts |
| « Autoriser la création d'inventaire aux autres comptes » | administrateur et pharmacien : toujours ; autres comptes : désactivé par défaut |

**Côté serveur.**
- La création a **déjà son privilège**, `P_CREER_INVENTAIRE` (demandes des applications mobiles, 10) :
  - `POST inventaire/creation` le vérifie et répond 403 « Droit manquant : Créer un inventaire » ;
  - `POST v1/user/auth` le renvoie dans `"droits": {"creerInventaire": true|false}` (`AccountResource`).
- Rien n'existe pour les trois autres réglages.

#### Choix entre droit au profil et paramètre commun

Un droit dépend de la personne (son profil). Un paramètre vaut pour toute l'officine.

| Réglage | Proposé | Raison |
|---|---|---|
| Afficher le stock théorique | **droit** `P_INVENTAIRE_VOIR_STOCK_THEORIQUE` | confidentialité : le compteur ne doit pas être influencé par le stock attendu ; le responsable doit le voir |
| Masquer la quantité déjà comptée | **droit** `P_INVENTAIRE_VOIR_DEJA_COMPTE`, au sens inverse : « Voir la quantité déjà comptée » | même logique : le second compteur ne la voit pas, le contrôleur la voit |
| Cumul de quantité | **paramètre commun** `KEY_INVENTAIRE_CUMUL_QUANTITE` (0 = non, 1 = oui) | c'est une règle de comptage de l'officine, la même pour tous ; un droit est possible si le pharmacien le préfère : `P_INVENTAIRE_CUMUL_QUANTITE` |
| Autoriser la création d'inventaire | **droit existant** `P_CREER_INVENTAIRE` | rien à créer côté serveur |

#### Demande

1. **Deux privilèges** (migration, noms proposés) :
   - `P_INVENTAIRE_VOIR_STOCK_THEORIQUE` : « Inventaire : afficher le stock théorique » ;
   - `P_INVENTAIRE_VOIR_DEJA_COMPTE` : « Inventaire : voir la quantité déjà comptée ».

   Exigences :
   - attribués par la migration aux profils pharmacien et administrateur, et aux profils qui ont aujourd'hui le menu
     des inventaires, pour que rien ne change à l'installation ;
   - le pharmacien les retire ensuite profil par profil sur le web.
2. **Paramètre commun `KEY_INVENTAIRE_CUMUL_QUANTITE`** dans `t_parameters` :
   - valeurs 0 / 1, défaut 0, comme aujourd'hui sur les appareils ;
   - modifiable dans l'écran des paramètres du web, avec le libellé « Inventaire : cumul de quantité (produit déjà
     compté : Remplacer ou Ajouter) ».
3. **`POST v1/user/auth`** : compléter l'objet `droits` existant, sans rien changer d'autre :
   ```json
   "droits": {"creerInventaire": true,
              "voirStockTheorique": true,
              "voirDejaCompte": false,
              "cumulQuantite": false}
   ```
   `cumulQuantite` reprend la valeur du paramètre. L'appli sait ainsi que le serveur gère ces réglages.
4. **Sécurité côté serveur**, pour que masquer ne soit pas seulement un affichage :
   - sans `P_INVENTAIRE_VOIR_STOCK_THEORIQUE`, les lectures de lignes d'inventaire utilisées par l'appli renvoient le
     stock théorique vide ou absent ;
   - sans `P_INVENTAIRE_VOIR_DEJA_COMPTE`, elles renvoient la quantité déjà comptée vide ou absente ;
   - les champs concernés et les routes (lignes, écarts, récapitulatif, exports) sont à lister dans la réponse.

   Si ce n'est pas faisable tout de suite, l'indiquer : l'appli masquera alors seulement l'affichage.
5. Rien d'autre ne change. La saisie, les calculs et `P_CREER_INVENTAIRE` restent inchangés.

#### Côté application (Prestige Inventaire V3, après la réponse du serveur, tolérant)

- **Avec les nouveaux champs dans `droits` :**
  - les quatre réglages suivent le serveur ;
  - l'écran Configuration les affiche en lecture seule, avec « Défini sur le serveur » ;
  - « Autoriser la création d'inventaire aux autres comptes » disparaît, car `creerInventaire` suffit déjà.
- **Sans ces champs (ancien serveur) :** les réglages de l'appareil restent comme aujourd'hui.

#### Tests attendus côté serveur

- `POST v1/user/auth` : les quatre champs sont présents et justes selon le profil et le paramètre.
- Migration : les profils actuels gardent tout.
- Lectures d'inventaire : sans les privilèges, le stock théorique et la quantité déjà comptée ne sont pas renvoyés ;
  avec eux, la réponse est inchangée.

---

### Demande 75 : réponse reçue le 30/11 (contrat ci-dessus), code serveur pas encore publié sur GitHub

75 : réponse reçue le 30/11 (contrat ci-dessus), code serveur pas encore publié sur GitHub (branche annoncée
`PRES-/demande75-mobile-3011` introuvable, migration `V7.6.50` absente de `integration/recette-2026-10-29` `ffd9934`).
Contrat confirmé : `KEY_BL_COMPARAISON_STOCK` ; `GET v1/reception/parametres` ajoute `comparaisonStockBl`
(`THEORIQUE` | `MACHINE`) et `controleBlCentralise: true` (champs d'avant inchangés) ; privilèges
`P_BL_MODIFIER_CONTROLE_LIVRAISON` (`POST v1/commande/item/checked-quantities`) et `P_BL_MODIFIER_POINTAGE`
(`POST v1/commande/bon/items/checked-quantities`), listés par `GET v1/user/droits` (lu à la connexion : après un
changement sur le web, nouvelle connexion) ; avec le droit : **202 sans corps** comme avant ; refus : 403
`{"success": false, "interdit": true, "msg": "Vous n'avez pas le droit de modifier le contrôle livraison."}` (ou « … le
pointage BL. »), quantité inchangée, 401 sans session avant 403 ; migration : privilèges donnés à Pharmacien, Admin,
Super Admin, SYSTEM_USER, au rôle du compte admin et à tout rôle ayant `P_BL_MOBILE_SCANNER`, `P_SM_BL`,
`P_SM_COMMANDE_PROCESS`, `P_SM_FAMILLE`, `P_SM_ETAT_STOCK`, `P_ENTREE_EN_STOCK`, `P_SM_POINTAGE_BL` ou
`P_SM_PRESAISIE_BL`. Prestige Mobile 5.7.0 suit ce contrat (tolérant) ; le 202 du contrôle livraison, compté
jusqu'ici comme un échec (« quantité non enregistrée »), est désormais un succès comme pour le pointage BL.

---

### Demande 76 — Pointage du téléphone de l'employé : jour de chaque pointage dans `GET v1/rh/moi/pointages` (P3, facultatif)

#### Besoin du pharmacien

> « Une application de pointage seule, installée sur le téléphone de chaque employé, juste pour pointer. »

Prestige Pointage 1.3.0 s'ouvre désormais sur ce parcours : l'employé se connecte avec SES identifiants Prestige
(`POST v1/user/auth`), puis pointe pour son compte par les routes de la demande 51, sans aucun droit particulier :
`GET v1/rh/moi`, `POST v1/rh/moi/pointages` (`X-Client-Ref`, heure du serveur, refus `message`, 423 `msgAppli`),
`GET v1/rh/moi/pointages`. L'heure du serveur affichée vient de l'en-tête HTTP `Date`. **Rien n'est bloquant** :
l'application fonctionne avec le serveur actuel.

#### Ce qui manque (confort)

`GET v1/rh/moi/pointages` (`MobileServiceImpl.mesPointages`) renvoie les pointages des **16 dernières heures** avec
`heure` au format `HH:mm`, sans le jour : l'écran ne peut pas distinguer « aujourd'hui » de « hier soir » (garde de
nuit) et affiche donc « Mes pointages (dernières 16 h) ».

#### Demande

1. Ajouter à chaque élément de `data` de `GET v1/rh/moi/pointages` (et de `GET v1/mobile/pointages`, même méthode)
   le champ `"date": "yyyy-MM-dd"` (jour de `horodatage`, heure du serveur). Rien d'autre ne change (`heure`, `sens`,
   `source`, fenêtre de 16 h, droits, 401 sans session).

#### Côté application (Prestige Pointage 1.3.0, déjà livré, tolérant)

- `date` présent : seuls les pointages du jour du serveur sont listés (« Mes pointages du jour ») ;
- `date` absent (serveur actuel) : les 16 dernières heures, comme la route les donne.
- Le sens proposé (« Pointer mon arrivée » / « mon départ ») suit toujours le dernier pointage des 16 h, comme le
  serveur quand le sens n'est pas envoyé.

#### Tests attendus côté serveur

- chaque élément porte `date` au format `yyyy-MM-dd`, égal au jour de `horodatage` ;
- un pointage de 23:30 la veille et un de 07:55 le jour même : deux dates différentes ;
- aucune autre clé modifiée ; 401 sans session inchangé.

Réponse attendue : branche et commit.

---

### Demande 77 — Pointage : l'employé connecté affiche SON badge, identique à celui du web (P2, retour du pharmacien du 01/12)

#### Besoin du pharmacien

> « Après s'être connecté, ajouter un bouton "Se connecter" qui affichera le badge de l'employé s'il en existe un de
> créé : il pourra l'afficher et se connecter avec, en le scannant sur le lecteur code-barres. Attention, il doit être
> lié au badge du web : si un badge est créé en QR code, on aura un QR code, exactement ce qu'on a dans l'application
> web. »

Concrètement, l'employé présente l'écran de son téléphone à la douchette d'un poste. La page de connexion du web
(`POST v1/user/auth-badge`) le connecte comme avec la carte imprimée.

#### Ce qui existe (lu dans le code)

- **Badges RH** : table `t_rh_badge`, service `RhBadgeService`, impression `BadgePdf`.
  - **Impression en QR** : le contenu est `PRESTIGE-BADGE|1|<numero>|<login>|<secret>` (`util.BadgeQr.contenu`).
  - **Secret** : propre au badge, tiré au hasard, gardé chiffré en AES-256-GCM (`secret_chiffre`, V7.2.7). La
    réimpression redonne le même QR ; seul « Régénérer le QR » en tire un nouveau.
  - **Impression sans QR** : code-barres du numéro seul.
- **Connexion par badge** : `POST v1/user/auth-badge` `{contenu, pin}`.
  - Code PIN éventuel (`pinRequis` / `pinADefinir`, V7.2.46).
  - Essais limités ; le contenu lu n'est jamais tracé.
- `GET v1/user/badge-pin` dit si l'utilisateur connecté a un badge actif (`badge: true|false`) et si un PIN est
  demandé ou défini.
- **Il manque** une route qui donne à l'employé connecté le contenu de SON badge. Le contenu n'est disponible qu'à
  l'impression, par l'administrateur.

#### Demande

Ajouter une route **en lecture seule** :

`GET v1/rh/moi/badge` (session de l'appli, celle de `POST v1/user/auth`)

```json
{"success": true, "badge": true,
 "format": "QR",
 "contenu": "PRESTIGE-BADGE|1|<numero>|<login>|<secret>",
 "numero": "<numero>",
 "expiration": "yyyy-MM-dd",
 "pinDemande": true, "pinDefini": true}
```

- **Exactement ce que produit le web**, sans rien inventer :
  - `format` vaut `"QR"` si le badge a un QR imprimé, c'est-à-dire un secret gardé et lisible. `contenu` est alors le
    même que celui de la dernière impression, via la même logique que `pourImpression`.
  - Sinon, `format` vaut `"CODE_BARRES"` et `contenu` est le numéro seul, comme la carte imprimée sans QR.
  - Indiquer la symbologie exacte du code-barres de `BadgePdf` (Code 128 ?) dans la réponse à cette demande, pour que
    l'appli dessine le même.
- **Ne jamais tirer de nouveau secret** dans cette route, pour ne pas invalider la carte imprimée. Si le secret gardé
  est illisible, répondre `{"success": false, "message": "Badge à réimprimer par l'administrateur."}`.
- **Pas de badge actif**, ou badge expiré ou désactivé : `{"success": true, "badge": false}`.
- **Erreurs** : 401 sans session. Aucun droit particulier : chacun ne lit que son propre badge, par le lien
  utilisateur → employé de `v1/rh/moi`.
- **Sécurité** :
  - en-têtes `Cache-Control: no-store` ;
  - le contenu n'est jamais tracé. Le journal note seulement « badge affiché sur le téléphone » (utilisateur, poste,
    heure) ;
  - essais limités comme `badge-pin` ;
  - le refus 423 de l'horloge ne s'applique pas, puisque c'est un `GET`.

#### Option de sécurité, au choix du pharmacien (non demandée par défaut)

Un badge permanent affiché sur un téléphone peut être photographié pendant qu'il est à l'écran. L'appli limite le
risque : affichage d'environ 60 s, captures d'écran bloquées, rien d'enregistré sur le téléphone. Si le pharmacien veut
aller plus loin, le serveur pourrait délivrer à la place un **code temporaire à usage unique** :
- `POST v1/rh/moi/badge-temporaire` → `{"contenu": "PRESTIGE-BADGE-T|…", "expireDans": 60}` ;
- accepté par `auth-badge` une seule fois, pendant 60 s.

Le pharmacien a demandé le badge identique au web. Cette option n'est donc qu'une proposition.

#### Côté application (Prestige Pointage 1.4.0, tolérant)

- **Bouton « Se connecter (badge) »** :
  - format `QR` : le QR code est affiché avec `contenu` ;
  - format `CODE_BARRES` : le code-barres du numéro est affiché avec la même symbologie que la carte.
- **Affichage** :
  - luminosité au maximum, environ 60 s puis masqué ;
  - captures d'écran bloquées ;
  - jamais enregistré sur le téléphone ni dans les journaux ;
  - si `pinDemande` est vrai, l'appli rappelle que le code PIN sera demandé au poste.
- **Messages** :
  - `badge: false` : « Aucun badge créé pour votre compte : demandez-le à l'administrateur. » ;
  - route absente (404, serveur actuel) : « Disponible avec une version plus récente du serveur. ».

#### Tests attendus côté serveur

- Employé avec badge QR imprimé : `contenu` identique au QR de l'impression, et `auth-badge` avec ce contenu ouvre la
  session.
- Badge imprimé sans QR : `CODE_BARRES`, avec `contenu` égal au numéro.
- Pas de badge, badge désactivé ou expiré : `badge: false`.
- Après « Régénérer le QR » : le nouveau contenu est servi et l'ancien est refusé par `auth-badge`.
- L'appel ne change jamais `secret_hash` ni `secret_chiffre`.
- 401 sans session.
- Le journal ne contient jamais le secret.

Réponse attendue : branche, commit, symbologie du code-barres.

---

### Demande 78 — Pointage du téléphone : garder le motif « Sortie momentanée » (P3, facultatif)

#### Besoin du pharmacien

> « Si l'employé veut sortir entre son entrée du matin et la sortie du soir. »

Prestige Pointage 1.4.0 propose, après l'arrivée, deux actions : « Sortie momentanée » (pause, course…) et « Pointer
mon départ » ; après une sortie momentanée, « Pointer mon retour ». **Rien n'est bloquant** : l'application fonctionne
avec le serveur actuel.

#### Ce qui existe (lu dans le code)

- `POST v1/rh/moi/pointages` (`MobileServiceImpl.pointer`) ne lit que `sens` (`ENTREE` / `SORTIE`), `code`,
  `latitude`, `longitude`, `precision` ; il refuse un 2e pointage à moins de 2 minutes.
- `AnalysePresence.analyser` compte **plusieurs paires** dans la journée : présence = somme des paires
  entrée → sortie ; arrivée = 1re entrée ; départ (et départ anticipé) = dernière sortie.
- La colonne `t_pointage.motif` (V6.9.85) existe : la borne (`source = 'BORNE'`) et la saisie manuelle l'emploient,
  l'écran de présence du web l'affiche (`RhPointageServiceImpl`, champ `motif`). Le pointage du téléphone ne
  l'écrit pas.

#### Ce que l'application envoie déjà (sans rien casser)

| Geste | Corps de `POST v1/rh/moi/pointages` (+ `X-Client-Ref`) |
|---|---|
| Pointer mon arrivée | `{"sens":"ENTREE"}` |
| Sortie momentanée | `{"sens":"SORTIE","motif":"Sortie momentanée"}` |
| Pointer mon retour | `{"sens":"ENTREE"}` |
| Pointer mon départ | `{"sens":"SORTIE"}` |

Le serveur actuel ignore `motif` : il enregistre deux paires ENTREE / SORTIE, que le calcul des heures traite déjà
correctement (la pause n'est pas comptée ; une sortie momentanée sans retour compte comme le départ). Le téléphone
retient seulement l'heure de ses sorties momentanées pour proposer « Pointer mon retour ».

#### Demande

1. `POST v1/rh/moi/pointages` (et `v1/mobile/pointages`, même méthode) : accepter `motif` facultatif (texte, 60
   caractères au plus, rogné), l'écrire dans `t_pointage.motif` pour le pointage créé (`source = 'MOBILE'`).
   Aucun autre changement : sens, contrôles (QR, position, 2 minutes), `X-Client-Ref`, calcul des heures.
2. `GET v1/rh/moi/pointages` : rendre `motif` sur chaque pointage quand il est rempli.

#### Côté application (Prestige Pointage 1.4.0, déjà livré, tolérant)

- `motif` rendu : la sortie momentanée est reconnue même après une réinstallation (« Sortie momentanée à 12:30 »).
- `motif` absent (serveur actuel) : l'heure retenue sur le téléphone suffit.

#### Tests attendus côté serveur

- `{"sens":"SORTIE","motif":"Sortie momentanée"}` : `t_pointage.motif` = « Sortie momentanée », `sens` = SORTIE ;
- sans `motif` : rien ne change ; motif de plus de 60 caractères : rogné ;
- présence d'une journée 08:00 E / 12:30 S (motif) / 13:05 E / 18:00 S : 9 h 25 de présence, départ 18:00 ;
- `GET v1/rh/moi/pointages` rend `motif` ; 401 sans session inchangé.

Réponse attendue : branche et commit.

---

### Demandes 76, 77 et 78 : livrées (branche `PRES-/demandes-76-77-pointage`, commit `acdf470`), pas encore fusionnées dans `integration/recette-2026-10-29` ; prises en compte en Prestige Pointage 1.4.1

Code relu (`RhRessource.monBadge`, `RhBadgeService.badgeDuTelephone`, `MobileServiceImpl.pointage` / `motifMobile`) :
contrats conformes à ce que Prestige Pointage 1.4.0 attendait, aucun écart.

- 76 : chaque pointage de `GET v1/rh/moi/pointages` (et `v1/mobile/pointages`) porte `"date":"yyyy-MM-dd"`.
  Prestige Pointage 1.4.1 garde les 16 h et écrit « Entrée hier à 22:00 » / « le 28/11 » pour ce qui n'est pas du
  jour (avant : la veille était cachée) ; sans `date` : comme avant.
- 77 : `{success:true, badge:true, format:"QR"|"CODE_BARRES", contenu, numero, expiration ("yyyy-MM-dd" ou null),
  pinDemande, pinDefini}` ; `{success:true, badge:false}` ; refus `{success:false, message}` (clé `message`, lue en
  premier, `msg` en repli) : « Badge à réimprimer par l'administrateur. » (affiché tel quel, sans « Réessayer ») et
  « Trop d'affichages du badge. Réessayez dans 30 s. » (10 affichages en 15 min ; affiché tel quel, « Réessayer » grisé
  pendant l'attente lue dans le message, « 30 s » ou « N min ») ; Code 128 sans texte sous les barres, comme
  l'application le dessinait ; `Cache-Control: no-store`. L'application ne relit jamais le badge seule (chaque lecture
  compte dans la limite) et n'ouvre qu'un écran du badge à la fois. `expiration` n'est pas utilisée.
- 78 : `motif` (≤ 60 caractères, rogné) gardé dans `t_pointage.motif` et rendu par `GET v1/rh/moi/pointages` quand il
  est rempli. Prestige Pointage déduit « en sortie momentanée » (« Pointer mon retour ») du DERNIER pointage du
  serveur (SORTIE au motif « Sortie momentanée »), juste même après une réinstallation ; 1.4.1 : seulement s'il est du
  jour (une sortie momentanée de la veille ne compte plus) ; serveur sans motif : mémoire du téléphone comme avant.
  Autre motif (borne, web) : affiché sous le pointage.

Aucune nouvelle demande. Proposition du serveur (code temporaire de 60 s à usage unique, option de la 77) : à décider
par le pharmacien ; l'application l'afficherait sans changement de contrat si `contenu` change à chaque lecture.

### Demande 75 : fusionnée dans `integration/recette-2026-10-29` (`a4793a7`, code `f32eb71` de `PRES-/demande75-mobile-3011`)

Code relu : `GET v1/reception/parametres` → `comparaisonStockBl` (`THEORIQUE` | `MACHINE`, toute valeur autre que 1
vaut `THEORIQUE`) et `controleBlCentralise: true` ; `P_BL_MODIFIER_CONTROLE_LIVRAISON` et `P_BL_MODIFIER_POINTAGE`
vérifiés sur les deux routes `checked-quantities` (401 puis 403 `{success:false, interdit:true, msg}` ; avec le
droit : 202 sans corps), listés par `GET v1/user/droits` ; `droits` de `POST v1/user/auth` :
`{creerInventaire, voirStockTheorique, voirDejaCompte, cumulQuantite}` ; lignes d'inventaire sans `quantiteInitiale` /
`quantiteSaisie` sans les privilèges. Concorde avec Prestige Mobile 5.7.x (et PrestigePOS 1.20.x) et Prestige
Inventaire 5.1.1 : aucun changement côté applications.

### Demandes 76, 77 et 78 : fusionnées dans `integration/recette-2026-10-29` (`0746ac5` et `ec0d613`, tête `b3e3fcf`)

Fusion de `PRES-/demandes-76-77-pointage` (`acdf470`, déjà relu pour Prestige Pointage 1.4.1) : `0746ac5` (fusion :
`RhRessource`, `MobileServiceImpl`, `docs/notices/REPONSE_DEMANDES_MOBILES.md`) et `ec0d613` (test e2e du serveur
rendu rejouable : `X-Client-Ref` uniques). Tête de la branche au 02/12 : `b3e3fcf`. `RhRessource.java` et
`MobileServiceImpl.java` identiques à `acdf470` : contrats suivis par Prestige Pointage 1.4.1 inchangés, rien à faire
côté applications. Les routes signées `v1/borne-pointage/*` (demande 57, `BornePointageRessource`) sont toujours
présentes : Prestige Pointage 1.4.2 (application de l'employé seulement, décision du pharmacien du 02/12) s'en sert une
dernière fois pour envoyer la file restée sur un appareil qui était une borne, puis efface l'identité de la borne
(voir `docs/prestigepointage/NOTE_VERSION_1.4.2.md`). La borne reste disponible dans Prestige Mobile. Aucune nouvelle
demande.

### Plan du serveur du 03/12/2026 : deux notices reçues le 03/12 (points 2 et 21), pas encore dans `integration/recette-2026-10-29`

**Point 2 — contrôle d'une suggestion de réserve par pointage** (notice
`NOTICE_SERVEUR_2026-12-03_MOBILE_CONTROLE_SUGGESTION_RESERVE.md`). Code sur `plan/03122026` (lot A
`PRES-/plan0312-lot-a-reserve-de99d1` fusionné par `7fb75dc9` ; commits `b8898d03` — `GET v1/suggestion-reserve/{id}/pointage`,
`PUT {id}/controler` avec `lignes`, `PointageControle`, migration V8.1.1 — et `ecdcbfd1` — écran du web, notice). Pas
encore fusionné dans l'intégration. Code relu (`SuggestionReserveRessource`, `SuggestionReserveServiceImpl.pointage` /
`controler`) ; écarts avec la notice, suivis par l'application : un `int_STOCK_REEL` en texte n'est pas lu (refus
« Stock réel non saisi », l'application envoie des nombres) ; refus non cité « Aucun produit deplace : rien a pointer. »
(l'application garde alors l'ancien contrôle) ; « Stock reel non entier » sans accent ; « (écart total …, stock non
ajusté) » seulement s'il y a des écarts, total écrit « -2 » ; `GET {id}/pointage` ne vérifie pas le statut (pointage
proposé pour une suggestion TRAITÉE seulement). Pris en compte : **Prestige Mobile V3 5.8.0+60** (PrestigePOS 1.21.0),
`docs/NOTE_VERSION_5.8.0.md` ; serveur sans la route : ancien contrôle par observation.

**Point 21 — application de pointage : appareil autorisé et demandes RH** (notice
`NOTICE_SERVEUR_2026-12-03_MOBILE_RH_POINTAGE.md`). Code sur `PRES-/plan0312-lot-f-facture-ca-500136` : `b6015378`
(appareils autorisés, `v1/rh/moi/demandes`, type `PERMISSION`, migration V8.2.1 `autorise_par` / `autorise_le`),
`cf6bb75b` (appareil enregistré avant le pointage, message null quand autorisé), `da381098` (notice), `b2e0b3a8`,
`ac920805`, `71ec48c0` (tests d'écran, page mobile web). Pas encore fusionné dans `plan/03122026` ni dans
l'intégration. Code relu (`RhRessource.appareil` / `moi` / `pointerPourMoi` / `mesDemandes` / `demanderPourMoi` /
`annulerMaDemande`, `MobileServiceImpl.enregistrerAppareil` / `etatAppareil` / `pointer`, `RhServiceImpl`) ; écarts
avec la notice, suivis par l'application : empreinte native = SHA-256(ANDROID_ID + « : » + paquet) (même valeur que
`v1/appareil/nom`) ; `appareil.message` null quand l'appareil est autorisé ; `X-Appareil-Nom` lu sans décodage
(envoyé en ASCII) ; seuls `GET v1/rh/moi` et `POST v1/rh/moi/pointages` lisent `X-Appareil` ; `X-Client-Ref` non
exigé, un refus n'est pas retenu. Pris en compte : **Prestige Pointage 1.5.0+10** et, pour le code partagé (« Mon
pointage » sous la session envoie aussi `X-Appareil`, sans quoi le nouveau serveur refuserait ses pointages), Prestige
Mobile 5.8.0+60 ; `docs/prestigepointage/NOTE_VERSION_1.5.0.md`.

Aucune nouvelle demande.

---

### Demande 79 — Pointage : le badge du téléphone doit suivre le format choisi sur le web (P2, retour du pharmacien du 04/12)

Branche lue : `integration/recette-2026-10-29` (`0552238`, tête du 03/12). Prise en compte côté application :
Prestige Pointage 1.5.1+11 (aucun changement pour le badge, voir `docs/prestigepointage/NOTE_VERSION_1.5.1.md`).

#### Constat du pharmacien

> « Dans l'application mobile, le badge est en code-barres alors qu'il a été généré en QR code sur l'app web. QR code
> sur le web ⇒ QR code sur le mobile ; code-barres sur le web ⇒ code-barres sur le mobile. »

Prestige Pointage affiche **exactement** le `format` rendu par `GET v1/rh/moi/badge` (demande 77) : QR si `"QR"`,
Code 128 du numéro si `"CODE_BARRES"`. Elle ne peut pas fabriquer le QR elle-même : il porte le secret du badge.
Le code-barres vient donc du serveur, qui a répondu `CODE_BARRES`.

#### Cause (lue dans le code)

1. **Le web ne garde pas le format du badge.** « QR code » / « Code-barres » est un choix fait **à chaque
   impression**, pas une propriété du badge :
   - `webapp/general/app/view/rh/RhManager.js`, l. 961-965 : liste « Code » (`typeCodeBadge`), valeur par défaut
     `'QR'` ; l. 1213-1216 (`imprimerBadges`) : `window.open('../api/v1/rh/badges/pdf?ids=…&code=' + code …)` ;
   - `rest/RhRessource.java`, l. 214-231 (`badgesPdf`) : `@DefaultValue("QR") @QueryParam("code")`, puis
     `badges.pourImpression(liste, !"CODE128".equals(code))` ;
   - `RhBadgeService.pourImpression(ids, qr)`, l. 233-260 : avec `qr`, secret gardé (`secretConserve`) ou tiré
     (`nouveauSecret`, l. 337-346 : `secret_hash`, `secret_chiffre`, `dt_secret`) ; l. 255-257 : seuls
     `nb_impressions` et `dt_impression` sont mis à jour, **le code choisi n'est écrit nulle part** ;
   - aucune colonne de `t_rh_badge` (V7.0.5, V7.2.0, V7.2.7) ne dit comment le badge a été imprimé ; la grille
     « Badges » (l. 990-1016) n'affiche pas non plus le format.
2. **La route de la demande 77 devine le format à partir du secret.** `RhBadgeService.badgeDuTelephone`,
   l. 289-315 : `(b.secret_chiffre IS NOT NULL OR b.secret_hash IS NOT NULL)` (l. 291) → `qr` (l. 302) ;
   sinon `format = "CODE_BARRES"`, `contenu = numero` (l. 303). Un secret n'existe qu'après une **première impression
   en QR** de CE badge. D'où `CODE_BARRES` pour un badge que le pharmacien voit « en QR » sur le web :
   - badge **créé mais pas encore imprimé** (le web propose « QR code » par défaut, mais rien n'est gardé tant que le
     PDF n'est pas produit ; colonne « Imprimé : jamais ») ;
   - badge **remplacé** après l'impression du QR : bouton « Nouveau » (`enregistrer`, l. 140-150 : nouvelle ligne
     sans secret, l'ancienne est désactivée) ou numéro changé dans la fiche de l'employé (`suivreFicheEmploye`,
     l. 197-219, nouvelle ligne l. 213 sans secret) ; badges repris de `t_employe.badge` par V7.0.5 (l. 32-33) ;
   - à l'inverse, un badge imprimé en QR puis **réimprimé en code-barres** reste servi en QR (le secret demeure).
   Le test du serveur (`src/test/e2e/retours/test-demandes-76-77-pointage.js`, l. 142-159) passe parce qu'il imprime
   explicitement en QR avant de lire la route.
3. **Conséquence pour l'employé** : le code-barres affiché par le téléphone ne permet **pas** de se connecter à un
   poste. `POST v1/user/auth-badge` → `UserServiceImpl.connexionParBadge` (l. 107-111) exige un contenu
   `PRESTIGE-BADGE|1|numéro|login|secret` (`BadgeQr.champs`, l. 71-82) : un numéro seul est refusé (« FORMAT »). Il ne
   sert qu'au pointage par badge (`PointageBadge`).

Pour vérifier le cas du pharmacien (sans rien afficher du secret) :
`SELECT numero, statut, nb_impressions, dt_impression, created_at, secret_hash IS NOT NULL AS qr FROM t_rh_badge
WHERE employe_id = '<employé>' ORDER BY created_at;`

#### Correction attendue

1. **Garder le format de la dernière impression** : migration (V8.x) `ALTER TABLE t_rh_badge ADD COLUMN IF NOT EXISTS
   code_impression VARCHAR(8) NULL` (`QR` | `CODE128`) ; reprise : `UPDATE t_rh_badge SET code_impression = 'QR'
   WHERE code_impression IS NULL AND secret_hash IS NOT NULL`. `pourImpression(ids, qr)` écrit `code_impression` avec
   `nb_impressions` / `dt_impression`.
2. **`badgeDuTelephone` suit le web** :
   - `code_impression = 'CODE128'` (dernière carte imprimée en code-barres) → `CODE_BARRES`, `contenu` = numéro ;
   - `code_impression = 'QR'` → `QR` avec le secret gardé (inchangé) ; secret illisible → « Badge à réimprimer par
     l'administrateur. » (inchangé) ;
   - `code_impression` NULL (badge jamais imprimé : le format par défaut du web est le QR) → `QR`. S'il n'a **aucun**
     secret, tirer le premier exactement comme le ferait la première impression en QR (`nouveauSecret`, avec
     `UPDATE … WHERE id = ? AND secret_hash IS NULL` puis relecture, pour que deux appels simultanés donnent le même
     secret). Aucune carte QR n'existe encore pour ce badge : rien n'est invalidé, et la future impression en QR
     redonnera le même QR (`secretConserve`). La règle de la demande 77 « ne jamais tirer de nouveau secret » reste
     vraie pour tout badge qui a déjà un secret.
3. Ajouter à la réponse `"imprime": "QR" | "CODE128" | null` (format de la dernière impression), pour que l'application
   puisse dire « Badge pas encore imprimé » si besoin. Contrat inchangé par ailleurs.
4. Web (facultatif, utile au pharmacien) : colonne « Code » dans la grille « Badges » (QR code / Code-barres / —).

#### Côté application (Prestige Pointage 1.5.1, rien à changer)

L'application suit déjà `format` ; elle ne sait pas, avec la réponse actuelle, qu'un badge serait « QR sur le web »,
donc elle n'affiche rien de plus. Elle ignore `imprime` tant qu'il n'est pas rendu.

#### Critères de recette

- Badge créé, jamais imprimé : `format` `QR` ; puis impression en QR sur le web : le QR imprimé est **identique** au
  contenu servi avant l'impression ; `auth-badge` avec ce contenu ouvre la session.
- Badge imprimé seulement en code-barres : `CODE_BARRES`, `contenu` = numéro.
- Imprimé en QR puis réimprimé en code-barres : `CODE_BARRES` ; réimprimé en QR : `QR` avec le **même** contenu
  qu'avant (secret inchangé).
- Badge remplacé (« Nouveau » ou fiche de l'employé) : nouveau badge servi en `QR` avec un nouveau secret ; l'ancien
  contenu est refusé par `auth-badge`.
- La route ne change jamais un `secret_hash` / `secret_chiffre` existant ; secret illisible : « Badge à réimprimer
  par l'administrateur. ».
- Deux appels simultanés sur un badge sans secret : un seul secret tiré, même contenu.
- Reprise : badges déjà imprimés en QR → `code_impression = 'QR'`, servis en `QR` comme avant.
- Inchangés : `badge:false` (pas de badge, désactivé, expiré), 401 sans session, `Cache-Control: no-store`, limite
  des affichages, secret jamais journalisé.

Réponse attendue : branche, commit, migration.

**Réponse reçue le 04/12, vérifiée le 05/12** dans `plan/03122026` (`62ff0ba1`, migration
`V8.2.4__rh_badge_code_impression.sql`, pas encore dans `integration/recette-2026-10-29`). Conforme :

- `RhBadgeService.pourImpression` écrit `code_impression` (`QR` / `CODE128`) à chaque impression.
- `badgeDuTelephone` sert `CODE_BARRES` seulement si la dernière impression était en code-barres, sinon `QR`.
- Badge sans secret : `premierSecret` écrit seulement si aucun secret n'existe, puis relit avec `FOR UPDATE`. Deux
  appels simultanés donnent donc le même contenu. La route tourne dans la transaction de l'EJB `@Stateless`.
- Secret existant jamais modifié. Secret illisible : « Badge à réimprimer par l'administrateur. ».
- Champ `imprime` (`"QR"`, `"CODE128"` ou `null`).
- Reprise des badges qui ont un secret et au moins une impression, marqués `QR`.
- Badge remplacé (« Nouveau » ou fiche de l'employé) : nouvelle ligne, donc servi en QR avec un nouveau secret.

Côté application : aucun changement obligatoire, `format` reste suivi tel quel. `imprime` n'est pas encore lu.

### Demande 80 — Synchronisations des terminaux : réponses de l'équipe mobile (P2, transmission du serveur du 05/12)

Branche lue : `PRES-/synchros-terminaux-4a2cfa` (`2db306f2`, lots 1 à 4 : `37050bfa1`, `2693cb9bf`, `40ab56eea`,
`c7472c62`, migration `V8.2.9__synchronisation_terminal.sql`). Notes lues : `docs/notices/SYNCHRONISATIONS_TERMINAUX.md`
et `docs/notices/SYNCHRONISATIONS_TERMINAUX_EQUIPE_MOBILE.md`. Code relu : `MobileCapacitesRessource`,
`filter/SynchronisationTerminalFilter`, `rest/service/mobile/SynchroTerminalRegles`, `SynchroTerminalService`,
`MobileSynchronisationRessource`, `SynchroTerminauxRessource`, test `src/test/e2e/synchro/test-synchro-terminaux-annonce.js`.
Prise en compte côté application : Prestige Mobile V3 **5.9.0+62** (`docs/NOTE_VERSION_5.9.0.md`, code
`lib/horsligne/synchro_officine.dart`). Prestige Pointage reste 1.5.2+12 (voir question 1).

#### Réponses aux 4 questions (§ 6 de la note du serveur)

**1. Liste réelle de la file hors ligne.** Trois files persistantes dans Prestige Mobile (SQLite, envoi après
confirmation de l'utilisateur, une opération à la fois, dans l'ordre de saisie), avec les **mêmes routes** que les
écrans en ligne :

| File | Opération | Écritures envoyées depuis la file | Clé anti-doublon |
|---|---|---|---|
| Ventes hors ligne (H2) | vente comptant (prévente ou encaissée en espèces) | `POST v1/vente/add/vno` (création), `POST v1/vente/add/item` (articles suivants), `POST v1/vente/net/vno`, puis `POST v1/vente/cloturer/vno` (espèces) ou `PUT v1/vente/terminerprevente/{id}` | `X-Client-Ref: HL2-<id local>` sur la création ; panier relu avant chaque ajout |
| | vente assurance / carnet | `POST v1/vente/add/assurance`, `POST v1/vente/add/item`, `POST v1/vente/net/assurance`, `PUT v1/vente/terminerprevente/{id}` | idem |
| Opérations de stock (H3) | réception BL (lots) | `POST v1/commande/add-lot` (+ `POST v1/commande/bon/items/checked-quantities`, information de pointage) | `X-Client-Ref: <HL3-…>-L<n>` par lot (depuis la 4.3.0) |
| | pointage BL / contrôle de commande | `POST v1/commande/bon/items/checked-quantities` / `POST v1/commande/item/checked-quantities` | valeur posée (renvoi sans risque) |
| | dates de péremption (fiche article) | `POST v1/fichearticle/add-lot` | relecture `GET v1/lot/listlot` |
| | saisie de périmés | `POST v1/gestionperime/add` | relecture `GET v1/gestionperime/saisie-encours` |
| | retour fournisseur | `POST v1/retourfournisseur/new` puis `POST v1/retourfournisseur/add-item` | `X-Client-Ref: <HL3-…>` (création), `<HL3-…>-L<n>` par ligne (depuis la 4.3.0) ; repère `[HL:…]` dans le commentaire |
| | emplacements | `POST v1/fichearticle/produit/update-lite-info` | valeur posée |
| Pointages RH par badge (terminal) | pointage | `POST v1/rh/pointages` | `id` du pointage dans le corps (demande 31) |

Ne sont **jamais** mis en file (en ligne seulement) : annulation de vente, ajustements, ordonnance et mesures du
client, réserve, PharmaML, paiement mobile money, ticket monnaie, inventaire (autre application). L'utilisateur
pense « ventes et retours » : ce sont bien les ventes et, dans les opérations de stock, les retours fournisseurs (avec
les réceptions, péremptions, périmés et emplacements).

Autres reprises automatiques, hors de ces files (pas des opérations de vente ni de stock, sans `X-Officine` en
5.9.0) : centre de support (`POST v1/support/events`, 50 événements / 7 jours au plus), empreintes partagées
(`POST` / `DELETE v1/rh/employes/{id}/empreintes`, `X-Client-Ref`), photo de contrôle d'un pointage enregistré
(`POST v1/rh/pointages/{id}/photo`), apprentissages des ordonnances (`POST v1/app-vente/ordonnances/corrections`).
Prestige Pointage (téléphone de l'employé) garde au plus **un** pointage (`POST v1/rh/moi/pointages`,
`X-Client-Ref`), renvoyé pendant 30 minutes puis abandonné ; le serveur le date à la réception : non concerné.

**2. L'officine de saisie était-elle gardée ?** Non avant la 5.9.0 : ni identifiant ni adresse du serveur avec les
éléments (la file partait vers le serveur configuré au moment de l'envoi). **Depuis la 5.9.0** : `officine.id` et
`officine.nom` lus à la connexion sont gardés avec chaque opération **au moment de la mise en file** (et la dernière
officine connue est gardée sur l'appareil avec l'adresse du serveur, pour une saisie hors ligne après un redémarrage).
Opérations mises en file par une version précédente, ou sous un serveur sans `synchronisation` : aucune officine,
jamais devinée → envoyées comme avant, sans `X-Officine` ni `X-Saisie-Le`.

**3. Une opération refusée `AUTRE_OFFICINE` peut-elle rester des jours sans bloquer les suivantes ?** Oui. Seules une
panne réseau, une session expirée et le refus 423 (heure du serveur fausse) arrêtent un envoi ; un refus n'arrête
jamais la file (il devenait une anomalie, la suivante partait). En 5.9.0, `AUTRE_OFFICINE` n'est pas une anomalie :
l'opération reste en attente, sans limite de durée (la purge ne touche que les opérations terminées), avec le
`msgAppli` affiché ; elle n'est plus envoyée à ce serveur. Une opération dont l'officine est connue et différente de
celle du serveur connecté n'est même pas proposée à l'envoi (pas d'appel, pas de ligne au journal du serveur). Elle
repart (après la confirmation habituelle) dès que le téléphone se connecte à l'officine dont l'identifiant est le sien.

**4. L'heure de saisie est-elle gardée ?** Oui, depuis toujours : vente = fin de la saisie (prévente ou encaissement
hors ligne) ; opération de stock = création de l'opération (les lignes ajoutées ensuite à la même opération en
gardent l'heure, donc la plus ancienne) ; pointage = heure de lecture du badge (à la minute). Gardée en heure locale du
téléphone, envoyée en UTC : `X-Saisie-Le: 2026-12-05T08:15:30Z`.

#### Ce que la 5.9.0 envoie (seulement si `capacites.synchronisation == true` et `synchronisationVersion >= 1`)

- Chaque **écriture** d'une opération de la file mise en file avec une officine : `X-Officine` (id de l'officine de
  saisie), `X-Saisie-Le` (ISO UTC à la seconde), `X-Officine-Nom` (encodé URL, si connu), `X-Appareil` (SHA-256
  hexadécimal de `v1/appareil/nom`, si le téléphone le fournit), `X-Poste` et `X-Client-Ref` comme avant. Jamais sur une
  lecture (`GET`), jamais sur une opération faite en ligne.
- 409 `AUTRE_OFFICINE` : gardée, `msgAppli` affiché, pas de relance vers ce serveur, file non bloquée.
- 409 `TROP_ANCIENNE` : sortie de la file, liste « Non enregistrées — à reprendre à la main » (type, référence, heure
  de saisie, officine, motif ; jamais de client).
- 423 `horlogeBloquee` : inchangé.
- À chaque connexion (juste après la mise à jour de la copie du catalogue) et au retour du serveur :
  `POST v1/app-vente/synchronisation/etat` avec `X-Officine` (officine
  connectée, comme le dit la note), `X-Appareil`, `X-Poste` ; corps `{enAttente, plusAncienne, parType}` (`0` compris ;
  types `VENTE`, `RECEPTION_BL`, `RETOUR_FRS`, `POINTAGE`, `AUTRE`) ; 400 / 404 ignorés.
- Serveur sans `synchronisation` : aucun changement, aucun nouvel en-tête, aucune annonce.

#### Écarts entre la note et le code du serveur (à corriger ou à confirmer)

1. **`memeOfficine` de l'annonce.** La note (§ 4) demande `X-Officine` = officine **où le téléphone vient de se
   connecter** ; `MobileSynchronisationRessource.etat` compare cet en-tête à l'officine du serveur (`memeOfficine =
   locale.equals(officine)`), et `SynchroTerminauxRessource` (l. 130) en tire `autreOfficine`. Avec la valeur demandée
   par la note, `memeOfficine` est **toujours vrai** (ou null) : il ne peut pas dire que « la file contient des
   opérations d'une autre officine ». Le test `test-synchro-terminaux-annonce.js` (l. 61-62) envoie au contraire
   l'officine **de la file**. La 5.9.0 suit la note (officine connectée). **Demande 80.1** : ajouter au corps un champ
   facultatif `autreOfficine` (nombre d'opérations en attente saisies dans une autre officine, connu du téléphone) et
   calculer `memeOfficine` / la colonne « autre officine » à partir de lui ; ou bien changer la note pour dire quelle
   officine envoyer quand la file en contient plusieurs. La 5.9.0 l'enverra dès que la route le lit (aujourd'hui elle
   ignorerait le champ).
2. **Portée du filtre.** La note parle « des opérations envoyées depuis la file » de la liste § 1.2 ; le filtre agit
   sur **toute écriture** (`POST`, `PUT`, `DELETE`, `PATCH`) qui porte `X-Officine` ou `X-Saisie-Le`, sauf
   `v1/app-vente/synchronisation/`. C'est ce qu'il faut (toutes les écritures d'une vente sont protégées : `add/item`,
   `net/vno`, `terminerprevente`, `cloturer/vno`), mais le journal compte **une ligne par écriture** (4 à 5 pour une
   vente), et seules la création (`X-Client-Ref`) et les lignes de `add-lot` / `add-item` peuvent être « déjà reçues ».
   À confirmer (sinon : une ligne par opération, regroupée par `X-Client-Ref` de la création).
3. **Types d'opération.** `SynchroTerminalRegles.typeOperation` range `v1/fichearticle/…` (péremptions,
   emplacements) et `v1/gestionperime/…` (périmés) dans `AUTRE`, et les pointages BL / contrôles de commande
   (`v1/commande/…/checked-quantities`) dans `RECEPTION_BL`. La 5.9.0 annonce les mêmes clés que le classement du
   serveur (`AUTRE`, `RECEPTION_BL`) pour que l'annonce et le journal concordent. **Demande 80.2** (facultative) :
   types `PEREMPTION`, `PERIME`, `EMPLACEMENT` (journal et annonce) ; la 5.9.x suivra.
4. **Identifiant de l'officine.** Note : « 32 caractères hexadécimaux » ; code : `[A-Za-z0-9-]{1,40}`, comparé en
   minuscules (`REPLACE(UUID(), '-', '')` à la migration). Sans conséquence : le téléphone accepte la forme du code et
   compare sans tenir compte de la casse. `officine.nom` peut être `null` (`MobileCapacitesRessource` l. 69) : géré.
5. **`X-Saisie-Le`.** Le code accepte aussi une heure ISO **sans** décalage (lue à l'heure du serveur), non citée par
   la note ; la 5.9.0 envoie toujours l'UTC avec `Z`. Une heure illisible désactive le contrôle d'âge sans refus :
   à garder ainsi.
6. **Âge maximal et pointages.** `KEY_SYNCHRO_AGE_MAX_HEURES` s'applique aussi à `POST v1/rh/pointages` (type
   `POINTAGE`) : réglé sous 72 h, il refuserait un pointage que la règle propre du pointage (72 h) accepte. La 5.9.0
   envoie `X-Saisie-Le` = heure de lecture du badge. À confirmer (ou exclure `POINTAGE` du contrôle d'âge).

#### Côté application

Prestige Mobile V3 5.9.0+62 (voir ci-dessus). Tests : `synchro_terminaux_590` (règles, en-têtes, ancien serveur,
file du stock), `synchro_terminaux_590_integration` (vrais clients HTTP contre un faux serveur qui applique les règles
du filtre : même officine, autre officine, `AUTRE_OFFICINE` sans blocage, `TROP_ANCIENNE` sur vente et pointage,
ancien serveur, annonce), `synchro_terminaux_590_ecrans`, `garde_590`.

Réponse attendue : demandes 80.1 et 80.2 (branche, commit), confirmation des points 2 et 6.

---

### Demande 81 — Pointage BL et contrôle réserve : quantités vendue et entrée par ligne ; total sur le ticket de prévente assurance (P2, retour du pharmacien du 15/12)

Retour du pharmacien du 15/12/2026 (Prestige Mobile) :

> « Pointage BL et contrôle réserve : ajoute qté entrée et qté vendue par ligne s'il y en a eu, de façon dynamique.
> Exemple : je traite un produit, je dois saisir le stock du pointage qui est différent du théorique, j'aurai à côté
> -5 en rouge et +3 en vert. - = vente et + = entrée, pour aider dans les indications. Et on lui applique le paramètre
> du stock réel ou théorique. »
>
> « Ticket de prévente assurance : on n'a pas le total de la vente, on en a besoin sur le ticket. »

Prise en compte côté application : Prestige Mobile V3 **5.10.0+63** (`docs/NOTE_VERSION_5.10.0.md`, code
`lib/reception/mouvements_pointage.dart`). L'application est prête : rien ne change tant que le serveur n'annonce pas
les capacités ci-dessous (aucune requête nouvelle, aucun indicateur).

#### Ce qui existe sur le serveur (lu, branches `synchros` 2db306f2, `PRES-/inventaire-reserve-mouvement-1112` 20bb2c9, `PRES-/plan1412-point5-ticket-question` 29b4b65)

Aucune route ne donne les quantités vendue et entrée d'un produit **depuis un instant précis** :

- `GET v1/produit/monitoring` et `monitoring-complet` (`MvtArticleParams`) : période en **jours** (`LocalDate`),
  pas de filtre par produit (paramètre `produitId` commenté) ;
- `GET v1/fichearticle/historique/{id}` : période en jours ;
- `GET v1/stock-movements` (« Point détaillé entrée/sortie ») et `GET v1/articlemvt/list` : écrans web, période en
  jours, recherche par texte, une ligne par mouvement ou par article sans quantités ;
- `GET v1/suivi-stock-vente/mouvement-vente` : ventes seulement, en jours.

Toutes compteraient en plus l'entrée **du BL lui-même** et les ventes faites le même jour **avant** la référence du
stock théorique : inutilisables pour cet usage.

#### A. Route du pointage BL

```
GET v1/commande/bon/{blId}/mouvements?reference=THEORIQUE|MACHINE[&depuis=<ISO-8601>][&detailId=<lg_BON_LIVRAISON_DETAIL>]
```

Capacité : `"mouvementsPointageBl": true` dans la réponse de `GET v1/reception/parametres` (déjà lue par l'application
à l'ouverture du pointage, demande 75 ; aucune requête de plus).

Réponse (HTTP 200) :

```json
{
  "success": true,
  "reference": "THEORIQUE",
  "jusqua": "2026-12-15T10:42:07Z",
  "lignes": [
    {
      "lg_BON_LIVRAISON_DETAIL": "6f0c…",
      "lg_FAMILLE_ID": "0b1d…",
      "depuis": "2026-12-15T07:58:12Z",
      "qteVendue": 5,
      "qteEntree": 3
    }
  ]
}
```

- Une ligne par ligne du BL (toutes, ou la seule `detailId`), même à 0 / 0. `qteVendue` et `qteEntree` : entiers
  **positifs ou nuls** (l'application affiche « -5 » en rouge et « +3 » en vert, et rien quand la valeur est 0).
- `depuis` / `jusqua` : bornes réellement appliquées (heure du serveur, ISO 8601 avec fuseau) ; pour le contrôle et le
  support, l'application ne les affiche pas.
- Refus : `{success:false, msg}` (BL inconnu…) ; 401 sans session. Aucun droit nouveau : mêmes droits que
  `GET v1/commande/bon/items/{id}` (lecture du pointage).

**Sémantique de la période — lien avec le paramètre `KEY_BL_COMPARAISON_STOCK` (Théorique / Machine)** : la période
explique l'écart entre le stock de référence affiché par le pointage et ce que l'utilisateur compte maintenant.

- `reference=THEORIQUE` (stock théorique = `Stock_Init` + reçu + UG) : `Stock_Init` est figé à la création de la ligne
  du BL (`TBonLivraisonDetail.intINITSTOCK`, `dtCREATED`, `OrderServiceImpl` ligne ~262). Période **par ligne** : de
  `dtCREATED` de la ligne du BL à maintenant. **L'entrée de ce BL est exclue** (elle est déjà dans le théorique). Le
  paramètre `depuis` est ignoré.
- `reference=MACHINE` (stock actuel `lg_FAMILLE_QTE_STOCK`, relu avec les lignes) : période de `depuis` (heure où
  l'application a relu les lignes, UTC) à maintenant ; `depuis` absent ou dans le futur : maintenant (0 / 0).
  L'entrée de ce BL est comptée si elle a lieu dans la période (validation du BL pendant le pointage).
- L'application envoie la référence du paramètre **en vigueur** : celui du serveur quand `controleBlCentralise` est
  vrai (demande 75), sinon le réglage du terminal. Le stock de référence et l'écart du rapport ne changent pas.

**Ce qui est compté** (stock de l'emplacement de l'utilisateur, comme `lg_FAMILLE_QTE_STOCK`) :

- `qteVendue` : quantités sorties par des ventes **clôturées** (comptant, assurance, carnet, dépôt) sur la période,
  nettes des annulations et retours de vente de la même période (jamais négative : 0 au plus bas) ; préventes non
  clôturées exclues ;
- `qteEntree` : entrées en stock (BL entrés, hors ce BL en théorique), ajustements positifs, transferts entrants
  (réserve → rayon pour le stock du rayon) ;
- les autres sorties (ajustements négatifs, périmés, retours fournisseur, transferts sortants) ne sont pas comptées
  dans `qteVendue` ; un champ facultatif `qteAutresSorties` est bienvenu (l'application l'ignore aujourd'hui).

#### B. Route du contrôle réserve (pointage d'une suggestion traitée)

```
GET v1/suggestion-reserve/{id}/mouvements?depuis=<ISO-8601>[&detailId=<lg_SUGGESTION_RESERVE_DETAIL_ID>]
```

Capacité : dans l'entête de `GET v1/suggestion-reserve/{id}/pointage` (déjà lu à chaque ouverture), ajouter
`"mouvements": true` et `"dt_LECTURE": "<ISO-8601>"` = heure du serveur où `int_STOCK_THEORIQUE` (stock de la
destination MAINTENANT) a été lu. L'application renvoie cette heure dans `depuis` (sans `dt_LECTURE` : l'heure de sa
propre lecture, en UTC).

Réponse : même forme que A, clé de ligne `lg_SUGGESTION_RESERVE_DETAIL_ID`. Période : de `depuis` à maintenant, sur le
stock de la **destination** de la suggestion (rayon pour `RAYON`, réserve pour `RESERVE`). Le théorique de la
destination étant lu à l'ouverture, ce sont les mouvements survenus pendant le comptage. Il n'y a pas de paramètre
théorique / machine pour la réserve (le théorique est déjà le stock du moment) : rien à appliquer. Refus : ceux de
`GET {id}/pointage` (dont 403 `interdit` du droit `P_RESERVE_SUGGESTION`) ; l'application masque alors les
indicateurs sans rien constater.

#### C. Total sur le ticket de prévente assurance / carnet (image du serveur)

`TicketPrevente.lignes()` produit bien `Total vente;…;0` pour une vente assurance ou carnet, mais la mise en page
image (`rest/service/ticket/ConversionTicket.prevente()`, nouveau modèle, route `GET v1/vente/ticket/prevente/{id}/image`
et impression de la caisse) **ignore cette ligne** : seuls « NET À PAYER » (part client) et la part de l'organisme sont
dessinés. Demande : dessiner « Total vente » (bloc `TOTAUX`, avant la remise et le net, `Style.NORMAL`, 58 et 80 mm)
et annoncer `"ticketPreventeTotal": true` dans `GET v1/app-vente/capacites`. Depuis la 5.10.0, tant que cette capacité
est absente, Prestige Mobile compose le ticket de prévente assurance / carnet avec son gabarit local (« Total Brut »,
« Part Assurance », « PART CLIENT », QR de la référence) ; la capacité présente, il reprend l'image du serveur. La
prévente comptant n'est pas concernée (le net à payer y est le total).

#### Côté application

Prestige Mobile V3 5.10.0+63. Tests : `mouvements_5100` (lecture tolérante, paramètre THEORIQUE / MACHINE, capacités),
`mouvements_5100_integration` (vrais clients HTTP contre un faux serveur : paramètres envoyés, 404 / 500 / 401),
`mouvements_5100_ecrans` (pointage BL et contrôle réserve, 360 × 640, texte × 1 et × 1,3),
`ticket_prevente_assurance_5100` (total sur le ticket, 58 / 80 mm, Sunmi et aperçu), `garde_5100`.

Réponse attendue : branche et commit des points A, B et C, et confirmation de la liste « ce qui est compté ».

### Demande 81 : livrée (branche `PRES-/demande81-mouvements-pointage`, tête `d0ad735`), pas encore fusionnée dans `integration/recette-2026-10-29`

Lu le 15/12 : 4 commits au-dessus de `be0de48` (tête de `integration/recette-2026-10-29` au 15/12) : `4d05e45` (A),
`27f1587` (B), `92b0a05` (C) et `d0ad735` (annulation d'un retour fournisseur comptée en entrée). Code relu
(`CommandeRessource.mouvementsPointageBl`, `MouvementsPeriodeService`, `PeriodeMouvements`, `CumulMouvements`,
`ReceptionMobileService`, `SuggestionReserveRessource.mouvements`, `SuggestionReserveServiceImpl.pointage` /
`mouvements`, `MobileCapacitesRessource`, `ConversionTicket.prevente`) : **conforme à ce que Prestige Mobile 5.10.0
attend, aucun changement côté application.**

- A : `GET v1/commande/bon/{blId}/mouvements?reference=THEORIQUE|MACHINE[&depuis][&detailId]` ; capacité
  `mouvementsPointageBl: true` dans `GET v1/reception/parametres` ; réponse `{success, reference, jusqua, [depuis],
  lignes:[{lg_BON_LIVRAISON_DETAIL, lg_FAMILLE_ID, depuis, qteVendue, qteEntree, qteAutresSorties}]}`, une ligne par
  ligne du BL même à 0 / 0. THEORIQUE : période par ligne depuis `dt_CREATED` de la ligne du BL, entrées de ce BL
  exclues, `depuis` ignoré ; MACHINE : depuis `depuis` (absent, illisible ou futur : maintenant, 0 / 0), entrée du BL
  comptée. Stock du rayon de l'emplacement de l'utilisateur. Refus `{success:false, msg}` en HTTP 200 (BL ou ligne
  inconnus, référence invalide) ; 401 `{success:false, code:"SESSION"}` sans session. Aucun droit de plus que la session,
  comme `bon/items/{id}` (qui n'en vérifie pas).
- B : `GET v1/suggestion-reserve/{id}/mouvements?depuis[&detailId]`, clé `lg_SUGGESTION_RESERVE_DETAIL_ID`, mêmes
  refus que `{id}/pointage` (401, 403 du droit `P_RESERVE_SUGGESTION`) ; entête du pointage : `mouvements: true` et
  `dt_LECTURE` (ISO 8601 avec fuseau) tant que la suggestion n'est pas contrôlée, `mouvements: false` ensuite. Stock de
  la destination (rayon pour `RAYON`, réserve sinon) ; champ `destination` en plus.
- C : `« Total vente »` dessiné dans le bloc `TOTAUX` de l'image du ticket de prévente (assurance et carnet ; la
  prévente comptant n'a pas cette ligne) ; `ticketPreventeTotal: true` dans `GET v1/app-vente/capacites`.
- « Ce qui est compté » : ventes clôturées nettes des annulations (jamais négatif), entrées (BL, ajustements positifs,
  transferts entrants ; annulation d'un retour fournisseur), autres sorties à part dans `qteAutresSorties`.

Champs en plus (`qteAutresSorties`, `depuis` en tête pour MACHINE, `destination`) : ignorés par l'application. Les
heures renvoyées (`dt_LECTURE`) portent un fuseau ; l'application les renvoie telles quelles (le `+` d'un fuseau est
encodé dans la requête). Tant que la branche n'est pas déployée, les capacités sont absentes et rien ne change.
Aucune nouvelle demande.

### Transmission du serveur du 15/12 : commentaire par ligne d'inventaire (`TRANSMISSION_MOBILE_2026-12-15_commentaire-ligne-inventaire.md`)

Reçue et jointe à ce dossier. **Prestige Mobile n'a pas d'écran d'inventaire ni de comptage** (le mot n'apparaît dans
`lib/` que pour la date du dernier inventaire d'un produit et la catégorie du signalement) : rien à faire dans cette
application. La demande concerne Prestige Inventaire.

Route vérifiée dans `integration/recette-2026-10-29` (commit `66ddec5`, migration `V8.5.9__commentaire_ligne_inventaire.sql`,
`t_inventaire_famille.str_COMMENTAIRE VARCHAR(255) NULL`) : `POST v1/inventaire/ligne/commentaire`
(`InventaireRessource.majCommentaireLigne`, `InventaireServiceImpl.enregistrerCommentaireLigne`,
`CommentairesInventaire.normaliser`) rend 200 `{success:true, str_COMMENTAIRE}` (vide = retiré), 404 « Cette ligne
d'inventaire n'existe plus. », 409 sur un inventaire clôturé (« … le commentaire n'a pas été enregistré … »), 401 sans
session ; un champ `status` est ajouté à ces réponses. Texte normalisé (caractères de contrôle, espaces multiples), coupé
à 255 caractères, non journalisé, sans effet sur la quantité ni sur `dt_UPDATED`. `GET v1/inventaire/detail` porte
`str_COMMENTAIRE` (jamais `null`) sur chaque ligne et accepte `str_TYPE=COMMENTE`. Conforme à la transmission.

### Demande 84 — Mise à jour de l'emplacement d'un produit (`POST v1/fichearticle/produit/update-lite-info`) : droit, produit inconnu, emplacement inconnu (P2, constat de l'équipe mobile du 17/12)

**Contexte.** Prestige Mobile 5.12.0 ajoute le mode « Par emplacement » au menu « Mise à jour Emplacement ». On
choisit un emplacement, on scanne ou on cherche les produits, puis la validation met à jour les produits **un par un**
avec la route existante :

```
POST v1/fichearticle/produit/update-lite-info
{ "id": "<lg_FAMILLE_ID>", "rayonId": "<lg_ZONE_GEO_ID>" }
→ 202 { "success": true, "conflits": [], "msg": "" }
```

Il ne faut **pas de nouvelle route**, ni de route par lot : un appel par produit convient. Ce mode envoie seulement
plus de mises à jour d'affilée que l'écran actuel. En relisant la route (`integration/recette-2026-10-29`, tête
`98617e36` : `FicheArticleRessource.updateProduit` → `FicheArticleServiceImpl.updateProduitLiteInfo`), nous avons
relevé trois points.

#### 84.1 — Aucun droit n'est vérifié (P2, sécurité)

`AuthenticationFilter` exige bien une session (401 sinon). En revanche, `updateProduit` ne vérifie **aucun
privilège**, alors que les routes voisines le font (`P_BTN_IMPORT_ARTICLE`, `P_SM_PARAMETER_MANAGER`, …). Tout
compte connecté peut donc changer l'emplacement, le code EAN fabricant, les codes géo et le colisage de n'importe quel
produit. Cela vaut depuis le web comme depuis le mobile.

Demandé :

- Vérifier un privilège avant toute écriture. Deux choix possibles, que le serveur arbitre :
  - **(recommandé)** créer un nouveau privilège, par exemple `P_MAJ_EMPLACEMENT`, qui ne porte que sur le
    changement d'emplacement (`rayonId`) ;
  - ou réutiliser le privilège qui autorise déjà la modification de la fiche article sur le web, pour toute la
    route.
- Une migration doit donner ce privilège à **tous les profils qui ont aujourd'hui accès** à l'écran web ou au menu
  mobile, pour que personne ne perde l'accès le jour du déploiement.
- Sans le droit, rendre **403** `{ "success": false, "msg": "Vous n'avez pas le droit de modifier l'emplacement des produits." }`
  et ne rien écrire. Garder 401 en l'absence de session, et l'appliquer avant le 403, comme pour la demande 61.
- Ajouter le privilège à `GET v1/user/droits`, pour que l'application puisse masquer le menu aux comptes qui ne l'ont
  pas.

#### 84.2 — Un produit inconnu provoque une erreur 500 (P3)

`updateProduitLiteInfo` fait `em.find(TFamille.class, id)` puis utilise le résultat sans tester `null`
(`ModificationFiche.photo(famille)`, `famille.set…`). Un `id` inconnu ou supprimé, par exemple un produit retiré entre
le scan et la validation, provoque donc une `NullPointerException` et une **erreur 500** sans message.

Demandé : **404** `{ "success": false, "msg": "Ce produit n'existe plus." }`, sans écriture ni ligne de journal.

#### 84.3 — Un emplacement inconnu **vide** l'emplacement du produit (P2, perte de donnée)

Quand `rayonId` n'est pas vide, `em.find(TZoneGeographique.class, rayonId)` est affecté sans contrôle :

```java
TZoneGeographique geographique = em.find(TZoneGeographique.class, updateProduit.getRayonId());
famille.setLgZONEGEOID(geographique);   // null si l'id est inconnu
famille.setLgZONEGEOID(geographique);   // (ligne en double)
```

Un `rayonId` inconnu efface donc l'emplacement du produit, et la route répond quand même **202**. C'est notamment le
cas de `ALL`, le pseudo-emplacement « Tous » que `GET v1/common/rayons` (`CommonRessource.loadRayons`) ajoute à la liste
pour les filtres. Un client qui le propose comme emplacement cible efface les emplacements sans le savoir.

Prestige Mobile 5.12.0 ne propose plus et n'envoie plus `ALL`, mais la route doit se protéger elle-même.

Demandé :

- Si `rayonId` est fourni et ne correspond à aucune zone géographique, rendre **400**
  `{ "success": false, "msg": "Emplacement inconnu." }` et ne **rien écrire**, pas même les autres champs du corps.
- Retirer la ligne `setLgZONEGEOID` en double.
- Le comportement actuel pour `rayonId` absent ou vide est conservé : l'emplacement reste inchangé.

#### Ce qui ne change pas

- Le contrat de succès reste le même : **202** avec `success`, `conflits` et `msg` (contrôle des codes géo, plan du
  29/11, point 6).
- La journalisation `MODIFICATION_FICHE_PRODUIT` est conservée, au nom de l'utilisateur connecté.
- Les autres champs du corps (`codeEanFabriquant`, `codeGeoArticle`, `codeGeoReserve`, `colisage`) ne changent pas.
- Aucune donnée de patient ou de client n'est concernée.

#### Côté application

- Prestige Mobile 5.12.0 et PrestigePOS 1.25.0 traitent déjà tout code autre que 202 comme un échec **de la ligne
  concernée**. Le produit reste dans la liste pour réessayer, et les autres produits continuent d'être mis à jour.
- Prestige Mobile 5.13.0 et PrestigePOS 1.26.0 **affichent le `msg` du serveur** dès qu'il est présent (403, 404,
  400, 409, 500… ; à défaut `message`, `errors`, `error` ou un texte court), dans les deux modes de « Mise à jour
  Emplacement » et dans « Mise à jour EAN » (même route). Sans message, le texte d'avant reste affiché (« Refusé par le
  serveur (HTTP n). » par ligne, « Échec de la mise à jour de l'emplacement. » sinon) ; 401 : traitement de session
  habituel. Le corps de la réponse n'est jamais journalisé. Le menu sera masqué selon `GET v1/user/droits` quand le
  privilège y figurera.
- Pour l'application, aucune capacité n'est nécessaire : les trois changements ne touchent que les cas d'erreur.

---

### Demande 86 — Recherche « contient » : plusieurs mots dans n'importe quel ordre pour les produits et les clients ; texte de recherche passé en paramètre dans les listes de commandes et de BL (P3 ; P2 pour 86.3, retour du pharmacien du 18/12)

Numéro : **86**, et non 85, parce que le serveur a déjà nommé une branche `PRES-/demande85-commentaire-ligne-inventaire` (demande renumérotée 83 côté applications) ; le numéro 85 reste inutilisé pour éviter toute confusion.

**Contexte.** Le pharmacien demande, le 18/12, de pouvoir chercher « par contient » : « comme ça on peut saisir une
partie du code ou du nom », au menu Pointage BL, puis aussi dans la recherche de client de la vente à crédit, la
recherche de produit, la Réception BL et le Contrôle Livraison. Prestige Mobile 5.13.0 (et PrestigePOS 1.26.0) le
font **sans attendre le serveur** :

- les listes qui sont lues en entier (BL de la période dans Pointage BL, commandes et BL de la Réception BL,
  commandes et produits du Contrôle Livraison, lignes d'un BL) sont filtrées sur l'appareil : chaque mot tapé, quelque
  part, sans casse ni accents ;
- les produits (`GET v1/vente/search`) et les clients de la vente à crédit (`GET v1/client/all`) sont trop nombreux
  pour être lus en entier. L'application envoie donc, par défaut, la recherche « contient » que le serveur sait déjà
  faire : `query=%doli%1000` pour les produits (`SalesServiceImpl.buildSearchProduitPredicats` ajoute `%` et garde
  les jokers), `mode=contient` pour les clients (`ClientServiceImpl.findClientAssurance`, `util.RechercheClient`,
  retours du 13/10). Un numéro (téléphone, matricule) part sans joker avec `mode=contient`.

Serveur lu (lecture seule) : `integration/recette-2026-10-29`, tête `98617e36`. Il reste deux limites côté serveur, et
un point de sécurité relevé en lisant les routes.

#### 86.1 — Produits (`GET v1/vente/search`) : chaque mot, dans n'importe quel ordre (P3)

Aujourd'hui `query=%doli%1000` devient `LIKE '%doli%1000%'` : les mots doivent être **dans l'ordre tapé**.
« 1000 doli » ne trouve pas « DOLIPRANE 1000MG », alors que l'utilisateur pense « tous les mots ».

Demandé, **sans changer le paramètre** : quand `query` contient un `%`, le découper en mots (sur `%` et les espaces)
et exiger que **chaque mot** figure dans l'un des champs déjà cherchés (`intCIP`, `strCODEARTICLE`, `strNAME`,
`codeEanFabriquant`, `intEAN13`), c'est-à-dire un `AND` de `OR (champ LIKE '%mot%')`. Même règle dans
`produitsCount`. L'ordre (`ordreRechercheProduits` : codes exacts d'abord, puis le nom) et la pagination ne changent
pas. Sans `%` (« commence par », codes scannés), rien ne change.

#### 86.2 — Clients (`GET v1/client/all`, `mode=contient`) : chaque mot, dans n'importe quel ordre (P3)

Avec `mode=contient`, `util.RechercheClient.motif` donne `%kouassi%awa%` : « awa kouassi » ne trouve pas le client
dont le prénom est saisi avant le nom. Demandé : avec `mode=contient` seulement, chaque mot doit figurer dans l'un des
champs déjà cherchés (matricule, prénom, nom, code interne ; téléphone et adresse quand le mot est un numéro, sans
séparateurs). Sans `mode` ou avec `mode=commence`, rien ne change. Le même traitement conviendrait à
`GET v1/client/lambda` (`findClientLambda`).

Pour 86.1 et 86.2 : merci de confirmer que la comparaison ignore les accents et la casse (interclassement
`utf8_general_ci` ou équivalent des colonnes `str_NAME`, `str_FIRST_NAME`, `str_LAST_NAME`). Si ce n'est pas le cas,
comparer sur une forme sans accents.

#### 86.3 — Texte de recherche inséré dans la requête SQL (P2, sécurité)

En lisant les routes des listes, nous avons vu que le texte tapé est **collé dans la requête** au lieu d'être passé en
paramètre :

- `OrderServiceImpl.fetchListBonsDetails` et `getListBonsDetailsCount` (`GET v1/commande/bon/items/{id}?query=`,
  lignes d'un BL) : `String.format(" AND (t.lgFAMILLEID.intCIP LIKE '%s' …)", search + "%", …)` dans une requête JPQL ;
- `OrderServiceImpl.buildQuery` (`GET v1/commande/list` et `v1/commande/list/passees`) :
  `" AND (o.str_REF_ORDER LIKE '{search}' …)".replace("{search}", search)` dans une requête SQL native.

Une apostrophe dans la saisie (« L'OREAL ») casse la requête, et un texte construit exprès peut la modifier. Demandé :
passer le motif en paramètre lié (`setParameter`), comme `getListBonsPredicats` (critères JPA). Le résultat attendu ne
change pas. L'application ne dépend pas de ce point : elle envoie à ces routes des codes scannés, ou un texte vide puis
filtre sur l'appareil.

#### Ce qui ne change pas

- Aucune route, aucun paramètre, aucune capacité nouvelle : 86.1 et 86.2 ne changent que la façon de comparer quand
  le client demande déjà « contient » (`%` dans `query`, ou `mode=contient`).
- `GET v1/commande/list-bons` (Pointage BL) n'a pas besoin de changer : l'application lit tous les BL de la période
  (`limit=9999`) et cherche sur l'appareil, y compris le grossiste et le n° de commande.
- Aucune donnée de patient ou de client n'est envoyée en plus ; les journaux ne contiennent pas les saisies.

#### Côté application

- Prestige Mobile 5.13.0 et PrestigePOS 1.26.0 envoient déjà les formes ci-dessus. Avec un serveur qui n'a pas 86.1 ou
  86.2, les mots doivent être dans l'ordre tapé ; avec un serveur qui n'a pas `mode` (antérieur aux retours du 13/10),
  un numéro de client est cherché par son début, comme avant.
- Le réglage « Commence par » reste disponible (Réglages > Apparence et puce « Début / Contient » de la vente).


### Demande 84 : livrée (branche `PRES-/demande84-emplacement-produit`, tête `eac3724f`), pas encore fusionnée dans `integration/recette-2026-10-29`

Réponse du serveur du 18/12 jointe : `TRANSMISSION_MOBILE_2026-12-18_demande84-emplacement.md`. Code relu
(`FicheArticleRessource.updateProduit`, migration `V8.8.9__droit_maj_emplacement.sql`), conforme à la demande :
401 sans session, puis 403 sans `P_MAJ_EMPLACEMENT` (seulement quand `rayonId` est fourni, et seulement si le
privilège existe en base), puis 404 « Ce produit n'existe plus. » et 400 « Emplacement inconnu. » (dont `ALL`), tous
avant la moindre écriture ; 202 inchangé. La migration donne le droit à tous les rôles ; `GET v1/user/droits` le
liste. Tête de `integration/recette-2026-10-29` au 18/12 : `fe02b2dd`, qui ne contient pas encore la branche.

Côté application : Prestige Mobile 5.13.0 / PrestigePOS 1.26.0 affichent déjà le `msg` de ces refus sur la ligne
concernée. Le menu n'est **pas** masqué selon `P_MAJ_EMPLACEMENT` : un serveur qui n'a pas encore la migration ne le
liste pour personne, et le masquer ferait disparaître le menu pour tous les comptes.

### Demande 87 — Messagerie entre collègues sur le mobile : deux précisions au cahier du 21/12 (`extrait` des conversations, nombre de destinataires d'un groupe) (P3, constat de l'équipe mobile du 21/12)

Le cahier `docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md` sert de demande pour le lot serveur **S1** (§ 6 : `version`
du profil, pagination et curseur du fil, `X-Client-Ref` sur `envoyer`, `a-signaler?canal=mobile`, 401 avec
`X-Appareil`, `non-lus`, `depuis`, annonce dans les capacités). Le pharmacien a validé toutes les recommandations du
§ 12. Prestige Mobile V3 5.16.0+70 (et PrestigePOS 1.29.0+56, code partagé) livre le lot **M1 en mode compatible** avec
le serveur actuel (branche `integration/recette-2026-10-29`, fusion `14295e191`), relu en lecture seule. En vérifiant
chaque forme de réponse du § 2.2 contre `MessagesInternesRessource.java` et `MessageInterneService.java`, deux points
manquent au § 6 du cahier :

#### 87.1 — `GET v1/messages-internes/conversations` : champ `extrait` (question 7, validée)

La question 7 (§ 12) est validée : « ajout d'un champ `extrait` de 80 caractères à `conversations` », mais le champ
n'est pas repris dans le tableau du § 6.2. Aujourd'hui `conversations` rend `avec`, `nom`, `dernier`, `total`,
`nonLus` seulement. Demandé : `extrait` = les 80 premiers **points de code** du dernier message échangé avec ce
collègue (envoyé ou reçu ; « … » si coupé, comme `MessagesInternes.extrait`), jamais journalisé. Sans lui, la liste
des conversations (E1) affiche le nombre de messages, et le bandeau du mode compatible « Awa : 2 nouveaux
messages » sans aucun texte. L'application l'affiche déjà s'il est présent (aucune nouvelle version à attendre).

#### 87.2 — `GET v1/messages-internes/destinataires` : nombre de personnes qui recevront un message de groupe

Pour un groupe, `membres` compte les membres actifs **y compris l'utilisateur de la session**
(`COUNT(*) … JOIN t_user … 'enable'`), alors que `envoyer` n'écrit pas à l'expéditeur (`MessagesInternes.destinataires`).
L'écran « Nouveau message » annonce donc « 3 membres » pour un message qui partira à 2 personnes. Demandé, sans
toucher à `membres` (le web le lit) : un champ en plus `destinataires` = membres actifs **sans** l'utilisateur de la
session, le nombre que rendra `envoyer`. L'application l'affichera s'il est présent (« part à 2 personnes »), sinon
« 3 membres » comme aujourd'hui.

Rien d'autre ne manque pour le mode compatible : `deconnecte:true` est traité comme un 401 (reconnexion, requête
rejouée, sinon retour à la connexion), `a-signaler` n'est jamais appelé (il volerait le toast du poste), aucun envoi
automatique n'est fait (pas d'anti-doublon), le fil est lu en entier (500 derniers) et `lus` ne reçoit que les messages
réellement affichés. Les tests de l'application tournent contre un faux serveur qui reproduit ce code
(`test/outils/faux_serveur_messagerie.dart`).

### Demande 88 — Pointage BL : ouverture exclusive d'un BL en pointage (réservation atomique, libération, reprise) (P2, demande du pharmacien du 21/12)

Demande du pharmacien : « Pointage BL : ne pas permettre d'ouvrir un même BL sur deux terminaux différents. »

**Ce que l'application fait dès Prestige Mobile V3 5.17.0+71 (et PrestigePOS 1.30.0+57, code partagé), avec les routes
existantes** (`ReceptionMobileRessource` / `ReceptionMobileService`, D16, table `t_reception_session`, relues en
lecture seule sur `integration/recette-2026-10-29`) :

- à l'ouverture d'un BL à pointer : `POST v1/reception/{blId}/presence` `{appareil}` puis
  `GET v1/reception/{blId}/presence` ; si un **autre appareil** (autre couple utilisateur + appareil ; le même
  utilisateur sur un autre terminal compte) a un `depuis` antérieur au sien (égalité : départage par
  `utilisateurId` + `appareil`), l'ouverture est refusée : « Ce BL est déjà ouvert par X sur l'appareil Y depuis
  HH:MM. », « Réessayer », « Retour », aucune saisie ;
- BL ouvert : signal toutes les 20 s (avec `detailId` de la ligne en cours), suspendu en arrière-plan, revérifié au
  retour ; un autre terminal plus ancien qui apparaît (course) fait passer le BL en lecture seule sur ce terminal ;
- `appareil` = empreinte de l'appareil (64 hexadécimaux, celle de `X-Appareil` et de `v1/appareil/nom`), à défaut
  l'identifiant du journal du terminal (`T-XXXXXX`) ; le nom affiché vient de `GET v1/appareil/nom` ;
- hors ligne, routes absentes (404 de route), BL inconnu, erreur réseau : pointage non bloqué (comme avant), avis
  discret « Vérification des autres terminaux impossible ».

**Limites de cette exclusion « côté application »**, qui justifient la demande :

1. **Pas d'atomicité** : `POST presence` enregistre toujours le signal et `GET presence` est une lecture séparée. Deux
   terminaux qui ouvrent le même BL dans la même seconde se départagent bien (même règle des deux côtés), mais un
   signal perdu (coupure Wi-Fi > 120 s, application en arrière-plan) laisse un autre terminal prendre le BL : le
   premier ne le découvre qu'à la revérification suivante (lecture seule, mais des quantités ont pu être saisies des
   deux côtés entre-temps).
2. **Pas de libération** : un terminal qui quitte le BL reste « présent » jusqu'à 120 s après son dernier signal ; le
   collègue qui veut le reprendre aussitôt est refusé pendant ce délai.
3. **Pas de contrôle à l'écriture** : `POST v1/commande/bon/items/checked-quantities` accepte la quantité de n'importe
   quel terminal ; un terminal ancien (avant 5.17.0), le web ou un terminal hors ligne qui resynchronise écrit sans
   rien demander.
4. **Pas de reprise** : un terminal oublié allumé sur le BL (au comptoir, en réserve) bloque tout le monde tant qu'il
   signale ; personne ne peut reprendre la main.

#### 88.1 — Réservation atomique à l'ouverture

`POST v1/reception/{blId}/reservation` (ou `POST …/presence` avec `{"reserver": true}`, au choix du serveur) corps
`{appareil, detailId?}` :

- dans **une seule transaction** (verrou de ligne sur le BL, ou contrainte d'unicité « un détenteur vivant par BL ») :
  si aucun autre couple utilisateur + appareil n'a de signal de moins de 120 s sur ce BL, ou si le détenteur est
  le même couple → réservation accordée (ou prolongée), `200 {success:true, detenteur:true, depuis}` ;
- sinon **409** `{success:false, code:"BL_OCCUPE", utilisateurId, utilisateur, appareil, nomAppareil?, depuis,
  msg:"Ce BL est déjà ouvert par … sur l'appareil … depuis HH:MM."}` (nom de l'appareil par l'empreinte, comme
  `v1/appareil/nom`, pour éviter une seconde lecture) ;
- le signal périodique (toutes les 20 s) passe par la même route et **prolonge** la réservation du détenteur ; un
  non-détenteur reçoit 409 (c'est ce qui remplace la « course » de l'application) ;
- 404 « Ce BL n'existe pas. » inchangé ; 401 sans session comme aujourd'hui (filtre) ; aucun journal du nom ni de
  l'appareil.

#### 88.2 — Libération explicite à la fermeture

`DELETE v1/reception/{blId}/presence` (corps ou paramètre `appareil`) : retire le signal (et la réservation) de ce
couple utilisateur + appareil ; `200 {success:true}` même s'il n'y avait rien (idempotent) ; jamais celui d'un autre
couple. L'application l'appellera en quittant l'écran du BL (Retour, rapport validé, déconnexion) ; en cas d'échec
(réseau), l'expiration prend le relais.

#### 88.3 — Expiration conservée à 120 s

Un détenteur sans signal depuis plus de 120 s perd la réservation (terminal éteint, application tuée, Wi-Fi coupé) ;
même règle que `GET presence` aujourd'hui. Merci de garder `depuis` qui repart à zéro après une interruption de plus
de 120 s, et d'indiquer si la durée devient un paramètre (`KEY_…`) : l'application lit alors la valeur annoncée
(88.6) pour son intervalle de signal (un tiers de la durée).

#### 88.4 — Contrôle à l'écriture (recommandé)

`POST v1/commande/bon/items/checked-quantities` (et l'écriture groupée si elle existe) : si une réservation vivante
d'un **autre** couple existe sur le BL de la ligne → **409** `{success:false, code:"BL_OCCUPE", …}` (mêmes champs que
88.1) sans écrire. Sans réservation vivante (web, ancien terminal, BL jamais ouvert en pointage) : écriture comme
aujourd'hui. L'application garde la quantité comme « non enregistrée » et affiche le message.

#### 88.5 — « Reprendre » pour un responsable (facultatif)

`POST v1/reception/{blId}/reservation/reprendre` `{appareil}` : réservée à un droit (ex. nouveau
`P_BL_REPRENDRE_POINTAGE`, listé dans `GET v1/user/droits`) ; transfère la réservation au demandeur, l'ancien
détenteur reçoit 409 à son signal suivant (son écran passe en lecture seule avec « Repris par X à HH:MM »). Trace dans
le journal d'audit du serveur (qui, quand, BL), sans nom d'appareil en clair. Sans droit : 403 `{interdit:true, msg}`.

#### 88.6 — Annonce

Capacité dans `GET v1/reception/parametres` : `"reservationBl": true` (et `"dureeReservationBlSecondes": 120` si elle
devient un paramètre). **L'application bascule sur 88.1 à 88.5 dès que la capacité est annoncée** (ou, à défaut, quand
le serveur annonce une version qui les contient) ; sans elle, elle garde le comportement 5.17.0 décrit ci-dessus.
Aucune nouvelle version de l'application n'est nécessaire pour un serveur qui n'a pas encore la demande.

Tests de l'application : faux serveur qui reproduit `t_reception_session` (signal, `depuis`, 120 s ;
`test/outils/presence_bl_fictive.dart`), données fictives.

---

### Demande 89 — Pointage BL : explication des écarts (motif, produit confondu, commentaire) gardée sur le serveur (P3, demande du pharmacien du 22/12)

Réponse du serveur (23/12) : contrat définitif, capacité explicationsEcartsV2, livré en recette 1410420ca

Demande du pharmacien : sur une ligne du pointage BL en écart, pouvoir **expliquer l'écart** (« confusion avec un autre
produit », « erreur à la vente »…) et retrouver cette explication dans le rapport ; repérer aussi les écarts qui se
compensent (une confusion à la vente ou à l'entrée donne -1 sur A et +1 sur B).

**À étudier après la fusion des demandes 86 à 88** : elles touchent les mêmes écrans de pointage.

**Ce que l'application fait dès Prestige Mobile V3 5.19.0+73 (et PrestigePOS 1.32.0+59, code partagé), sans le
serveur** :

- « Expliquer l'écart » sur une ligne **en écart** (compté ≠ stock de référence Théorique / Machine), seulement quand
  la saisie est possible : droit de modifier le pointage (`P_BL_MODIFIER_POINTAGE`, demande 75) et BL non tenu par un
  autre terminal (5.17.0, demande 88) ;
- motif parmi une **liste fermée** : `CONFUSION` (Confusion avec un autre produit : choix d'une autre ligne du même
  BL), `ERREUR_VENTE` (Erreur à la vente), `ERREUR_LIVRAISON` (Erreur de livraison / réception), `CASSE_PERIME`
  (Casse ou périmé), `AUTRE` ; commentaire court facultatif (**200 caractères**, indication « pas de nom de patient »,
  sans retour à la ligne) ; modifiable et supprimable ; affiché sous la ligne et dans le PDF du rapport (colonne
  « Motif », section « Remarques du pointage ») ;
- stockage **sur le terminal** en attendant : chiffré (Keystore Android), clé = serveur + officine + BL + ligne,
  effacé après 60 jours, au changement de serveur ou d'officine, et dès que le serveur a répondu 200 à son envoi ; il n'est
  donc vu ni par les autres terminaux, ni par le web ;
- « Écarts qui se compensent peut-être » : calcul fait par l'application seule (noms, emplacement, prix, quantités
  vendues / entrées de la demande 81) ; **rien n'est demandé au serveur pour cela**, et rien n'est jamais corrigé
  automatiquement.

**Vérifié dans le code du serveur** (`origin/recette1029`, lecture seule) : aucune route ne garde une explication par
ligne de BL de pointage. La plus proche est **D13, `POST` / `GET v1/reception/anomalies`** (`ReceptionMobileService
.enregistrerAnomalie` / `anomalies`, table `t_reception_anomalie` : `lg_BON_LIVRAISON_ID`, `lg_FAMILLE_ID`,
`code_scanne`, `type` parmi `PRODUIT_NON_PREVU`, `ECART_QUANTITE`, `LOT_PERIME_REFUSE`,
`PRODUIT_DIFFERENT_DATAMATRIX`, `SERIE_DEJA_CONSOMMEE`, `quantite`, `commentaire` 250, `statut`, `lg_USER_ID`,
`created_at`). Elle sert la **réception** et ne convient pas telle quelle : ajout seulement (ni modification, ni
suppression), rattachée au produit et non à la **ligne** du BL (`lg_BON_LIVRAISON_DETAIL`), pas de produit confondu,
pas de `X-Client-Ref` (un nouvel essai crée un doublon), pas de refus sur BL clos, aucun écran web ne l'affiche
(`receptionmobile/` ne contient que `PeremptionsCourtes.js`). Le commentaire de ligne d'inventaire (demande 85,
`str_COMMENTAIRE`) concerne l'inventaire, pas le BL. **Proposition : s'appuyer sur D13** — même table
`t_reception_anomalie` avec un type `ECART_POINTAGE`, et trois colonnes nouvelles (`lg_BON_LIVRAISON_DETAIL_ID`,
`motif`, `detail_confondu_id`) + `updated_at`, une seule ligne active par (BL, ligne) — ou une table dédiée si le
serveur le préfère ; dans les deux cas, des routes propres au pointage ci-dessous, D13 restant inchangée.

#### 89.1 — Données

Par ligne de BL (`lg_BON_LIVRAISON_DETAIL`), **au plus une** explication :

| Champ | Contenu |
|---|---|
| `detailId` | ligne du BL (obligatoire) |
| `motif` | `CONFUSION` \| `ERREUR_VENTE` \| `ERREUR_LIVRAISON` \| `CASSE_PERIME` \| `AUTRE` (liste fermée ; autre valeur : 400) |
| `detailConfonduId` | autre ligne **du même BL**, seulement avec `CONFUSION` (facultatif ; ignoré pour les autres motifs ; ligne d'un autre BL : 400) |
| `commentaire` | texte, **200 caractères au plus** (au-delà : 400, rien d'enregistré ; vide permis) ; caractères de contrôle et retours à la ligne refusés ou remplacés par une espace ; émojis : même traitement que la demande 85 |
| `auteur` | utilisateur de la **session** (prénom nom), jamais lu dans le corps |
| `le` | date et heure du serveur (ISO 8601) de la dernière écriture |

#### 89.2 — Routes proposées

```
GET    v1/reception/{blId}/explications
       → 200 {success:true, data:[{detailId, motif, detailConfonduId|null, commentaire, auteur, le}]}
PUT    v1/reception/{blId}/explications/{detailId}     en-tête X-Client-Ref
       corps {motif, detailConfonduId?, commentaire, appareil}
       → 200 {success:true, data:{detailId, motif, detailConfonduId, commentaire, auteur, le}}  (crée ou remplace)
DELETE v1/reception/{blId}/explications/{detailId}?appareil=…     en-tête X-Client-Ref, SANS corps
       → 200 {success:true}  (aucune explication : 200 aussi)
```

- **Identifiant du terminal** (Prestige Mobile 5.20.0) : `appareil` dans le corps du `PUT`, en paramètre d'URL
  `?appareil=…` du `DELETE` (toujours sans corps : Payara refuse un `DELETE` avec corps, 400) ; même identifiant que la
  présence du pointage BL (5.17.0, empreinte de l'appareil) ; envoyé aussi par les renvois en attente.
- **Idempotence** : `X-Client-Ref` (même service que `retour-manquants`, `MobileClientRefService.uneFois`) : même clé =
  même réponse, rien n'est rejoué. L'application garde la clé d'une écriture faite hors ligne et la renvoie telle
  quelle au nouvel essai. Chaque modification ou suppression part avec une clé neuve.
- **Refus** (JSON `{success:false, code, msg}`, `msg` affiché tel quel) : 401 session ; 403 `{interdit:true}` droit
  manquant ; 400 motif / commentaire / ligne confondue invalides ; 404 JSON « Ce BL n'existe pas. » ou ligne inconnue ;
  **409 `BL_OCCUPE`** (mêmes champs qu'à la demande 88 : `utilisateurId`, `utilisateur`, `appareil`, `nomAppareil?`,
  `depuis`) quand le BL est tenu par un autre terminal. L'application distingue ce 404 JSON d'un 404 de route (serveur
  sans la demande).
- **Droits** : les mêmes que le pointage — écrire et effacer avec `P_BL_MODIFIER_POINTAGE` (comme
  `POST v1/commande/bon/items/checked-quantities`) ; lire avec la session (tout compte qui ouvre le pointage).
- 409 `BL_OCCUPE` (même règle qu'à l'écriture des quantités, 88.4) : l'application affiche « BL ouvert sur un autre
  terminal », n'efface RIEN et garde en attente une explication enregistrée hors ligne. Un 409 sans code reconnu est
  un refus sans effacement.

#### 89.3 — Réponses aux questions de la session serveur

- **Qui écrit, qui relit** : l'écrit l'utilisateur qui pointe le BL sur le mobile (droit `P_BL_MODIFIER_POINTAGE`),
  enregistré comme auteur par la session ; la relisent le pharmacien et les responsables sur le web et dans le rapport,
  et tout terminal qui rouvre le BL (lecture avec la session).
- **À quel moment** : pendant le pointage, après la saisie de la quantité, sur une ligne en écart ; modifiable ou
  effaçable, y compris après l'entrée en stock ; relue à chaque ouverture du BL et juste avant l'édition du rapport.
- **Après l'entrée en stock** : **modifiable et effaçable après entrée en stock (décision serveur du 22/12)** ; aucun
  indicateur de clôture du pointage n'est ajouté à `GET v1/commande/list-bons`. L'application efface sa copie locale
  dès que le serveur a répondu 200.
- **Longueur du commentaire** : **200 caractères au plus** (même limite que l'application, vérifiée des deux côtés).
- **Où côté web** : dans l'écran web du pointage / contrôle des BL (celui qui montre la quantité pointée par ligne) :
  une colonne « Motif » et, au survol ou dans le détail de la ligne, le produit confondu, le commentaire, l'auteur et
  l'heure ; un filtre « Lignes expliquées » serait utile ; et dans le rapport de pointage du serveur s'il en édite un
  (même présentation que le PDF du mobile : colonne « Motif », section « Remarques du pointage »).

#### 89.4 — Annonce

Capacité dans `GET v1/reception/parametres` : `"explicationsEcarts": true`. **L'application bascule dès qu'elle est
annoncée** (code prêt dans 5.19.0, testé contre un faux serveur qui reproduit 89.1 à 89.3 :
`test/outils/explications_ecarts_fictives.dart`) : lecture et écriture sur le serveur ; hors ligne ou réseau en panne,
enregistrement local en secours puis envoi avec la même `X-Client-Ref` ; les explications gardées sur le terminal
avant la bascule sont envoyées à la première ouverture du BL. Sans la capacité (ou route absente : 404 de route, 405,
501), elle garde le stockage sur le terminal décrit plus haut. Aucune nouvelle version de l'application n'est
nécessaire pour un serveur qui n'a pas encore la demande.

Sécurité : le commentaire n'est jamais journalisé par l'application ; demande au serveur de ne pas l'écrire dans ses
journaux non plus (seulement en base).

### Demande 90 — Réservation d'un BL, un même terminal ne se bloque jamais lui-même

#### Constat
Dans `ReservationBl` (recette, demande 88), un détenteur est le couple « utilisateur + appareil ». Sur un même
terminal partagé, si Paul quitte le pointage d'un BL sans le fermer proprement (application tuée, batterie, changement
de session) et que Marie ouvre ce BL sur le même terminal, Marie est refusée (409 `BL_OCCUPE`) jusqu'à 120 secondes,
et ses quantités sont refusées de la même façon.

L'application ne peut pas libérer la réservation d'un autre utilisateur : elle ne peut qu'afficher le message du serveur.

#### Décision du pharmacien
En officine, les terminaux sont partagés. Une ancienne session d'un autre utilisateur **sur le même terminal** ne doit
pas bloquer (règle déjà appliquée par l'application avec un serveur sans la demande 88). Le blocage reste voulu entre
terminaux différents.

#### Demande
1. **Détenteur = appareil.** Quand l'`appareil` reçu (corps ou `?appareil=`) est le même que celui de la réservation
   vivante, la réservation est accordée ou prolongée, quel que soit l'utilisateur ; elle passe au nouvel utilisateur
   (qui devient l'auteur affiché). Même règle pour l'écriture des quantités pointées et pour les explications d'écart
   (demande 89).
2. **Sans appareil comparable** (ancienne application, empreinte absente) : règle actuelle inchangée.
3. **Message** : inchangé pour un autre terminal.
4. **Traçabilité** : garder dans `t_reception_session` (ou le journal existant) le passage d'un utilisateur à l'autre
   sur le même appareil, sans écrire de nom ni d'empreinte dans les journaux texte.
5. **Capacité** : pas de nouveau nom nécessaire côté application (elle n'a rien à changer) ; signalez-nous toutefois
   la version du serveur qui l'applique, pour la note de version.

#### Vérification proposée
- Paul réserve le BL sur le terminal T, puis Marie l'ouvre sur T dans les 120 s → réservation accordée à Marie, ses
  quantités sont acceptées.
- Paul sur T, Marie sur un terminal U → 409 `BL_OCCUPE` comme aujourd'hui.
- Requête sans `appareil` → comportement actuel.

Priorité : P2 (gêne quotidienne sur terminaux partagés, sans risque de données).

---

## 5. Récapitulatif des nouvelles demandes

| N° | Demande | Application(s) | Priorité |
|---|---|---|---|
| 43 | Empreintes partagées entre terminaux de pointage | Mobile | P2 |
| 44 | Performance de `GET /info` | Mobile, Pharmacien | P2 |
| 45 | Pointage BL : grossiste par pièce, `parGrossiste` d'un groupe | Pharmacien | P2 |
| 46 | Création d'inventaire limitée à des produits, atomique | Inventaire | P1 |
| 47 | Rayons limités aux lignes retenues | Inventaire | P2 |
| 48 | `lignes/retenue` : droit, 409, 401 | Inventaire | P1 (sécurité) |
| 49 | Versement : GTIN-14 et EAN-13 `34009…` | Inventaire | P3 |
| 50 | Auteur des saisies en lecture (rappel 27) | Inventaire | P2 |
| 51 | Pointer avec la session de l'application (`GET v1/rh/moi`, `POST v1/rh/moi/pointages`, sans `P_SM_RH`) | Mobile | P2 |
| 52 | Droit distinct `P_RH_POINTER` (terminal : lecture des employés + pointage) | Mobile | P2 |
| 53 | Journal des connexions : `X-Poste` (`ContexteRequete.poste()`) au lieu du nom réseau | Mobile, PrestigePOS | P3 (facultatif) |
| 54 | Clôture mobile money par la notification du fournisseur : garder le poste de la vente | Mobile, PrestigePOS | P3 (facultatif) |
| 55 | Péremptions courtes : `peutChangerStatut` dans la réponse de la liste | Pharmacien | P3 (facultatif) |
| 56 | Nom de l'appareil gardé par le serveur (`GET`/`PUT v1/appareil/nom`, empreinte SHA-256) | Mobile, PrestigePOS | P2 |
| 57 | Borne de pointage sans compte : appareil enrôlé (`POST v1/rh/bornes`, `v1/borne-pointage/*` signés HMAC, retrait depuis le web) | Prestige Pointage, Mobile | P2 |
| 58 | Fiche client : modifier ou effacer la date de naissance (`POST v1/ordonnance-client/client/{id}/identite` avec `remplacer`, capacité `naissanceModifiable`) | Mobile | P2 |
| 59 | Réception BL : clôture « entrer le reçu » (`validerbl?mode=RECU`, réponse `ecarts`, capacité `clotureRecu`), écart au rapport, retour des manquants sans sortie de stock (option a retenue) | Mobile | P1 |
| 60 | Réserve : privilège `P_RESERVE_SUGGESTION` (lecture et ouverture des suggestions, web et mobile), capacité `voirSuggestions` dans `GET v1/reserve/droits` | Mobile | P2 |
| 61 | Suites 59/60 : fusion des branches et migrations, tolérance sans `V7.2.70`, 401 avant 403, retour des manquants abandonné, forme de `deja:true` | Mobile | P1 / P2 |
| 62 | Client rapide : numéro cherchable (`strTELEPHONE` rempli à la création, ou recherche dans `strADRESSE`), type 6 par défaut ; borne : droit dédié pour clôturer une vente payée par mobile money, prévente payée signalée au poste, `clientId` de la clôture automatique | Mobile, PrestigePOS | P1 / P2 |
| 63 | Ticket : route `GET v1/vente/ticket/{type}/{id}/image` absente de toutes les branches (à créer, date de déploiement) ; remise : droit `P_REMISE_VENTE` dans `vente/remise` et `GET v1/user/droits`, retrait d'une remise quand la fiche du client en a une, refus d'un `remiseId` inconnu, net renvoyé | Mobile, PrestigePOS | P1 / P2 |
| 64 | Prévente payée par mobile money dont le net a baissé sous le montant payé : refus explicite ou avoir | Mobile, PrestigePOS | P2 |
| 65 | Image du ticket : ne pas appliquer le contrôle « imprimante absente » de `plan/support-1811` en mode aperçu / image | Mobile, PrestigePOS | P1 |
| 66 | Taux des organismes plafonnés à 100 % au total (`CreditLigne.tauxAffiches`) aussi sur le ticket de prévente (`TicketPrevente.lignes`) et le ticket client combiné (`TicketCombine`), images comprises : 80 % + 30 % → 80 % + 20 % | Mobile, PrestigePOS | P2 |
| 69 | Réédition des ventes de chaque terminal : NON ÉMISE (`GET v1/ventestats` avec `poste`, et la route image, suffisent) | Mobile, PrestigePOS | — |
| 70 | Image du ticket en 58 mm : textes normaux d'au moins 2 points d'imprimante (9 points minimum, ou trait doublé d'un point, ou police non « Narrow ») dans `RenduTicket.imageImprimante` ; noir pur, code-barres et QR inchangés | Mobile, PrestigePOS | P2 |
| 73 | Refus 423 (heure du serveur fausse) : champ `msgAppli` sans « Mettre à jour » (propre au web), `msg` inchangé | Mobile, PrestigePOS, Prestige Pointage, Inventaire, Pharmacien | P3 |
| 74 | Réserve : `str_CODE_GEO_ARTICLE_RESERVE` (emplacement réserve, V6.9.78) dans `GET v1/reserve/articles` et les lignes des suggestions (`ouvrir`, `{id}`, `traiter`, `reessayer`, `compte-rendu`), plus `lg_ZONE_GEO_ID` sur ces lignes ; aucune nouvelle route (contrôle des suggestions : routes existantes) | Mobile, PrestigePOS | P2 |
| 75 | Contrôle des BL centralisé : paramètre `KEY_BL_COMPARAISON_STOCK` (0 Théorique / 1 Machine) servi dans `GET v1/reception/parametres` (`comparaisonStockBl`, `controleBlCentralise`) ; privilèges `P_BL_MODIFIER_CONTROLE_LIVRAISON` et `P_BL_MODIFIER_POINTAGE` (donnés à tous les profils concernés par la migration, vérifiés sur les deux routes `checked-quantities`, listés par `GET v1/user/droits`) | Mobile, PrestigePOS | P2 |
| 75 B | Inventaire : privilèges `P_INVENTAIRE_VOIR_STOCK_THEORIQUE` et `P_INVENTAIRE_VOIR_DEJA_COMPTE` (donnés par la migration aux profils actuels, données masquées par le serveur sans eux), paramètre `KEY_INVENTAIRE_CUMUL_QUANTITE`, champs `voirStockTheorique` / `voirDejaCompte` / `cumulQuantite` ajoutés à `droits` de `POST v1/user/auth` ; création : `P_CREER_INVENTAIRE` existant | Inventaire | P2 |
| 76 | Pointage du téléphone de l'employé : champ `date` (`yyyy-MM-dd`) sur chaque pointage de `GET v1/rh/moi/pointages` (et `v1/mobile/pointages`) | Prestige Pointage, Mobile | P3 (facultatif) |
| 77 | `GET v1/rh/moi/badge` : contenu du badge de l'employé connecté, identique au web (QR `PRESTIGE-BADGE|1|…` ou code-barres du numéro), sans nouveau secret, jamais tracé ; option : code temporaire à usage unique | Prestige Pointage | P2 |
| 78 | Pointage du téléphone : `motif` facultatif (« Sortie momentanée ») gardé dans `t_pointage.motif` par `POST v1/rh/moi/pointages` et rendu par `GET v1/rh/moi/pointages` ; sens et calcul des heures inchangés | Prestige Pointage | P3 (facultatif) |
| 79 | Badge du téléphone (`GET v1/rh/moi/badge`) : `format` = format de la DERNIÈRE impression sur le web (nouvelle colonne `t_rh_badge.code_impression`), QR par défaut pour un badge jamais imprimé (premier secret tiré comme à la 1re impression QR) ; champ `imprime` ; aujourd'hui le format est deviné d'après la présence du secret | Prestige Pointage | P2 |
| 80 | Synchronisations des terminaux (réponses de l'équipe mobile : liste réelle de la file, officine et heure de saisie gardées depuis Mobile 5.9.0) : 80.1 champ `autreOfficine` dans `POST v1/app-vente/synchronisation/etat` (`memeOfficine` toujours vrai avec l'`X-Officine` demandé par la note) ; 80.2 types `PEREMPTION` / `PERIME` / `EMPLACEMENT` (facultatif) ; à confirmer : une ligne de journal par écriture, âge maximal appliqué aux pointages | Mobile | P2 / P3 |
| 81 | Pointage BL et contrôle réserve : quantités vendue et entrée par ligne depuis la référence du stock comparé (`GET v1/commande/bon/{blId}/mouvements?reference=THEORIQUE\|MACHINE`, capacité `mouvementsPointageBl` ; `GET v1/suggestion-reserve/{id}/mouvements?depuis=`, `mouvements` + `dt_LECTURE` dans l'entête du pointage) ; « Total vente » dessiné sur le ticket de prévente assurance / carnet (`ConversionTicket.prevente`), capacité `ticketPreventeTotal` | Mobile | P2 |
| 84 | Mise à jour de l'emplacement (`POST v1/fichearticle/produit/update-lite-info`) : 84.1 privilège vérifié (403, nouveau `P_MAJ_EMPLACEMENT` recommandé, donné par migration aux profils actuels, listé dans `GET v1/user/droits`) ; 84.2 produit inconnu → 404 au lieu de 500 ; 84.3 `rayonId` inconnu (dont `ALL` de `common/rayons`) → 400 sans écriture au lieu de vider l'emplacement | Mobile, PrestigePOS | P2 / P3 |
| 86 | Recherche « contient » (retour du pharmacien du 18/12) : 86.1 `GET v1/vente/search` avec `%` dans `query` : chaque mot dans n'importe quel ordre (`AND` de `OR LIKE '%mot%'`), même paramètre ; 86.2 `GET v1/client/all` avec `mode=contient` : idem (prénom avant ou après le nom, numéro sans séparateurs) ; accents et casse ignorés à confirmer ; 86.3 sécurité : motif de recherche passé en paramètre lié dans `OrderServiceImpl.fetchListBonsDetails` / `getListBonsDetailsCount` (`commande/bon/items`) et `buildQuery` (`commande/list`, `list/passees`) au lieu d'être collé dans la requête | Mobile, PrestigePOS | P3 ; P2 (86.3) |
| 87 | Messagerie entre collègues sur le mobile (précisions au cahier du 21/12, lot S1) : 87.1 champ `extrait` (80 points de code du dernier message) dans `GET v1/messages-internes/conversations` (question 7 validée, absent du § 6.2) ; 87.2 champ `destinataires` (membres actifs sans l'utilisateur de la session) dans `GET v1/messages-internes/destinataires` pour un groupe | Mobile, PrestigePOS | P3 |
| 88 | Pointage BL : ouverture exclusive d'un BL (demande du pharmacien du 21/12) : 88.1 réservation atomique à l'ouverture et au signal (409 `BL_OCCUPE` avec utilisateur, appareil, `depuis`) ; 88.2 libération `DELETE v1/reception/{blId}/presence` ; 88.3 expiration gardée à 120 s ; 88.4 409 à l'écriture des quantités si un autre terminal tient le BL (recommandé) ; 88.5 « reprendre » réservé à un droit (facultatif) ; 88.6 capacité `reservationBl` dans `GET v1/reception/parametres` (l'application bascule dessus) | Mobile, PrestigePOS | P2 |
| 89 | Pointage BL : explication des écarts gardée sur le serveur (demande du pharmacien du 22/12) : `GET v1/reception/{blId}/explications`, `PUT` / `DELETE …/explications/{detailId}` avec `X-Client-Ref` ; une explication par ligne (`motif` fermé `CONFUSION` / `ERREUR_VENTE` / `ERREUR_LIVRAISON` / `CASSE_PERIME` / `AUTRE`, `detailConfonduId` facultatif, `commentaire` ≤ 200, auteur de la session, date du serveur) ; droits du pointage (`P_BL_MODIFIER_POINTAGE`) ; modifiable et effaçable après entrée en stock (décision serveur du 22/12) ; 409 `BL_OCCUPE` ; `appareil` (corps du `PUT`, paramètre du `DELETE`) ; capacité `explicationsEcarts` dans `GET v1/reception/parametres` ; affichage web (colonne « Motif ») et rapport ; s'appuie sur D13 (`t_reception_anomalie`) ; à étudier après la fusion des demandes 86 à 88 | Mobile, PrestigePOS | P3 |
| 90 | Réservation BL : un même terminal ne se bloque jamais lui-même (décision du pharmacien du 23/12) : détenteur = appareil quand l'`appareil` reçu est celui de la réservation vivante (réservation accordée ou prolongée et passée au nouvel utilisateur, de même pour les quantités pointées et les explications d'écart de la demande 89) ; sans appareil comparable : règle actuelle ; message inchangé pour un autre terminal ; passage d'un utilisateur à l'autre tracé sans nom ni empreinte dans les journaux texte ; aucune capacité nouvelle (l'application n'a rien à changer), version du serveur à signaler | Mobile, PrestigePOS | P2 |

Plus les décisions du § 1, qui débloquent : 12 (deux points), 17 D7, 24, 32, 38, 39, 36 D18.
