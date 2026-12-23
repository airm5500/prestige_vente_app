// ÉCRANS — Prestige Mobile V3 5.16.0 : écrans de la messagerie (E1 conversations, E2 fil, E3 nouveau message, E4 états
// d'envoi) avec le vrai service et le vrai client contre le faux serveur de la messagerie (en mémoire) :
//  - bulles reçues à gauche, envoyées à droite, nom du groupe sous une bulle de groupe, heure, « Lu » seulement pour
//    un message à une personne ; texte brut (aucun lien, aucun HTML) ;
//  - compteur n / 1000 en points de code (emojis), refus local et refus du serveur sous le champ, texte gardé ;
//  - « Non envoyé » : Renvoyer (même clé), Modifier (texte rendu à la saisie), Supprimer → « Confirmer ? » ;
//  - messages marqués lus : seulement ceux réellement affichés (fil de 500, liste paresseuse) ;
//  - lecteur d'écran : chaque bulle annonce l'expéditeur, l'heure et l'état ; boutons de 48 px au moins.
// Données fictives uniquement.
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/messagerie/messagerie_ecrans.dart';
import 'package:prestige_vente_app/messagerie/messagerie_modeles.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';

import 'outils/faux_serveur_messagerie.dart';
import 'outils/messagerie_memoire.dart';

const _moi = FauxServeurMessagerie.moi;
const _koffi = BancMessagerie.koffi;

