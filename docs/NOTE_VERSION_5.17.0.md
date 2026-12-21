# Prestige Mobile V3 5.17.0+71 : Pointage BL ouvert sur un seul terminal à la fois

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.16.0+70. Aucune nouvelle
permission, aucune bibliothèque ajoutée. Prestige Pointage reste en 1.5.3+13 : elle ne contient pas le Pointage BL
(aucun écran du contrôle des BL dans ses imports).

Demande du pharmacien : « Pointage BL : ne pas permettre d'ouvrir un même BL sur deux terminaux différents. »

Serveur relu en lecture seule (rien n'est demandé de nouveau pour cette version) : `ReceptionMobileRessource` /
`ReceptionMobileService` (D16), table `t_reception_session` (clé BL + utilisateur + appareil) :
`POST v1/reception/{blId}/presence` `{appareil, detailId?, numLot?}` (signal ; `depuis` repart à zéro après plus de
120 s sans signal ; 404 « Ce BL n'existe pas. ») et `GET v1/reception/{blId}/presence` (terminaux dont le signal a
moins de 120 s). Pas de route de libération. La réponse `{verrou, verrouPar?, msg?}` du POST parle du verrou d'une
ligne + lot : elle n'est pas utilisée ici.

## Comportement

- **Ouverture d'un BL à pointer** (écran de détail du Pointage BL) : signal puis lecture des terminaux présents. Si
  un **autre appareil** a ouvert le BL avant (son `depuis` est antérieur au mien ; le même utilisateur sur un autre
  terminal compte ; égalité départagée par `utilisateurId` + `appareil`, le même verdict des deux côtés),
  l'ouverture est **refusée** : « Ce BL est déjà ouvert par X sur l'appareil Y depuis HH:MM. », boutons
  **Réessayer** et **Retour**, aucune case de quantité, un scan n'ouvre pas la fenêtre de saisie. Le nom de
  l'appareil vient de `GET v1/appareil/nom` (nom enregistré par l'appareil, demande 56) ; sinon l'identifiant du
  journal `T-XXXXXX`, sinon « terminal … » et les 6 derniers caractères (l'empreinte n'est jamais affichée entière).
  Pendant la vérification (quelques dixièmes de seconde, 8 s au plus), « Vérification des autres terminaux… » et
  les cases ne sont pas encore saisissables. Une ancienne session du **même** appareil (autre utilisateur, avant une
  déconnexion) ne compte pas : un appareil n'a qu'une session à la fois.
- **BL ouvert** : signal (avec la ligne en cours, `detailId`) **toutes les 20 s** au premier plan, suspendu quand
  l'application passe en arrière-plan, revérifié dès le retour. Si un autre terminal plus ancien apparaît (signal de
  ce terminal perdu plus de 120 s : arrière-plan, Wi-Fi coupé — cas de course), une fenêtre prévient (« BL ouvert
  sur un autre terminal ») et le BL passe en **lecture seule** sur ce terminal (bandeau avec « Réessayer ») : les
  quantités déjà enregistrées restent, la quantité en cours de saisie est enregistrée à la perte du focus, plus
  aucune saisie ensuite.
- **Vérification impossible** — mode hors ligne (aucune requête), serveur sans ces routes (404 de route : plus
  redemandé pour ce BL), BL inconnu du serveur, erreur réseau ou 5xx (nouvel essai au signal suivant) : le pointage
  n'est **pas bloqué** (comme en 5.16.0), avis discret « Vérification des autres terminaux impossible ». Session
  expirée (401) : traitement de session existant (reconnexion silencieuse et requête rejouée, sinon écran de
  connexion), plus de signal.
- **Consultation seule** (toutes les lignes pointées et « Modifier Pointage BL » non permis), rapport et PDF : aucune
  vérification, aucun blocage. Le rapport ouvert depuis le BL garde la présence (le BL reste ouvert dessous).
- **Libération** : pas de route côté serveur ; un terminal qui quitte le BL disparaît 120 s après son dernier signal
  (le collègue qui veut le reprendre aussitôt voit le refus pendant ce délai, puis « Réessayer » ouvre le BL).

## Identifiant de l'appareil

`appareil` = **empreinte de l'appareil** (64 hexadécimaux, SHA-256 d'ANDROID_ID + nom du paquet, calculée par le code
natif ; la même que `X-Appareil` de la messagerie et de la synchro des terminaux, et que `v1/appareil/nom`), à défaut
l'identifiant du journal du terminal (`T-XXXXXX`, tiré une fois et gardé sur l'appareil). Aucune donnée personnelle.
Ni l'identifiant ni les noms d'utilisateurs ne sont journalisés (journal HTTP de débogage : méthode et chemin sans
valeurs ; aucun `debugPrint` dans `lib/reception/presence_bl.dart`).

## Limites restantes (demande 88)

Exclusion « côté application » sans atomicité ni libération : deux terminaux qui perdent leur signal peuvent saisir
avant que le second soit mis en lecture seule ; 120 s d'attente après la sortie d'un collègue ; un terminal ancien
(avant 5.17.0), le web ou une synchronisation hors ligne écrivent sans contrôle ; personne ne peut reprendre un BL
gardé par un terminal oublié. **Demande 88** au serveur (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`) :
réservation atomique à l'ouverture (409 avec qui / appareil / depuis), libération `DELETE v1/reception/{blId}/presence`,
expiration gardée à 120 s, 409 à l'écriture des quantités (recommandé), « reprendre » réservé à un droit (facultatif),
capacité `reservationBl` dans `GET v1/reception/parametres` : l'application basculera dessus quand le serveur
l'annoncera.

## Fichiers

- `lib/reception/presence_bl.dart` (nouveau) : règle de l'occupant, client HTTP de la session, garde du BL ouvert.
- `lib/screens/bl_control/bl_detail_screen.dart` : refus, bandeaux, lecture seule, cycle de vie, ligne en cours.
- `lib/main.dart` : `activerPresencePointageBl()` (Prestige Mobile ; non branchée : écran d'avant, sans requête).

## Tests

`test/presence_bl_5170_test.dart` (unitaires : règle, départage, message, garde, minuteries),
`test/presence_bl_5170_ecrans_test.dart` (écran : refus, Réessayer, Retour, signal, arrière-plan, course, hors ligne,
routes absentes, consultation seule ; Sunmi V2s 360 × 640, texte × 1 et × 1,3),
`test/presence_bl_5170_integration_test.dart` (vrai client HTTP contre le faux serveur : corps, 404 BL ≠ 404 de route,
401, nom de l'appareil, rien dans le journal), `test/garde_5170_test.dart` (garde-fous). Faux serveur
`test/outils/presence_bl_fictive.dart` (imitation de `t_reception_session`). Données fictives uniquement.

**Demande 88** au serveur : ouverture exclusive d'un BL en pointage.
