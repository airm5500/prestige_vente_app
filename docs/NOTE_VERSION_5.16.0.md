# Prestige Mobile V3 5.16.0+70 : messagerie entre collègues (lot M1, mode compatible)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.15.1+69. Aucune nouvelle
permission, **aucune bibliothèque ajoutée** (le stockage chiffré utilise `flutter_secure_storage`, déjà présent pour le
mot de passe). Prestige Pointage reste en 1.5.3+13 et ne contient pas la messagerie.

Source : cahier des charges `docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md` (copié dans le dépôt). Le pharmacien a
validé toutes les recommandations du § 12 : alerte application fermée par relève en arrière-plan d'abord (**pas dans ce
lot**), pas de WhatsApp, pas de tâches, pas de gestion des groupes sur le mobile, pas de droit propre au mobile,
notification sans texte, extrait dans l'application, « Lu » seulement pour un message à une personne, 30 jours sur
l'appareil, heure du serveur.

Serveur relu en lecture seule : branche `integration/recette-2026-10-29` (fusion `14295e191`),
`MessagesInternesRessource.java`, `MessageInterneService.java`, `MessagesInternes.java`. Chaque forme de réponse du
§ 2.2 a été vérifiée contre le code (session absente = 200 `deconnecte:true`, refus `success:false, message`,
`interdit:true`, nom des groupes « Groupe … » dans `destinataires`, nom brut dans `fil`, dates à la seconde sans
fuseau, 500 derniers messages, `lus` limité aux `ids`).

## Écrans et parcours

- **Entrée « Messages »** avec pastille des non-lus dans l'en-tête de l'accueil (nouvelle interface : présentations A,
  B, C et Metro ; ancienne interface : barre du haut) et dans l'écran de **vente** (comptant / prévente). Elle s'ouvre
  **par-dessus** l'écran courant : la vente en cours et son panier restent dessous, on y revient par « Retour ».
