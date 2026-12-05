# Prestige Mobile V3 5.9.0+62 : synchronisations des terminaux (opérations saisies hors ligne et changement d'officine)

Même application (`com.dici.prestigemobile.v3`, « Prestige Mobile V3 »), même icône que la 5.8.1+61. Aucune nouvelle
permission, aucune bibliothèque ajoutée. Prestige Pointage reste en 1.5.2+12 (sa seule attente, un pointage de
l'employé gardé 30 minutes au plus, n'est pas concernée : voir § 5).

Source : transmission du serveur du 05/12/2026, branche `PRES-/synchros-terminaux-4a2cfa`
(`docs/notices/SYNCHRONISATIONS_TERMINAUX_EQUIPE_MOBILE.md`), protocole `synchronisationVersion` 1, vérifié dans le
code du serveur (`MobileCapacitesRessource`, `SynchronisationTerminalFilter`, `SynchroTerminalRegles`,
`MobileSynchronisationRessource`). Réponse de l'équipe mobile : demande 80 de
`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`.

## 1. Le risque

Un téléphone saisit hors ligne à l'officine A, se déplace à l'officine B et s'y connecte. En vidant sa file, il
enregistrait à B des ventes et des opérations de stock saisies à A (chaque officine a son serveur : la clé
`X-Client-Ref` ne protège pas, B ne l'a jamais vue).

## 2. Ce que fait la 5.9.0 (seulement si le serveur annonce `synchronisation: true`)

Code : `lib/horsligne/synchro_officine.dart` (règles, intercepteur, annonce), branché sur les trois files de
l'application : ventes hors ligne (`ventes_sync.dart`), opérations de stock (`stock/stock_queue.dart`), pointages
RH par badge (`rh/pointage_rh.dart`).

- **Identité de l'officine** lue à chaque lecture de `GET v1/app-vente/capacites` (`officine {id, nom}`), gardée sur
  l'appareil avec l'adresse du serveur (un redémarrage hors ligne la retrouve ; une autre adresse sans lecture des
  capacités : aucune officine, jamais devinée).
- **Mise en file** : chaque opération garde l'officine connue à ce moment et son heure de saisie (vente : création ;
  opération de stock : création de l'opération ; pointage : heure de lecture du badge). Une opération de stock n'est
  jamais complétée par une saisie faite dans une autre officine.
- **Envoi depuis la file** : chaque ÉCRITURE de l'opération porte `X-Officine`, `X-Saisie-Le` (ISO UTC,
  `2026-12-05T08:15:30Z`), `X-Officine-Nom` (encodé URL), `X-Appareil` (empreinte de `v1/appareil/nom`, si connue) ;
  `X-Poste` et `X-Client-Ref` comme avant (`add-lot` et `retourfournisseur/add-item` le portaient déjà depuis la
  4.3.0). Ni les lectures, ni les opérations faites en ligne n'ont ces en-têtes.
- **Opération d'une autre officine** (identifiant connu différent) : gardée, jamais envoyée à ce serveur, sans bloquer
  les suivantes ; « n vente(s) saisie(s) à « Pharmacie … » : gardée(s), envoyée(s) à la connexion à cette officine »
  dans « Ventes hors ligne » (même mention pour le stock). Connexion à la bonne officine : de nouveau proposée à
  l'envoi (confirmation, comme au retour du serveur).
- **409 `AUTRE_OFFICINE`** : gardée en attente avec le `msgAppli` du serveur, plus renvoyée à ce serveur, jamais une
  anomalie ; la suivante part.
- **409 `TROP_ANCIENNE`** : sortie de la file, statut « Non enregistrée — à reprendre à la main », et liste
  « Non enregistrées » (lien dans « Ventes hors ligne » et « Opérations hors ligne (stock) ») : type, référence (HL-…,
  BL…, pointage), heure de saisie, officine, motif du serveur ; « Reprise à la main » la retire de la liste (vente
  « traitée », opération « ressaisie », pointage traité). Jamais de nom de client dans cette liste.
