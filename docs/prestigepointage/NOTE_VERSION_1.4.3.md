# Prestige Pointage 1.4.3+9 — empreintes de l'ancienne borne effacées

Décision du pharmacien : « oui efface les empreintes de l'ancienne borne ». Seule la saveur `pointage` change (même
identifiant, nom, icône, aucune permission de plus). **Prestige Mobile V3 reste en 5.7.1+59** (aucun code partagé
modifié), PrestigePOS inchangé.

## Ce qui est effacé, et quand

Sur un appareil qui était une borne (identité enrôlée **ou** usage « borne »), **au premier lancement de 1.4.3,
avant toute lecture ou envoi de la file** (`lib/prestigepointage/ancienne_borne.dart`, `nettoyer`) :

| Donnée (de Prestige Pointage seulement) | Où | Pourquoi elle ne sert plus |
|---|---|---|
| Modèles d'empreinte des employés enregistrés par la borne | stockage sécurisé, clé `prestige_rh_empreintes_v1` | plus d'identification par empreinte dans l'application |
| État du partage des empreintes avec le serveur (horodatage, dernier état) | préférences, `rh_empreintes_partage_v1` | cache de la synchronisation des modèles |
| Copie des employés de la borne (id, matricule, nom, prénoms, badge, statut) | SQLite, table `rh_employes` | l'employé se connecte avec son compte ; plus de lecture de badge |

La file des pointages en attente **n'a pas besoin** de ces données : chaque pointage envoyé ne porte que
`id`, `employeId`, `jour`, `heure`, `sens`, `motif` (et le contrôle photo éventuel), déjà gardés dans la file.
L'effacement n'attend donc pas l'envoi de la file ; la file, l'identité de la borne (pour signer l'envoi), les
photos de contrôle et l'historique restent jusqu'à l'envoi, comme en 1.4.2.

Prestige Mobile n'est pas concerné : c'est une autre application, avec son propre stockage, que Prestige Pointage ne
peut pas lire.

## Sûreté

- Idempotent : rien à effacer → aucune erreur. Installation neuve → rien n'est effacé ni écrit.
- Échec (stockage indisponible…) : une marque `prestigepointage_nettoyage_borne_v1` reste posée et le nettoyage est
  refait au lancement suivant, même si l'appareil est entre-temps revenu à l'usage « employe ». Chaque étape est
  bornée à 5 s : l'employé n'est jamais bloqué.
- Rien n'est journalisé : ni modèle, ni nom d'employé, ni badge.

## Tests

- Nouveaux : `prestigepointage/pointage_143_empreintes_e2e` (ancienne borne avec modèles FICTIFS, état du partage
  et copie des employés → effacés au premier lancement, file intacte puis envoyée au retour du serveur, journaux
  propres ; usage « borne » sans identité ; installation neuve : rien), `pointage_143_garde` (clés identiques à
  `lib/rh`, effacement avant la file, marque retirée seulement après réussite, délai borné) ; dans
  `prestigepointage/prestigepointage_test` : effacement avant l'envoi et idempotence, installation neuve, échec puis
  réessai au lancement suivant.
- Adaptés : gardes de version (`prestigepointage_garde`, `pointage_140_garde`, `pointage_141_garde`,
  `pointage_142_garde`) ; outil `prestigepointage/outils/pointage_e2e.dart` (stockage sécurisé et copie des
  employés d'une ancienne borne).