- **E1 Conversations** : une ligne par collègue (nom, extrait si le serveur l'envoie, sinon le nombre de messages,
  heure du dernier échange, pastille), ordre du serveur (plus récent d'abord), recherche sans accents, « Nouveau
  message », « Aucun message ».
- **E2 Fil** : bulles reçues à gauche, envoyées à droite, « Groupe … » sous une bulle venue d'un groupe, heure du
  serveur (« HH:mm » le jour même, sinon « jj/mm HH:mm »), « Lu » sous mes messages lus **à une personne**, jamais
  pour un groupe ; texte affiché tel quel (aucun lien ouvert, aucun HTML) ; un mot très long ou des emojis se replient
  dans la bulle ; saisie fixée en bas, au-dessus du clavier, compteur **n / 1000 en points de code** (un emoji = 1) ;
  refus local (vide, plus de 1 000) et refus du serveur affichés **sous le champ**, le texte reste dans la saisie, sans
  fenêtre. P4 : une réponse part toujours à `u:<id>` de la personne du fil, même si le message reçu venait d'un groupe.
  Les messages reçus sont marqués lus avec `POST lus {avec, ids}` limité aux bulles **réellement affichées** (liste
  paresseuse : un fil de 500 messages n'en marque que la cinquantaine visible).
- **E3 Nouveau message** : recherche (`destinataires`), groupes avec leur nombre de membres, puis collègues ; un groupe
  ouvre une saisie « Message au groupe » (pas de fil de groupe côté serveur) et affiche « Envoyé à n personnes ».
- **E4 États d'envoi** (dans le fil) : « Envoi… », puis le message du serveur ; en cas d'échec réseau, « **Non
  envoyé** » avec « Renvoyer » (même clé `X-Client-Ref`), « Modifier » (le texte revient dans la saisie) et
  « Supprimer » qui devient « Confirmer ? ».
- **Bandeau** (P1), application au premier plan : en haut de l'écran, « Awa : nouveau message » (ou « Awa : 2 nouveaux
  messages » ; l'extrait seulement si le serveur le fournit) ; il **ne prend jamais le focus** (la saisie de la
  douchette continue dans le champ de la vente), ne ferme aucun écran et laisse visibles « Encaisser » / « Prévente » ;
  3 bandeaux au plus, puis « + n nouveaux messages » ; durée `duree` du profil (0 = jusqu'à la fermeture) ; un toucher
  ouvre le fil par-dessus l'écran courant.

## Mode compatible (serveur actuel, `profil` sans `version` ≥ 1)

- `a-signaler` n'est **jamais** appelé : sur ce serveur il marque les messages « signalés » et volerait le toast du
  poste web. Non-lus et nouveaux messages viennent de `GET conversations`, toutes les **15 s** au premier plan et au
  retour au premier plan ; pastille = somme des `nonLus` ; un nouveau message = `nonLus` d'une conversation qui
  augmente d'un tour à l'autre (pas d'alerte au premier tour après la connexion).
- Session absente : le 200 `{deconnecte:true}` de ces routes est traité **comme un 401** par l'intercepteur de session
  existant (`lib/api/session_expiree.dart`, routes `/messages-internes/` seulement) : reconnexion silencieuse et
  requête rejouée une fois, sinon retour à l'écran de connexion ; jamais un succès ; l'interrogation s'arrête et
  reprend à la connexion suivante.
- `fil` : 500 derniers, sans pagination.
- **Aucun envoi automatique** (le serveur n'a pas d'anti-doublon) : sans réseau, le message reste « Non envoyé » ;
  `X-Client-Ref` est envoyé quand même (clé fixée à la saisie, gardée au renvoi).
- `profil` en 404 : entrée masquée, rien d'autre n'est appelé, rien ne plante. Une annonce `messagerie` /
  `messagerieVersion` dans `GET v1/app-vente/capacites` est lue si présente (`messagerie:false` : masquée sans lire le
  profil).

## Serveur version ≥ 1 (lot serveur S1, § 6 du cahier)

Détection par `profil.version` (ou `messagerieVersion` des capacités) et bascule, testées contre un faux serveur qui
simule S1 : `a-signaler?canal=mobile` (alerte propre au téléphone avec l'extrait, toast du poste intact, en-tête
`X-Appareil` si l'empreinte est connue), fil par pages de 50 (`limite`, `avant` : « Messages plus anciens » sans saut
de position), message en échec réseau « En attente d'envoi » renvoyé tout seul au tour suivant avec la **même** clé
(un seul message grâce à l'anti-doublon). Points d'extension non codés dans ce lot : `depuis` (pas de copie locale des
fils), `non-lus`, notifications application fermée (lot S2 + M3).

## Où

Prestige Mobile seulement : `activerMessagerie()` est appelé par `lib/main.dart`. Les écrans partagés (accueil,
vente) n'ont qu'un emplacement vide (`lib/widgets/emplacement_messages.dart`) : **Prestige Pointage** et **PrestigePOS**
ne contiennent aucun fichier de `lib/messagerie/` (vérifié par le graphe des imports). Pendant que la **borne** est
ouverte sur un Prestige Mobile, la messagerie est suspendue (ni icône, ni bandeau, ni interrogation).

## Stockage et sécurité

- Gardés sur l'appareil : **seulement** les messages non envoyés et les brouillons, chiffrés (`flutter_secure_storage`),
  dans une entrée rattachée au compte, à l'adresse du serveur et à l'officine (si annoncée). Lue pour un autre compte,
  un autre serveur ou une autre officine : tout est effacé (jamais envoyé ailleurs). Effacés à la déconnexion et au
  changement de compte (P7), et après 30 jours. Les fils sont toujours relus au serveur.
- Le texte d'un message n'est jamais journalisé (journal du terminal, rapports d'erreur, annonce de synchronisation) ;
  l'expéditeur n'est jamais envoyé (le serveur prend celui de la session).

## Demande au serveur

**Demande 87** (`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`) : deux précisions au cahier, qui sert de demande
pour le lot S1 : 87.1 champ `extrait` dans `conversations` (question 7 validée, absent du § 6.2) ; 87.2 champ
`destinataires` (membres actifs sans soi) dans `destinataires` pour un groupe. L'application les affiche déjà s'ils
sont présents.

## Tests

Nouveaux (données fictives, noms inventés) : `messagerie_5160` (unitaires), `messagerie_5160_ecrans`,
`messagerie_5160_integration` (vrai HTTP local), `messagerie_5160_e2e` (application entière), `messagerie_5160_ergonomie`
(360 × 640, 390 × 844, 768 × 1024, portrait et paysage, Sunmi V2s, texte × 1,3, clavier ouvert),
`performance/messagerie_5160_perf` (fil de 500 messages ouvert sous 1 s), `reseau/messagerie_5160_reseau`, `garde_5160`.
Faux serveur : `test/outils/faux_serveur_messagerie.dart` (code serveur du 21/12) ; client en mémoire :
`test/outils/messagerie_memoire.dart`.

Adaptés : gardes de version (« puis 5.16.0+70 »), `v501_version_gradle`, `pointage_employe_150_e2e` (demande fictive du
21 au 24/12/2026 déplacée en 2099 : elle chevauchait la date du jour et faisait échouer le test du 21 au 24/12).