- **423 `horlogeBloquee`** : inchangé (gardée, renvoyée après le déblocage).
- **À chaque connexion** (après la mise à jour de la copie locale, dont la lecture des capacités sert aussi ici : aucune
  lecture en double ; capacités relues seulement si personne ne les a lues depuis 10 min) et au retour du serveur (si
  l'officine est déjà connue, sans lecture de plus) : `POST v1/app-vente/synchronisation/etat`
  `{enAttente, plusAncienne, parType}` avec `X-Officine` (officine connectée), `X-Appareil` et `X-Poste` ; `0` aussi
  quand la file est vide ; types `VENTE`, `RECEPTION_BL`, `RETOUR_FRS`, `POINTAGE`, `AUTRE` ; 400 / 404 ignorés ;
  `memeOfficine: false` signalé discrètement.
- Journal du terminal : la catégorie seulement (« gardée : saisie dans une autre officine (HTTP 409 AUTRE_OFFICINE) »),
  jamais le message du serveur, l'identifiant de l'officine ou l'empreinte.

## 3. Serveur sans les synchronisations

Capacités sans `synchronisation` (ou `false`, ou version 0, ou route absente) : **aucun changement** de comportement
ni d'en-tête. Opérations mises en file par une version précédente (sans officine) : envoyées comme avant, sans
`X-Officine` ni `X-Saisie-Le`.

## 4. Files de l'application (réponse aux questions du serveur)

| File | Écritures envoyées depuis la file |
|---|---|
| Ventes hors ligne (H2) | `POST v1/vente/add/vno` (création, `X-Client-Ref` HL2-…), `POST v1/vente/add/item`, `POST v1/vente/net/vno`, `POST v1/vente/cloturer/vno` ou `PUT v1/vente/terminerprevente/{id}` ; assurance / carnet : `POST v1/vente/add/assurance`, `POST v1/vente/net/assurance` puis `terminerprevente` |
| Opérations de stock (H3) | `POST v1/commande/add-lot` (+ `POST v1/commande/bon/items/checked-quantities`), `POST v1/commande/bon/items/checked-quantities`, `POST v1/commande/item/checked-quantities`, `POST v1/fichearticle/add-lot`, `POST v1/gestionperime/add`, `POST v1/retourfournisseur/new` puis `POST v1/retourfournisseur/add-item`, `POST v1/fichearticle/produit/update-lite-info` |
| Pointages RH par badge | `POST v1/rh/pointages` (identifiant du pointage dans le corps) |

Détail, autres reprises (centre de support, empreintes partagées, apprentissages des ordonnances) et réponses : demande
80.

## 5. Prestige Pointage (inchangée)

Le téléphone de l'employé garde au plus UN pointage (`POST v1/rh/moi/pointages`, `X-Client-Ref`), renvoyé
automatiquement pendant 30 minutes puis abandonné ; le serveur le date à la réception. Il ne lit pas les capacités
de l'application de vente : aucun changement, version 1.5.2+12.

## Tests

Nouveaux : `synchro_terminaux_590` (unitaires : capacités, adresse, en-têtes par l'intercepteur, ancien serveur,
élément sans officine, refus 409, corps de l'annonce, file du stock), `synchro_terminaux_590_integration` (vrais
clients HTTP contre le faux serveur qui joue le filtre du serveur : même officine, autre officine, 409
`AUTRE_OFFICINE` sans blocage, `TROP_ANCIENNE` vente et pointage, ancien serveur, annonce à la connexion),
`synchro_terminaux_590_ecrans` (écrans et ergonomie 360 × 640, texte × 1 et × 1,3), `garde_590` (non-régression).
Adaptés : gardes de version (`v501_version_gradle`, `v3_identite`, `garde_580`, `garde_581`, gardes de Prestige
Pointage, `ios_mobile_testflight_garde` : la demande TestFlight de Prestige Mobile n'est pas modifiée).
