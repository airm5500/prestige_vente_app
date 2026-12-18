# Réponse du serveur Prestige : demande 84 (18/12/2026)

Route : `POST v1/fichearticle/produit/update-lite-info`. Branche `PRES-/demande84-emplacement-produit`, partie de
`integration/recette-2026-10-29`, fusionnée par la session principale après la campagne du validateur. Migration :
`V8.8.9__droit_maj_emplacement.sql`. Aucune nouvelle route, aucune capacité à tester côté application.

## Ce qui change

Les contrôles se font dans cet ordre, tous **avant la moindre écriture** :

| Cas | Code | Corps |
|---|---|---|
| Pas de session | **401** | inchangé (refus du filtre d'authentification, comme aujourd'hui) |
| `rayonId` fourni, compte sans le droit `P_MAJ_EMPLACEMENT` | **403** | `{"success":false,"msg":"Vous n'avez pas le droit de modifier l'emplacement des produits."}` |
| `id` inconnu, supprimé, vide ou absent | **404** | `{"success":false,"msg":"Ce produit n'existe plus."}` |
| `rayonId` fourni qui ne désigne aucune zone géographique | **400** | `{"success":false,"msg":"Emplacement inconnu."}` |
| Succès | **202** | `{"success":true,"conflits":[],"msg":""}` (inchangé) |

- **403, 404, 400 : rien n'est écrit**, ni l'emplacement, ni les autres champs du même corps (`codeEanFabriquant`,
  `codeGeoArticle`, `codeGeoReserve`, `colisage`), et aucune ligne de journal.
- **Droit `P_MAJ_EMPLACEMENT`** : il ne porte que sur le changement d'emplacement (`rayonId` non vide). Un appel sans
  `rayonId` (codes géo, colisage : ce qu'envoie la fiche article web) reste ouvert à tout compte connecté, comme avant.
  Sans le droit, le 403 passe avant le 404 et le 400.
- **Personne ne perd l'accès au déploiement** : le menu mobile n'étant conditionné par aucun droit, la migration donne
  `P_MAJ_EMPLACEMENT` à **tous les rôles**. Le gérant le retire ensuite aux profils voulus dans la gestion des droits
  (écran des rôles). Le droit est lu à la connexion : un retrait vaut à la prochaine connexion du compte.
- **`GET v1/user/droits`** liste `P_MAJ_EMPLACEMENT` dans `droits` pour les comptes qui l'ont : l'application peut masquer
  le menu « Mise à jour Emplacement » aux autres.
- **Emplacement inconnu** : `ALL` (le « Tous » de `GET v1/common/rayons`) et tout identifiant qui n'est pas
  **exactement** celui d'une zone (espace avant ou après, casse différente) sont refusés en 400. Avant, l'emplacement du
  produit était vidé (ou déplacé) et la route répondait 202.
- **`rayonId` absent, vide ou fait seulement d'espaces** : emplacement inchangé.
- Contrat de succès et journal `MODIFICATION_FICHE_PRODUIT` (au nom de l'utilisateur connecté) inchangés ; aucune ligne
  de journal quand rien ne change (même emplacement renvoyé).

## Côté application

Rien d'obligatoire : tout code autre que 202 reste un échec de la ligne concernée. Le `msg` peut être affiché tel quel.
Pour masquer le menu, tester la présence de `P_MAJ_EMPLACEMENT` dans `GET v1/user/droits`.
