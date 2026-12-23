// PrestigePOS 1.32.0 — Pointage BL de Prestige Mobile V3 5.19.0 (code partagé) : pastilles « Vendu » / « Entré »,
// écarts qui se compensent, « Expliquer l'écart » (terminal ou serveur, demande 89), « Rapport » en haut. PrestigePOS
// n'a pas le Pointage BL (borne libre-service et son administration seulement) : aucun de ses écrans ne l'ouvre, les
// routes de la demande 89 n'y sont jamais branchées (aucune requête v1/reception/{blId}/explications).
// PrestigePOS 1.36.0 — Prestige Mobile V3 5.23.0 (demande 89, contrat définitif : capacité `explicationsEcartsV2`) :
// jamais ouverte non plus ; même si le serveur annonce la capacité, aucune requête d'explication n'est faite par
// PrestigePOS (le service n'y a pas de routes branchées : terminal seulement, jamais appelé par ses écrans).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepos/pos_app.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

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

  test('1.36.0 : explications serveur (5.23.0) jamais branchées, même si le serveur annonce explicationsEcartsV2', () async {
    ExplicationsEcarts.reinitialiser();
    addTearDown(ExplicationsEcarts.reinitialiser);
    addTearDown(ControleBlServeur.instance.oublier);
    PosApp.installer();
    ControleBlServeur.instance.fixer(centralise: false, explications: true);
    expect(ControleBlServeur.instance.explicationsEcartsV2, isTrue);
    expect(ExplicationsEcarts.instance.api, isNull, reason: 'routes de la demande 89 jamais branchées dans PrestigePOS');
    for (final f in [File('lib/main_pos.dart'), ...Directory('lib/prestigepos').listSync(recursive: true).whereType<File>()]) {
      if (!f.path.endsWith('.dart')) continue;
      expect(f.readAsStringSync(), isNot(contains('explicationsEcartsV2')), reason: f.path);
    }
  });
}
