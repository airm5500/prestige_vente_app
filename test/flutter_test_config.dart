// Configuration commune des tests (lue par flutter test pour chaque fichier de test/ et de ses sous-dossiers).
// 4.7.1 : le nom de cet appareil est obligatoire ; sans nom enregistré, l'étape s'ouvre au lancement et les réglages
// ne se quittent pas. Chaque test part d'un appareil déjà nommé (en mémoire seulement), sauf ceux qui testent
// l'étape : ils repartent d'une instance neuve (NomAppareil.reinitialiser, AppE2E.preparer(nomAppareil: null)).
// 4.8.0 : pas d'empreinte de l'appareil par défaut (aucun échange v1/appareil/nom).
// 5.9.0 : aucune officine connue (synchronisations des terminaux) au départ de chaque test.
// 5.27.0 : quantités non enregistrées gardées dans un coffre en mémoire neuf à chaque test (pas de canal natif du
// stockage sûr sous les tests ; aucune quantité d'un test ne passe au suivant).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/synchro_officine.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/serveur/nom_appareil.dart';
import 'package:prestige_vente_app/serveur/nom_appareil_serveur.dart';
import 'package:prestige_vente_app/ventes/core/gs1_vente.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    NomAppareil.reinitialiser();
    NomAppareil.instance.enregistrerEnMemoire('Poste test');
    // 4.8.0 (demande 56) : pas d'empreinte sous les tests (pas de canal natif) : ni lecture ni envoi du nom, sauf
    // dans les tests qui en donnent une.
    NomAppareilServeur.reinitialiser();
    NomAppareilServeur.instance.empreinte = () async => null;
    // 4.9.0 : lecture GS1 à la vente inactive au départ (réglage relu à la connexion) ; aucun lot en attente.
    Gs1Vente.reinitialiser();
    LotScanneEnAttente.vider();
    // 5.9.0 : synchronisations des terminaux : aucune officine connue au départ, pas d'empreinte (canal natif absent).
    SynchroOfficine.reinitialiser();
    SynchroOfficine.instance.empreinte = () async => null;
    // 5.27.0 : quantités non enregistrées : coffre en mémoire, vide.
    QuantitesGardees.reinitialiser();
  });
  await testMain();
}
