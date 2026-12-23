# Demande 89 : contrat définitif du serveur (reçu de la session serveur le 23/12)

Code livré dans integration/recette-2026-10-29, commit 1410420ca (23/12), pas encore installé en officine.

## 1. Capacité
`GET v1/reception/parametres` annonce `"explicationsEcartsV2": true` (et PAS `explicationsEcarts`, confirmé par le pharmacien).

## 2. Routes
```
GET    v1/reception/{blId}/explications
       200 {success:true, data:[{detailId, motif, detailConfonduId|null, commentaire, auteur, le}]}

PUT    v1/reception/{blId}/explications/{detailId}              X-Client-Ref
       corps {motif, detailConfonduId?, commentaire?, appareil?}
       200 {success:true, blId, data:{detailId, motif, detailConfonduId|null, commentaire, auteur, le}}

DELETE v1/reception/{blId}/explications/{detailId}?appareil=…   X-Client-Ref, sans corps
       200 {success:true, blId, detailId}     (aucune explication : 200 aussi)
```
- Une explication au plus par ligne ; PUT crée ou remplace.
- Modifiable et effaçable après l'entrée en stock. Ni BL_CLOS ni pointageClos.
- commentaire : "" s'il est vide. auteur (prénom nom) de la session, le (2026-12-22T21:05:09) heure serveur ; ignorés s'ils sont envoyés.
- detailConfonduId : facultatif, avec CONFUSION seulement ; ignoré sinon.

## 3. Commentaire
- 200 caractères au plus, comptés après nettoyage ; au-delà : 400, rien enregistré, rien tronqué.
- Nettoyage : retours à la ligne et caractères de contrôle → espace, espaces répétées réduites, émojis retirés. Seulement des émojis : 400. Afficher le texte rendu par la réponse.
- Jamais journalisé côté serveur.

## 4. Refus — toujours JSON {success:false, code, msg} ; msg affiché tel quel (absent au 401 SESSION)
| HTTP | code | Cas |
|---|---|---|
| 401 | SESSION | session absente |
| 403 | (interdit:true) | droit P_BL_MODIFIER_POINTAGE manquant pour écrire/effacer ; lecture permise |
| 404 | BL_INCONNU, LIGNE_INCONNUE | BL inconnu ; ligne inconnue ou d'un autre BL |
| 400 | MOTIF, LIGNE_CONFONDUE, COMMENTAIRE, JSON, CLIENT_REF | valeur refusée ; clé > 64 caractères |
| 409 | BL_OCCUPE | BL tenu par un autre terminal ; mêmes champs que demande 88 ; rien écrit |
| 409 | CLIENT_REF | clé déjà utilisée pour un autre BL, une autre ligne ou une autre opération |
| 500 | ECHEC ou aucun | rien enregistré ; renvoyer avec la même clé |

N'effacer la copie du terminal que sur un 200.

## 5. X-Client-Ref et appareil
- Même clé, même ligne : première réponse rendue à l'identique, rien rejoué. Un refus ne consomme pas la clé. Clés gardées 90 jours.
- appareil : même identifiant que la réservation. S'il manque : même utilisateur accepté, autre utilisateur refusé tant que le BL est tenu.

## 6. Web
Écran « Etat de contrôle Achats », détail BL : colonne « Motif », filtre « Lignes expliquées seulement », PDF section « Remarques du pointage » (seulement si au moins une explication). t_reception_anomalie et D13 inchangés.
