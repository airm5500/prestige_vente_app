# Prestige Pointage 1.2.1+4 — heure du serveur fausse : message propre aux applications

Livrée avec Prestige Mobile V3 5.6.1+57 (même écran de pointage, `lib/rh`). Détail : `docs/NOTE_VERSION_5.6.1.md`.
Même identifiant (`com.dici.prestigepointage`), même nom, même icône, mêmes permissions.

- Refus HTTP 423 « heure du serveur fausse » (serveur `integration/recette-2026-10-29`, `936be80`, demande 73) : la
  borne affiche le `msgAppli` du serveur s'il est présent et non vide, sinon le `msg` comme en 1.2.0 ; pareil pour
  l'enrôlement refusé.
- Rien d'autre ne change : pointage gardé en file, aucune relance, envoi après la correction, journal par catégorie.
