# PrestigePOS 1.20.0 (versionCode 44)

Version de PrestigePOS construite avec **Prestige Mobile V3 5.7.0+58** (code partagé, fusion de `d5972e5` ; détail :
`docs/NOTE_VERSION_5.7.0.md`).

## Ce qui change (code partagé avec Prestige Mobile V3 5.7.0)

- QR des modes de règlement : depuis le serveur du 26/11 (journal support J26-7, commit serveur `56e0e1c`, intégration
  `3bcae89`), la liste ne porte plus les images (`qrCodeUrl`) ; elles sont lues à part avec la session (ancien format
  toujours lu). Écrans de vente et aperçu des QR des Paramètres.
- Vue de validation finale à l'encaissement (QR du mode en grand, montant, mode, Retour / Valider la vente) avant tout
  envoi ; agrégateur mobile money (borne comprise) inchangé.
- Contrôle des BL : paramètre commun et droits du profil quand le serveur les annonce (demande 75) ; sinon réglages du
  terminal inchangés.

## Propre à PrestigePOS

- Aucun code propre à PrestigePOS ne change (la borne n'utilise ni la page d'encaissement ni les QR statiques).
  Identité inchangée : `com.dici.prestigepos`, « PrestigePOS », `PosActivity`, icône de `src/pos`, version 1.20.0+44
  (`android/app/prestigepos-version.properties`), APK `PrestigePOS-release-1.20.0.apk`.

## Contrôles

- `test/prestigepos/pos_identite_v3_test.dart` : référence de Prestige Mobile 5.7.0+58 (REFERENCE_MOBILE).
- `test/prestigepos/pos_version_test.dart` : 1.20.0+44.