Future<BancMessagerie> _banc(WidgetTester t, {void Function(FauxServeurMessagerie m)? preparer}) async {
  final b = BancMessagerie();
  preparer?.call(b.m);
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

Future<void> _ouvrir(WidgetTester t, Widget ecran, {Size taille = const Size(360, 640), double texte = 1.0}) async {
  t.view.physicalSize = taille * 2;
  t.view.devicePixelRatio = 2;
  t.platformDispatcher.textScaleFactorTestValue = texte;
  addTearDown(t.view.reset);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(MaterialApp(home: ecran));
  await t.pumpAndSettle();
  // Marquage « lu » des bulles affichées (400 ms après leur affichage).
  await t.pump(const Duration(milliseconds: 500));
  await t.pumpAndSettle();
}

/// 5.22.0 : E2 ne dépend plus de l'heure à laquelle il tourne (il échouait entre 00:00 et ~00:34, quand « maintenant −
/// 30 min » tombait la veille et l'heure s'affichait « jj/mm HH:mm »). Messages datés à heure fixe, en milieu de
/// journée (le 23/12/2026 à partir de 13:30) ; horloge de l'appareil injectée, ce même jour à 14:00, ou à l'heure
/// donnée par HORLOGE_E2=HH:MM pour vérifier le test à toute heure (00:10, 23:55…).
final DateTime _midi = () {
  final h = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(Platform.environment['HORLOGE_E2'] ?? '');
  return h == null ? DateTime(2026, 12, 23, 14, 0) : DateTime(2026, 12, 23, int.parse(h[1]!), int.parse(h[2]!));
}();
final DateTime _debutMessages = DateTime(2026, 12, 23, 13, 30);

void main() {
  testWidgets('E2 : bulles (reçue à gauche, envoyée à droite), nom du groupe, heure, « Lu » seulement à une personne', (t) async {
    horlogeMessagerie = () => _midi;
    addTearDown(() => horlogeMessagerie = DateTime.now);
    final b = await _banc(t, preparer: (m) {
      m.groupe('G1', 'Caisse', [_moi, _koffi]);
      final t0 = _debutMessages;
      m.deposer(_koffi, 'u:$_moi', 'Reçu direct', quand: t0);
      m.deposer(_koffi, 'g:G1', 'Reçu du groupe', quand: t0.add(const Duration(minutes: 1)));
      final a = m.deposer(_moi, 'u:$_koffi', 'Envoyé lu', quand: t0.add(const Duration(minutes: 2)));
      m.deposer(_moi, 'g:G1', 'Envoyé au groupe lu', quand: t0.add(const Duration(minutes: 3)));
      m.deposer(_moi, 'u:$_koffi', 'Envoyé non lu', quand: t0.add(const Duration(minutes: 4)));
      m.lus(_koffi, _moi, [a, m.messages[3].id]);
    });
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'));
    final largeur = t.getSize(find.byKey(const ValueKey('msg-fil-liste'))).width;
    expect(t.getCenter(find.text('Reçu direct')).dx, lessThan(largeur / 2));
    expect(t.getCenter(find.text('Envoyé lu')).dx, greaterThan(largeur / 2));
    expect(find.text('Groupe Caisse'), findsNWidgets(2));
    expect(find.text('Lu'), findsOneWidget, reason: 'mon message à une personne, lu ; jamais pour un groupe');
    expect(find.byKey(ValueKey('msg-lu-${b.m.messages[2].id}')), findsOneWidget);
    // Heure du serveur sous la bulle.
    final hm = b.m.messages.first.creeLe;
    expect(find.text('${hm.hour.toString().padLeft(2, '0')}:${hm.minute.toString().padLeft(2, '0')}'), findsWidgets);
    expect(find.text('13:30'), findsWidgets, reason: 'heure seule le jour même (horloge de l\'appareil : ${_midi.hour}:${_midi.minute})');
    // Les deux messages reçus affichés ont été marqués lus (ids précis).
    expect(b.m.nonLusDe(_moi), 0);
    expect(b.m.appels.where((a) => a == 'POST lus'), hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('E2 : texte brut — balises et adresses affichées telles quelles, aucun lien touchable', (t) async {
    await _banc(t, preparer: (m) => m.deposer(_koffi, 'u:$_moi', '<b>gras</b> https://exemple.test/x <script>'));
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'));
    expect(find.text('<b>gras</b> https://exemple.test/x <script>'), findsOneWidget);
    final rt = t.widget<RichText>(find.descendant(of: find.text('<b>gras</b> https://exemple.test/x <script>'), matching: find.byType(RichText)));
    var lien = false;
    rt.text.visitChildren((s) {
      if (s is TextSpan && s.recognizer is TapGestureRecognizer) lien = true;
      return true;
    });
    expect(lien, isFalse);
  });

  testWidgets('saisie : compteur en points de code, 1 001 refusé sous le champ (texte gardé), refus du serveur sous le champ', (t) async {
    final b = await _banc(t, preparer: (m) => m.groupe('G9', 'Ancien', [_moi, _koffi]));
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'));
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), '😀😀😀');
    await t.pump();
    expect(find.text('3/1000'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'a' * 1001);
    await t.pump();
    expect(find.text('1001/1000'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await t.pumpAndSettle();
    expect(find.text('Le message dépasse 1000 caractères : rien n\'est envoyé.'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('msg-saisie'))).controller!.text, 'a' * 1001, reason: 'texte gardé');
    expect(b.m.appels.where((a) => a == 'POST envoyer'), isEmpty);
    // Refus du serveur : groupe supprimé entre-temps.
    await t.pumpWidget(const SizedBox());
    b.m.groupes.remove('G9');
    await t.pumpWidget(const MaterialApp(home: FilScreen(cle: 'g:G9', nom: 'Groupe Ancien', membres: 2)));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'Réunion fictive');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('msg-erreur')), findsOneWidget);
    expect(find.text('Ce groupe n\'existe plus.'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('msg-saisie'))).controller!.text, 'Réunion fictive');
    expect(find.byType(AlertDialog), findsNothing, reason: 'pas de fenêtre surgissante');
  });

  testWidgets('groupe : « Envoyé à 2 personnes » ; E4 : « Non envoyé » → Supprimer devient « Confirmer ? », Modifier, Renvoyer (même clé)', (t) async {
    final b = await _banc(t, preparer: (m) => m.groupe('G1', 'Caisse', [_moi, _koffi, BancMessagerie.ines]));
    await _ouvrir(t, const FilScreen(cle: 'g:G1', nom: 'Groupe Caisse', membres: 3));
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'À tous');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await t.pumpAndSettle();
    expect(find.text('Envoyé à 2 personnes'), findsOneWidget);
    // Coupure : non envoyé.
    b.m.envoiCoupe = true;
    for (final texte in ['Premier coupé', 'Second coupé']) {
      await t.enterText(find.byKey(const ValueKey('msg-saisie')), texte);
      await t.pump();
      await t.tap(find.byKey(const ValueKey('msg-envoyer')));
      await t.pumpAndSettle();
    }
    expect(find.text('Non envoyé'), findsNWidgets(2));
    final premier = b.service.nonEnvoyes('g:G1').first;
    await t.tap(find.byKey(ValueKey('msg-supprimer-${premier.ref}')));
    await t.pump();
    expect(find.text('Confirmer ?'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await t.tap(find.byKey(ValueKey('msg-supprimer-${premier.ref}')));
    await t.pumpAndSettle();
    expect(find.text('Premier coupé'), findsNothing);
    final second = b.service.nonEnvoyes('g:G1').single;
    // Renvoyer : même clé, accepté.
    b.m.envoiCoupe = false;
    await t.tap(find.byKey(ValueKey('msg-renvoyer-${second.ref}')));
    await t.pumpAndSettle();
    expect(find.text('Non envoyé'), findsNothing);
    final envois = b.adaptateur.recues.where((r) => r.path.endsWith('/envoyer')).toList();
    expect(envois.last.headers['X-Client-Ref'], second.ref);
    expect(envois[envois.length - 2].headers['X-Client-Ref'], second.ref, reason: 'même clé que la saisie coupée');
    // Modifier : le texte revient dans la saisie.
    b.m.envoiCoupe = true;
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'À corriger');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await t.pumpAndSettle();
    final c = b.service.nonEnvoyes('g:G1').single;
    await t.tap(find.byKey(ValueKey('msg-modifier-${c.ref}')));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byKey(const ValueKey('msg-saisie'))).controller!.text, 'À corriger');
    expect(b.service.nonEnvoyes('g:G1'), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('fil de 500 messages non lus : seuls ceux réellement affichés sont marqués lus', (t) async {
    final b = await _banc(t, preparer: (m) {
      final t0 = DateTime(2026, 12, 21, 7);
      for (var i = 0; i < 500; i++) {
        m.deposer(_koffi, 'u:$_moi', 'Message fictif n°$i', quand: t0.add(Duration(seconds: i)));
      }
    });
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'));
    await t.pump(const Duration(seconds: 1));
    final etat = t.state<FilScreenState>(find.byType(FilScreen));
    expect(etat.marques, isNotEmpty);
    expect(etat.marques.length, lessThan(60), reason: 'liste paresseuse : seulement les bulles construites');
    expect(etat.marques, contains(b.m.messages.last.id), reason: 'le plus récent, affiché en bas');
    expect(etat.marques, isNot(contains(b.m.messages.first.id)), reason: 'le plus ancien n\'a pas été affiché');
    expect(b.m.nonLusDe(_moi), 500 - etat.marques.length);
  });

  testWidgets('E1 : lignes (nom, heure, pastille), recherche, « Aucun message » ; E3 : groupes avec leurs membres', (t) async {
    await _banc(t, preparer: (m) {
      m.groupe('G1', 'Caisse', [_moi, _koffi, BancMessagerie.ines]);
      m.collegue('U-x', 'Xavier Inactif', actif: false);
      m.groupe('G2', 'Réserve', [_koffi, 'U-x']);
      m.deposer(_koffi, 'u:$_moi', 'a');
      m.deposer(_koffi, 'u:$_moi', 'b');
      m.deposer(BancMessagerie.ines, 'u:$_moi', 'c');
    });
    await _ouvrir(t, const ConversationsScreen());
    expect(find.text('Koffi Exemple'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('msg-pastille-$_koffi')), matching: find.text('2')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Conversation avec Koffi Exemple, 2 non lus')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('msg-recherche')), 'ines');
    await t.pump();
    expect(find.text('Koffi Exemple'), findsNothing);
    expect(find.text('Inès Fictive'), findsOneWidget, reason: 'recherche sans accents');
    await t.enterText(find.byKey(const ValueKey('msg-recherche')), 'zzz');
    await t.pump();
    expect(find.text('Aucun collègue trouvé'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('msg-recherche')), '');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-nouveau')));
    await t.pumpAndSettle();
    expect(find.text('Groupe Caisse'), findsOneWidget);
    expect(find.text('3 membres'), findsOneWidget, reason: 'Caisse : membres actifs comptés par le serveur (moi compris)');
    expect(find.text('1 membre'), findsOneWidget, reason: 'Réserve : le membre inactif n\'est pas compté');
    await t.tap(find.byKey(const ValueKey('msg-dest-u:$_koffi')));
    await t.pumpAndSettle();
    expect(find.byType(FilScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('E1 vide : « Aucun message »', (t) async {
    await _banc(t);
    await _ouvrir(t, const ConversationsScreen());
    expect(find.text('Aucun message'), findsOneWidget);
  });

  testWidgets('lecteur d\'écran : chaque bulle annonce l\'expéditeur, l\'heure et l\'état', (t) async {
    final h = t.ensureSemantics();
    await _banc(t, preparer: (m) {
      m.deposer(_koffi, 'u:$_moi', 'Bonjour fictif', quand: DateTime(2026, 12, 20, 9, 5));
      m.deposer(_moi, 'u:$_koffi', 'Réponse fictive', quand: DateTime(2026, 12, 20, 9, 6));
    });
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'));
    expect(find.bySemanticsLabel(RegExp(r'^Koffi Exemple, 20/12 09:05, (non lu|lu)\.')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Vous, 20/12 09:06, envoyé\.')), findsOneWidget);
    h.dispose();
  });

  testWidgets('cibles tactiles ≥ 48 px : Envoyer, Nouveau message, actions d\'un message non envoyé, fermer un bandeau', (t) async {
    final b = await _banc(t);
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'));
    b.m.envoiCoupe = true;
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'x');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await t.pumpAndSettle();
    final ref = b.service.nonEnvoyes('u:$_koffi').single.ref;
    for (final k in ['msg-envoyer', 'msg-renvoyer-$ref', 'msg-modifier-$ref', 'msg-supprimer-$ref']) {
      final s = t.getSize(find.byKey(ValueKey(k)));
      expect(s.height, greaterThanOrEqualTo(48), reason: k);
      expect(s.width, greaterThanOrEqualTo(48), reason: k);
    }
    await t.pumpWidget(const MaterialApp(home: ConversationsScreen()));
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(const ValueKey('msg-nouveau'))).height, greaterThanOrEqualTo(48));
  });

  testWidgets('version ≥ 1 : « Messages plus anciens » charge la page précédente (50), sans saut de position', (t) async {
    final b = await _banc(t, preparer: (m) {
      m.version = 1;
      for (var i = 0; i < 80; i++) {
        m.deposer(_koffi, 'u:$_moi', 'p$i', quand: DateTime(2026, 12, 21, 8).add(Duration(seconds: i)));
      }
    });
    await _ouvrir(t, const FilScreen(cle: 'u:$_koffi', nom: 'Koffi Exemple'), taille: const Size(390, 844));
    expect(find.text('p79'), findsOneWidget);
    final liste = find.byKey(const ValueKey('msg-fil-liste'));
    await t.scrollUntilVisible(find.byKey(const ValueKey('msg-anciens')), 400, scrollable: find.descendant(of: liste, matching: find.byType(Scrollable)));
    await t.tap(find.byKey(const ValueKey('msg-anciens')));
    await t.pumpAndSettle();
    expect(b.adaptateur.recues.where((r) => r.path.endsWith('/fil')).last.queryParameters['avant'], b.m.messages[30].id);
    expect(find.text('p29'), findsOneWidget, reason: 'page précédente ajoutée au-dessus, position gardée');
    expect(find.byKey(const ValueKey('msg-anciens')), findsNothing, reason: 'plus rien avant');
  });
}
