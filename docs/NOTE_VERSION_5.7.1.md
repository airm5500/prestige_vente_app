# Prestige Mobile V3 5.7.1+59 : Prestige Pointage 1.4.0 (retours du pharmacien du 01/12)

Même application (`com.dici.prestigemobile.v3`), même icône, aucune nouvelle permission, aucune bibliothèque ajoutée.
Rien ne change à l'écran de Prestige Mobile. La version augmente parce que du code partagé avec Prestige Pointage
change :

- `MainActivity` enregistre un canal natif `prestige/ecran` (`EcranBridge.kt` : écran protégé `FLAG_SECURE`,
  luminosité de la fenêtre, type du réseau actif par `ConnectivityManager`). Prestige Mobile ne l'appelle jamais.
- `MobileApi.pointer` accepte un `motif` facultatif ; `PointageMobile` lit `motif` (demande 78). Sans motif, le corps
  envoyé par Prestige Mobile est identique.

Prestige Pointage 1.4.0+6 : voir `docs/prestigepointage/NOTE_VERSION_1.4.0.md`. Serveur : demandes 77 (badge de
l'employé, `GET v1/rh/moi/badge`) et 78 (motif « Sortie momentanée », facultative) dans
`docs/serveur/TRANSMISSION_SERVEUR_2026-10-15.md`.
