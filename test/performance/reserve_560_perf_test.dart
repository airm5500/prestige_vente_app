// PERFORMANCE — 5.6.0 (Réserve) : 5 000 lignes de suggestion avec emplacements lues < 400 ms ; liste du contrôle de
// 300 suggestions traitées affichée < 3 000 ms, une seule requête. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';

import '../outils/reserve_560_fictive.dart';

class _Api extends ApiControleFictive {
  int lectures = 0;
  @override
  Future<PageSuggestions> suggestionsControle({required bool controlees, SensReserve? sens, int start = 0, int limit = 30}) async {
    lectures++;
    return PageSuggestions([for (var i = 0; i < 300; i++) EnteteSuggestion.fromJson(enteteFictif(id: 'S$i', ref: 'SR-$i'))], 300);
  }
}

void main() {
  test('5 000 lignes de suggestion avec emplacements', () {
    final data = [for (var i = 0; i < 5000; i++) ligneFictive('$i', reserve: 'R-$i')];
    final sw = Stopwatch()..start();
    final l = [for (final j in data) LigneSuggestion.fromJson(j)];
    sw.stop();
    expect(l.last.emplacementReserve, 'R-4999');
    expect(sw.elapsedMilliseconds, lessThan(400), reason: '${sw.elapsedMilliseconds} ms');
  });

  testWidgets('liste du contrôle : 300 suggestions, une requête', (t) async {
    t.view.physicalSize = const Size(720, 1440);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final api = _Api();
    final sw = Stopwatch()..start();
    await t.pumpWidget(MaterialApp(home: ReserveControleScreen(api: api)));
    await t.pumpAndSettle();
    sw.stop();
    expect(find.byType(CarteControle), findsWidgets);
    expect(api.lectures, 1);
    expect(sw.elapsedMilliseconds, lessThan(3000), reason: '${sw.elapsedMilliseconds} ms');
  });
}
