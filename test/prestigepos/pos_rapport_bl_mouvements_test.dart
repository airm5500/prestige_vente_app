// PrestigePOS 1.31.0 — Quantités vendue et entrée dans le PDF du pointage BL (Prestige Mobile V3 5.18.0, code
// partagé) : PrestigePOS n'a ni le Pointage BL ni son rapport PDF (borne libre-service et son administration
// seulement) ; aucun de ses écrans n'ouvre le rapport, n'édite le PDF ni ne relit les mouvements (aucune requête
// v1/commande/bon/{blId}/mouvements).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PrestigePOS : rapport de pointage BL, PDF et relecture des mouvements jamais ouverts', () {
    final pos = [File('lib/main_pos.dart'), ...Directory('lib/prestigepos').listSync(recursive: true).whereType<File>()]
        .where((f) => f.path.endsWith('.dart'));
    expect(pos, isNotEmpty);
    for (final f in pos) {
      expect(f.readAsStringSync(),
          isNot(matches(RegExp(r'BlReportScreen|BlControlProvider|generateAndPrintBlReport|mouvementsPourRapport|getMouvementsPointageBl'))),
          reason: f.path);
    }
  });
}
