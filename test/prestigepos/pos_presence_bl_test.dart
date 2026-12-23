// PrestigePOS 1.30.0 — Pointage BL ouvert sur un seul terminal (Prestige Mobile V3 5.17.0, code partagé) :
//  - PrestigePOS ne contient que la borne libre-service et son administration (aucun Pointage BL) : la vérification
//    de présence n'y est jamais branchée — `activerPresencePointageBl()` n'est appelé que par lib/main.dart (Prestige
//    Mobile), ni lib/main_pos.dart ni les écrans de PrestigePOS n'ouvrent le Pointage BL ;
//  - après l'installation de PrestigePOS, la vérification reste non branchée (aucune requête v1/reception/…/presence).
// PrestigePOS 1.35.0 — Prestige Mobile V3 5.22.0 (demande 88, réservation du BL par le serveur) : jamais ouverte non
// plus ; même si le serveur annonce `reservationBl`, aucun appareil n'est joint à une écriture (vérification non
// branchée) et aucune réservation ni libération n'est demandée.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepos/pos_app.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('PrestigePOS : vérification de présence jamais branchée ; aucun écran du Pointage BL ouvert', () {
    expect(_lire('lib/main.dart'), contains('activerPresencePointageBl();'));
    final pos = [File('lib/main_pos.dart'), ...Directory('lib/prestigepos').listSync(recursive: true).whereType<File>()]
        .where((f) => f.path.endsWith('.dart'));
    expect(pos, isNotEmpty);
    for (final f in pos) {
      final s = f.readAsStringSync();
      expect(s, isNot(contains('activerPresencePointageBl')), reason: f.path);
      expect(s, isNot(contains('PresencePointageBl.api')), reason: f.path);
      expect(s, isNot(matches(RegExp(r'BlListScreen|BlDetailScreen'))), reason: f.path);
    }
  });

  test('après PosApp.installer() : PresencePointageBl.api reste null', () {
    PresencePointageBl.reinitialiser();
    PosApp.installer();
    expect(PresencePointageBl.api, isNull);
  });

  test('1.35.0 : réservation du BL (5.22.0) jamais ouverte, même avec l\'annonce du serveur', () async {
    PresencePointageBl.reinitialiser();
    addTearDown(PresencePointageBl.reinitialiser);
    PosApp.installer();
    PresencePointageBl.reservation = () => true;
    expect(PresencePointageBl.api, isNull);
    expect(await PresencePointageBl.appareilEcriture(), isNull, reason: 'corps des quantités inchangé, rien de joint');
    for (final f in [File('lib/main_pos.dart'), ...Directory('lib/prestigepos').listSync(recursive: true).whereType<File>()]) {
      if (!f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      expect(s, isNot(matches(RegExp(r'GardePresenceBl|reservationBl|/reservation'))), reason: f.path);
    }
  });
}
