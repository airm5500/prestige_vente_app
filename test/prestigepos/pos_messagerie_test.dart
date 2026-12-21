// PrestigePOS 1.29.0 — messagerie entre collègues (Prestige Mobile V3 5.16.0, code partagé) :
//  - PrestigePOS ne contient que la borne libre-service et son administration (aucun écran de caisse de Prestige
//    Mobile) : la messagerie n'y est jamais activée — ni `activerMessagerie`, ni `MessagerieScope`, aucun fichier de
//    lib/messagerie/ dans les imports de lib/main_pos.dart ;
//  - l'emplacement « Messages » des écrans partagés reste vide (rien affiché) ;
//  - la borne (code partagé) suspend la messagerie de Prestige Mobile quand elle est ouverte (compteur
//    BorneLauncher.bornesOuvertes), sans rien afficher elle-même.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/borne/borne_launcher.dart';
import 'package:prestige_vente_app/prestigepos/pos_app.dart';
import 'package:prestige_vente_app/widgets/emplacement_messages.dart';

String _lire(String p) => File(p).readAsStringSync();

Set<String> _atteints(String depart) {
  final vus = <String>{};
  final pile = [depart];
  while (pile.isNotEmpty) {
    final f = pile.removeLast();
    if (!vus.add(f) || !File(f).existsSync()) continue;
    for (final m in RegExp(r'''^(?:import|export)\s+'([^']+)'.*;''', multiLine: true).allMatches(_lire(f))) {
      final u = m.group(1)!;
      if (u.startsWith('package:prestige_vente_app/')) {
        pile.add('lib/${u.substring('package:prestige_vente_app/'.length)}');
      } else if (!u.contains(':')) {
        pile.add(File(f).parent.uri.resolve(u).toFilePath().replaceFirst(RegExp(r'^.*?/lib/'), 'lib/'));
      }
    }
  }
  return vus;
}

void main() {
  test('PrestigePOS : aucun fichier de la messagerie dans ses imports ; jamais activée', () {
    final pos = _atteints('lib/main_pos.dart');
    expect(pos, contains('lib/prestigepos/pos_app.dart'));
    expect(pos, contains('lib/borne/borne_launcher.dart'));
    expect(pos.where((f) => f.startsWith('lib/messagerie/')), isEmpty);
    for (final f in ['lib/main_pos.dart', 'lib/prestigepos/pos_app.dart', 'lib/prestigepos/pos_admin.dart']) {
      expect(_lire(f), isNot(contains('activerMessagerie')), reason: f);
      expect(_lire(f), isNot(contains('MessagerieScope')), reason: f);
    }
    // Prestige Mobile l'active (lib/main.dart), avec son bandeau au-dessus des écrans.
    expect(_lire('lib/main.dart'), contains('activerMessagerie();'));
  });

  testWidgets('borne de PrestigePOS : emplacement « Messages » vide, aucun bouton', (t) async {
    PosApp.installer();
    expect(EmplacementMessages.fabrique, isNull);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: EmplacementMessages())));
    expect(find.byType(IconButton), findsNothing);
    expect(find.byKey(const ValueKey('bouton-messages')), findsNothing);
    expect(BorneLauncher.bornesOuvertes.value, 0);
  });
}
