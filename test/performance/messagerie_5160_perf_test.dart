// PERFORMANCE — Prestige Mobile V3 5.16.0 : messagerie (cahier § 10.4), données fictives :
//  - fil de 500 messages : ouverture (décodage de la réponse + premier affichage) sous 1 s, meilleur de 3 ; liste
//    paresseuse (seules les bulles visibles sont construites) ; défilement jusqu'au plus ancien sans image lente ;
//  - pastille : un tour d'interrogation = UNE requête (`conversations`), jamais `a-signaler` ; 500 conversations
//    additionnées sous 200 ms.
// Seuils : test/outils/performance.dart (et ci-dessous).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/messagerie/messagerie_ecrans.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';

import '../outils/faux_serveur_messagerie.dart';
import '../outils/messagerie_memoire.dart';
import '../outils/performance.dart';

const _moi = FauxServeurMessagerie.moi;
const _koffi = BancMessagerie.koffi;

/// Plafond de l'ouverture d'un fil de 500 messages (cahier § 10.4 : moins de 1 s sur réseau local).
const ouvertureFil500Ms = 1000;

String _brut(int i) => 'Message fictif numéro $i ${'texte ' * (i % 20)}';
String _texte(int i) => FauxServeurMessagerie.texte(_brut(i))!;

Future<BancMessagerie> _banc(WidgetTester t, {int messages = 500, int conversations = 0}) async {
  final b = BancMessagerie();
  final t0 = DateTime(2026, 12, 21, 7);
  for (var i = 0; i < messages; i++) {
    final recu = i % 3 != 0;
    b.m.deposer(recu ? _koffi : _moi, recu ? 'u:$_moi' : 'u:$_koffi', _brut(i), quand: t0.add(Duration(seconds: i)));
  }
  for (var i = 0; i < conversations; i++) {
    b.m.collegue('U-p$i', 'Collègue $i');
    b.m.deposer('U-p$i', 'u:$_moi', 'm', quand: t0.add(Duration(minutes: i)));
  }
  final avant = MessagerieService.instance;
  MessagerieService.instance = b.service;
  MessagerieService.intervalle = const Duration(hours: 1);
  addTearDown(() {
    b.service.reinitialiserPourTests();
    MessagerieService.instance = avant;
    MessagerieService.intervalle = const Duration(seconds: 15);
  });
  await t.runAsync(b.demarrer);
  return b;
}

void main() {
  testWidgets('fil de 500 messages : ouverture sous 1 s (meilleur de 3), bulles construites à la demande, défilement fluide', (t) async {
    t.view.physicalSize = const Size(720, 1280);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await _banc(t);
    final ms = await meilleurDe(3, () async {
      await t.pumpWidget(const SizedBox());
      final sw = Stopwatch()..start();
      await t.pumpWidget(const MaterialApp(home: FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple')));
      while (find.text(_texte(499)).evaluate().isEmpty && sw.elapsedMilliseconds < 5000) {
        await t.pump(const Duration(milliseconds: 1));
      }
      return sw.elapsedMicroseconds / 1000;
    });
    mesurer('Messagerie — ouverture d\'un fil de 500 messages', ms, seuil: ouvertureFil500Ms, unite: 'ms');
    final construites = find.byType(Semantics).evaluate().where((e) => (e.widget.key is ValueKey<String>) && (e.widget.key as ValueKey<String>).value.startsWith('msg-M')).length;
    expect(construites, lessThan(60), reason: 'liste paresseuse : $construites bulles construites sur 500');
    // Défilement jusqu'au plus ancien : pire image.
    final chrono = ChronoImages();
    await defilerJusquEnBas(t, find.descendant(of: find.byKey(const ValueKey('msg-fil-liste')), matching: find.byType(Scrollable)), chrono, pas: 300);
    expect(find.text(_texte(0)), findsOneWidget);
    mesurer('Messagerie — pire image en remontant un fil de 500 messages', chrono.max, seuil: Seuils.imageDefilementMs, unite: 'ms', detail: chrono.resume);
    await t.pump(const Duration(seconds: 1));
  });

  testWidgets('pastille : un tour = une requête « conversations » ; 500 conversations additionnées sous 200 ms', (t) async {
    final b = await _banc(t, messages: 0, conversations: 500);
    expect(b.service.nonLus.value, 500);
    final n = b.m.appels.length;
    final sw = Stopwatch()..start();
    await t.runAsync(b.service.rafraichir);
    sw.stop();
    expect(b.m.appels.sublist(n), ['GET conversations']);
    mesurer('Messagerie — tour d\'interrogation (500 conversations, requête en mémoire)', sw.elapsedMicroseconds / 1000, seuil: 200, unite: 'ms');
    expect(b.m.appels.where((a) => a.contains('a-signaler')), isEmpty);
  });
}
