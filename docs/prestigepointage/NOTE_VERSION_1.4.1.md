# Prestige Pointage 1.4.1+7 — demandes 76, 77 et 78 livrées par le serveur

Seule la saveur `pointage` change. Même identifiant (`com.dici.prestigepointage`), même nom, même icône, aucune
nouvelle permission. **Prestige Mobile V3 reste en 5.7.1+59** (aucun code partagé modifié : `PointageMobile` et
`MobileApi.pointer` lisaient et envoyaient déjà `date` et `motif` depuis 5.7.1), PrestigePOS inchangé.

Serveur : branche `PRES-/demandes-76-77-pointage`, commit `acdf470` (pas encore fusionnée dans
`integration/recette-2026-10-29`). Code du serveur relu : les contrats suivis par 1.4.0 sont exacts (clé `message`
des refus du badge, `expiration` nulle, `format` `QR` / `CODE_BARRES`, Code 128 sans texte, `date` et `motif` des
pointages) ; aucun écart à corriger.

## Ce qui change pour l'employé

1. **« Mes pointages » (demande 76)** : les pointages des 16 dernières heures restent tous affichés ; ce qui n'est
   pas du jour (jour du serveur) est écrit en gris avec le jour : « Entrée hier à 22:00 », « Sortie le 28/11 à
   07:55 ». Avant, avec un serveur qui date les pointages, la veille était cachée (une garde de nuit ne voyait plus
   son entrée). Titre « MES POINTAGES DU JOUR » quand tout est du jour, sinon « MES POINTAGES (DERNIÈRES 16 H) ».
   Serveur sans `date` : comme avant.
2. **Sortie momentanée (demande 78)** : le serveur garde le motif « Sortie momentanée » et le rend. L'état « en
   sortie momentanée » (gros bouton « Pointer mon retour », « Sortie momentanée à 12:30… ») se déduit du DERNIER
   pointage du serveur : SORTIE au motif « Sortie momentanée », **du jour**. Juste même après une réinstallation ou
   sur un autre téléphone (1.4.0 lisait déjà le motif : vérifié contre le serveur réel). Nouveau : une sortie
   momentanée de la veille (retour oublié, encore dans les 16 h) ne compte plus : « Pointer mon arrivée » (1.4.0
   proposait « Pointer mon retour ») ; la mémoire du téléphone ne vaut plus que pour le même jour. Serveur sans
   motif : l'heure retenue sur le téléphone suffit, comme 1.4.0. Un autre motif rendu par le serveur
   (borne, saisie du web) s'affiche sous le pointage (« pointeuse · Fin de garde »).
3. **Badge (demande 77, 10 affichages en 15 minutes)** : chaque ouverture lit le badge une fois (un affichage compté
   par le serveur) ; jamais de relecture automatique (ni au retour dans l'application, ni après le masquage, ni après
   une attente) ; un double appui sur « Se connecter à un poste (badge) » n'ouvre qu'un écran.
   - « Trop d'affichages du badge. Réessayez dans 30 s. » : affiché tel quel, « Réessayer » grisé avec le décompte
     (« Réessayer dans 25 s »), puis actif ; l'attente vient du message (« 30 s », ou « 2 min » quand le serveur la
     double).
   - « Badge à réimprimer par l'administrateur. » : affiché tel quel, sans « Réessayer » (une relecture ne changerait
     rien et compterait dans la limite).
   - Hors réseau : « Réessayer » actif tout de suite, comme avant.

## Sécurité (inchangée)

Le contenu du badge n'est jamais écrit (préférences, stockage sécurisé, fichier) ni journalisé ; écran protégé,
masqué après 60 s et en arrière-plan.

## Tests

`pointage_141` (unitaires), `prestigepointage/pointage_141_ecrans`, `pointage_141_integration` (vrai HTTP, faux
serveur réglé comme `acdf470`), `prestigepointage/pointage_employe_141_e2e`, `pointage_141_garde`,
`prestigepointage/pointage_141_ergonomie`, `performance/pointage_141_perf`, `reseau/pointage_141_reseau` ; outil hors
CI `outils/captures_141`. Test 5.7.0 `prestigepointage/pointage_employe_e2e` (demande 76) : la veille attendue
« Sortie hier à 22:10 » au lieu d'être cachée (changement voulu).
