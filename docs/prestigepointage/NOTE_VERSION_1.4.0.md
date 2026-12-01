# Prestige Pointage 1.4.0+6 — retours du pharmacien du 01/12

Livrée avec Prestige Mobile V3 5.7.1+59. Même identifiant (`com.dici.prestigepointage`), même nom, même icône, aucune
nouvelle permission (le type de réseau utilise `ACCESS_NETWORK_STATE`, déjà déclarée). Installée sur le téléphone
personnel de chaque employé. Serveur de référence : `integration/recette-2026-10-29` (`97555c4`).

## 1. Connexion au design de Prestige Mobile V3

Écrans « serveur » et « connexion » repris de l'écran de connexion de Prestige Mobile V3 : en-tête bleu nuit arrondi,
logo dans la tuile blanche (logo de Prestige Pointage : horloge et coche, comme l'icône du lanceur), « Prestige
Pointage », état du serveur avec nouvel essai toutes les 10 s et « Changer » (code administrateur), « Connexion »,
champs à icône, œil, case « Retenir le mot de passe », bouton ambre « Se connecter », pied (version, assistance) ;
deux colonnes sur tablette. Widgets communs repris tels quels (`lib/connexion/connexion_commun.dart`). Rien de la
vente (ni licence, ni PIN personnel, ni « Qui êtes-vous ? »). Fichier : `lib/prestigepointage/employe/connexion_employe_screen.dart`.

## 2. Accès facile : connexion automatique

- « Retenir le mot de passe » est coché par défaut : identifiant et mot de passe dans le stockage sécurisé d'Android
  (Keystore, `encryptedSharedPreferences`), jamais en clair, jamais journalisés.
- À l'ouverture : connexion automatique, l'écran « Pointer » s'affiche sans rien ressaisir (« Connexion
  automatique… » pendant l'essai).
- Mot de passe refusé par le serveur (changé) : le mot de passe retenu est effacé ; l'écran de connexion revient avec
  l'identifiant pré-rempli, « La connexion automatique a été refusée par le serveur (mot de passe changé ?) : saisissez
  votre mot de passe. » et le message du serveur. « Trop d'essais » (attente du serveur) n'efface rien.
- **« Se déconnecter »** (décision du pharmacien) : la session est fermée, le mot de passe retenu est GARDÉ ; l'écran
  de connexion revient pré-rempli (« Retenu sur ce téléphone ») et un appui sur « Se connecter » suffit. Pas de
  connexion automatique à l'ouverture suivante tant que l'employé ne s'est pas reconnecté. Pas de « Oublier mes
  identifiants » (téléphone personnel).

## 3. Adresse du serveur par défaut

Configuration par défaut de Prestige Mobile (`SettingsProvider.loadSettings`) : **192.168.1.50**, port **8080**,
application **prestige**, HTTP (`http://192.168.1.50:8080/prestige/api/v1`). Pré-remplie à la première configuration
(« Vérifier et continuer »), modifiable à ce moment ; ensuite « Changer » demande le code administrateur, comme dans
Prestige Mobile.

## 4. Hors du réseau de la pharmacie

Serveur qui ne répond pas (délai, hôte injoignable, réseau différent) : encadré « Hors du réseau de la pharmacie » :

> Vous n'êtes pas sur le réseau de la pharmacie : connectez le téléphone au Wi-Fi de l'officine (serveur 192.168.1.50
> injoignable).

précisé par le réseau du téléphone (canal natif `prestige/ecran`, `ConnectivityManager` ; adresses IPv4 du téléphone) :
« Le téléphone utilise les données mobiles. », « … n'est connecté à aucun réseau. », « … est connecté à un autre
Wi-Fi. » ; même Wi-Fi que le serveur : « Le téléphone est bien sur le Wi-Fi de l'officine, mais le serveur … ne répond
pas : vérifiez que le PC serveur est allumé, puis touchez « Réessayer ». ». Bouton « Réessayer » ; le mot de passe
retenu est gardé et la connexion se fait seule dès que le serveur répond. Distinct du mot de passe refusé (message du
serveur sous le champ), de Prestige en redémarrage (« Serveur indisponible ») et du refus 423 (heure du serveur,
inchangé). Un pointage hors réseau est gardé en attente avec ce message (renvoi avec la même `X-Client-Ref`).

## 5. Sortie momentanée

Après l'arrivée, deux boutons : **« Sortie momentanée »** (« Pause, course… je reviens ») et **« Pointer mon
départ »** (« Fin de journée ») ; après une sortie momentanée : **« Pointer mon retour »** (« Fin de la sortie
momentanée ») et « Sortie momentanée à 12:30. Si vous ne revenez pas aujourd'hui, rien à faire : elle compte comme
votre départ. ».

Envoyé à `POST v1/rh/moi/pointages` (+ `X-Client-Ref`) :

| Geste | Corps | Message affiché |
|---|---|---|
| Pointer mon arrivée | `{"sens":"ENTREE"}` | message du serveur (« Entrée enregistrée à 08:00. ») |
| Sortie momentanée | `{"sens":"SORTIE","motif":"Sortie momentanée"}` | « Sortie momentanée enregistrée à 12:30. Touchez « Pointer mon retour » en revenant. » |
| Pointer mon retour | `{"sens":"ENTREE"}` | « Retour enregistré à 13:05. » |
| Pointer mon départ | `{"sens":"SORTIE"}` | « Départ enregistré à 18:00. » |

Le serveur actuel ignore `motif` (`MobileServiceImpl.pointer` ne lit que sens, code, position) et `AnalysePresence`
compte les paires de la journée (présence = somme des paires, arrivée = 1re entrée, départ = dernière sortie) : le
calcul des heures n'est pas modifié, la pause n'est pas comptée. Le téléphone retient seulement l'heure de ses sorties
momentanées (20 h) ; demande 78 (facultative) : le serveur garde et rend le motif.

## 6. Badge : « Se connecter à un poste (badge) »

Le badge de l'employé est affiché **exactement comme le web l'imprime** (`RhBadgeService.pourImpression`, `BadgePdf`) :
QR code du contenu `PRESTIGE-BADGE|1|numéro|login|secret` (correction d'erreur M), ou, pour un badge imprimé en
code-barres, Code 128 du numéro. Lu par `GET v1/rh/moi/badge` (demande 77, contrat
`{success, badge, format: "QR"|"CODE_BARRES", contenu, numero, expiration, pinDemande, pinDefini}`) à chaque
affichage ; « Badge n° … » ; si `pinDemande` : « Le code PIN de votre badge sera demandé au poste. ».

Sécurité : jamais écrit (préférences, stockage sécurisé, fichier) ni journalisé, jamais affiché en clair ; écran
protégé (`FLAG_SECURE`) ; luminosité au maximum pendant l'affichage ; masqué après 60 s (« Masqué dans 42 s »,
« Masquer maintenant »), dès que l'application passe en arrière-plan, et à la fermeture.

Messages : route absente (serveur actuel, 404) : « Disponible avec une version plus récente du serveur. » ;
`badge: false` : « Aucun badge créé pour votre compte : demandez-le à l'administrateur. » ; `success: false` :
message du serveur tel quel ; hors réseau : message hors réseau et « Réessayer ».

## Inchangé

Demande 76 (pointages du jour), refus 423 gardé en attente, QR de l'officine, borne de l'officine (administrateur ;
une borne enrôlée reste une borne).
