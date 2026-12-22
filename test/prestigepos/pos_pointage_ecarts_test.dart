// PrestigePOS 1.32.0 — Pointage BL de Prestige Mobile V3 5.19.0 (code partagé) : pastilles « Vendu » / « Entré »,
// écarts qui se compensent, « Expliquer l'écart » (terminal ou serveur, demande 89), « Rapport » en haut. PrestigePOS
// n'a pas le Pointage BL (borne libre-service et son administration seulement) : aucun de ses écrans ne l'ouvre, les
// routes de la demande 89 n'y sont jamais branchées (aucune requête v1/reception/{blId}/explications).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PrestigePOS : pointage BL, explications des écarts et routes de la demande 89 jamais ouverts', () {
    final pos = [File('lib/main_pos.dart'), ...Directory('lib/prestigepos').listSync(recursive: true).whereType<File>()]
        .where((f) => f.path.endsWith('.dart'));
    expect(pos, isNotEmpty);
    for (final f in pos) {
      expect(
          f.readAsStringSync(),
          isNot(matches(RegExp(
              r'BlDetailScreen|activerExplicationsEcarts|ExplicationsEcarts|DioExplicationsEcartsApi|ecarts_compenses|explication_ecart_dialog'))),
          reason: f.path);
    }
    // Branchement de la demande 89 : Prestige Mobile seulement.
    expect(File('lib/main.dart').readAsStringSync(), contains('activerExplicationsEcarts();'));
  });
}
