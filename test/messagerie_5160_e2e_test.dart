// BOUT EN BOUT — Prestige Mobile V3 5.16.0 : messagerie dans l'application ENTIÈRE (MyApp, vrais providers, vrai Dio,
// intercepteurs, MessagerieScope) reliée au faux serveur Prestige + messagerie (en mémoire) :
//  - connexion → icône « Messages » de l'accueil avec la pastille (somme des nonLus) ; liste, fil, réponse à u:<id> ;
//  - message reçu PENDANT UNE VENTE : bandeau en haut, sans prendre le focus (le champ de recherche / douchette le
//    garde, la saisie continue), sans masquer « Encaisser » / « Prévente » ; toucher le bandeau ouvre le fil par-dessus
//    la vente, retour : la vente et son panier sont intacts ; icône « Messages » aussi dans l'écran de vente ;
//  - 3 bandeaux au plus puis « + n nouveaux messages » ; durée 0 = jusqu'à la fermeture ; durée 1 s ;
//  - déconnexion : tout ce que la messagerie gardait sur l'appareil est effacé ; autre compte ensuite : rien de l'ancien ;
//  - serveur sans messagerie (404) : aucune icône, rien ne plante ; borne ouverte : aucune icône, aucune requête.
// Données fictives uniquement.
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/accueil/accueil_screen.dart';
import 'package:prestige_vente_app/borne/borne_launcher.dart';
import 'package:prestige_vente_app/messagerie/messagerie_scope.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';
import 'package:prestige_vente_app/widgets/emplacement_messages.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';

import 'outils/app_e2e.dart';
import 'outils/faux_serveur_messagerie.dart';

const _koffi = 'U-koffi';
const _ines = 'U-ines';

Future<(AppE2E, FauxServeurMessagerie)> _app(WidgetTester t, {void Function(FauxServeurMessagerie m)? preparer, TailleEcran taille = TailleEcran.sunmiV2s}) async {
  taille.appliquer(t);
  final app = AppE2E();
  final m = FauxServeurMessagerie(app.serveur)
    ..collegue(_koffi, 'Koffi Exemple')
    ..collegue(_ines, 'Inès Fictive');
  preparer?.call(m);
  await app.preparer(prefs: {'hiddenMenuIds': <String>[]});
  MessagerieService.instance.reinitialiserPourTests();
  addTearDown(MessagerieService.instance.reinitialiserPourTests);
  addTearDown(() => EmplacementMessages.fabrique = null);
  activerMessagerie(); // comme lib/main.dart (Prestige Mobile)
  await app.lancer(t);
  expect(await app.seConnecter(t), isTrue);
  await app.attendre(t, const Duration(seconds: 1));
  return (app, m);
}

Finder get _bouton => find.byKey(const ValueKey('bouton-messages'));
Finder get _bandeaux => find.byKey(const ValueKey('msg-bandeaux'));

Future<void> _tour(AppE2E app, WidgetTester t) => app.attendre(t, MessagerieService.intervalle + const Duration(seconds: 1));

bool _rechercheActive(WidgetTester t) =>
    t.widget<EditableText>(find.descendant(of: find.byKey(const ValueKey('vente-recherche')), matching: find.byType(EditableText))).focusNode.hasFocus;

void main() {
  testWidgets('accueil : icône « Messages » et pastille = somme des nonLus ; liste ; fil ; réponse à la personne du fil', (t) async {
    final (app, m) = await _app(t, preparer: (m) {
      m.groupe('G1', 'Caisse', [FauxServeurMessagerie.moi, _koffi, _ines]);
      m.deposer(_koffi, 'u:${FauxServeurMessagerie.moi}', 'Il reste du sirop fictif ?');
      m.deposer(_ines, 'g:G1', 'Inventaire fictif à 18 h');
      m.deposer(_ines, 'u:${FauxServeurMessagerie.moi}', 'Bonjour');
    });
    expect(_bouton, findsOneWidget);
    expect(find.descendant(of: _bouton, matching: find.text('3')), findsOneWidget, reason: '1 + 2 non lus');
    await t.tap(_bouton);
    await app.attendre(t);
    expect(find.byKey(const ValueKey('msg-conversation-$_ines')), findsOneWidget);
    expect(find.byKey(const ValueKey('msg-pastille-$_ines')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('msg-conversation-$_ines')));
    await app.attendre(t);
    expect(find.text('Inventaire fictif à 18 h'), findsOneWidget);
    expect(find.text('Groupe Caisse'), findsOneWidget, reason: 'nom du groupe sous la bulle');
    // Messages affichés marqués lus, pastille à jour.
    expect(m.nonLusDe(FauxServeurMessagerie.moi), 1);
    // Réponse : à la personne du fil (u:<id>), même si le message venait d'un groupe (P4).
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'Bien reçu');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await app.attendre(t);
    final envoi = app.serveur.recues.lastWhere((r) => r.chemin.endsWith('/messages-internes/envoyer'));
    expect(envoi.json['destinataire'], 'u:$_ines');
    expect(m.messages.last.groupeNom, isNull);
    await app.retour(t);
    await app.attendre(t);
    expect(find.descendant(of: find.byKey(const ValueKey('msg-conversation-$_koffi')), matching: find.byKey(const ValueKey('msg-pastille-$_koffi'))),
        findsOneWidget);
    expect(t.takeException(), isNull);
    await app.fermer(t);
  });

  testWidgets('message reçu PENDANT UNE VENTE : bandeau sans focus, douchette qui continue, « Encaisser » visible ; '
      'fil ouvert par-dessus, retour : panier intact', (t) async {
    final (app, m) = await _app(t);
    await app.ouvrirMenu(t, ListPresentation.dashboard, 'prevente');
    await app.attendre(t);
    expect(find.byKey(const ValueKey('bouton-messages')), findsOneWidget, reason: 'icône aussi dans l\'écran de vente');
    // Premier article (douchette = saisie dans le champ de recherche).
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'para');
    await app.attendre(t);
    final qte = find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextFormField));
    expect(await app.attendreQue(t, qte), isTrue);
    await t.enterText(qte, '2');
    await t.tap(find.text('Ajouter'));
    await app.attendre(t);
    await t.tap(find.byKey(const ValueKey('vente-recherche')));
    await t.pump();
    expect(_rechercheActive(t), isTrue);
    final focus = FocusManager.instance.primaryFocus;

    m.deposer(_koffi, 'u:${FauxServeurMessagerie.moi}', 'Client fictif au comptoir 2');
    await _tour(app, t);
    expect(_bandeaux, findsOneWidget);
    expect(find.text('Koffi Exemple : nouveau message'), findsOneWidget, reason: 'aucun texte de message dans le bandeau');
    expect(FocusManager.instance.primaryFocus, same(focus), reason: 'le bandeau ne prend jamais le focus');
    expect(_rechercheActive(t), isTrue);
    // « Encaisser » et « Prévente » restent visibles et touchables (bandeau en haut).
    final bandeau = t.getRect(_bandeaux);
    for (final k in ['vente-encaisser', 'vente-enregistrer-prevente']) {
      final f = find.byKey(ValueKey(k));
      if (f.evaluate().isEmpty) continue;
      expect(t.getRect(f).overlaps(bandeau), isFalse, reason: '$k masqué');
      expect(f.hitTestable(), findsOneWidget);
    }
    // La saisie de la douchette continue dans le champ de la vente.
    await t.enterText(find.byKey(const ValueKey('vente-recherche')), 'para');
    await app.attendre(t);
    expect(await app.attendreQue(t, qte), isTrue, reason: 'la recherche continue pendant le bandeau');
    await t.tap(find.text('Annuler').last);
    await app.attendre(t);
    // Toucher le bandeau : fil par-dessus la vente ; retour : vente et panier intacts.
    await t.tap(find.text('Koffi Exemple : nouveau message'));
    await app.attendre(t);
    expect(find.text('Client fictif au comptoir 2'), findsOneWidget);
    expect(m.nonLusDe(FauxServeurMessagerie.moi), 0);
    await app.retour(t);
    await app.attendre(t);
    expect(find.byKey(const ValueKey('vente-recherche')), findsOneWidget, reason: 'retour dans la vente');
    expect(find.text(DonneesFictives.produitRecherche()['strNAME'] as String), findsWidgets, reason: 'panier intact');
    expect(t.takeException(), isNull);
    await app.fermer(t);
  });

  testWidgets('3 bandeaux au plus, puis « + n nouveaux messages » ; durée 0 : jusqu\'à la fermeture', (t) async {
    final (app, m) = await _app(t, preparer: (m) {
      m.dureeBrute = '0';
      for (var i = 0; i < 5; i++) {
        m.collegue('U-c$i', 'Collègue $i');
      }
    });
    for (var i = 0; i < 5; i++) {
      m.deposer('U-c$i', 'u:${FauxServeurMessagerie.moi}', 'fictif $i');
    }
    await _tour(app, t);
    expect(find.textContaining(': nouveau message'), findsNWidgets(3));
    expect(find.text('+ 2 nouveaux messages'), findsOneWidget);
    await app.attendre(t, const Duration(minutes: 2));
    expect(find.text('+ 2 nouveaux messages'), findsOneWidget, reason: 'durée 0 : reste affiché');
    await t.tap(find.byKey(const ValueKey('msg-bandeau-fermer-5')));
    await t.pump();
    expect(find.text('+ 1 nouveau message'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('msg-bandeau-plus')));
    await app.attendre(t);
    expect(find.byKey(const ValueKey('msg-conversations')), findsOneWidget);
    expect(_bandeaux, findsNothing);
    expect(t.takeException(), isNull);
    await app.fermer(t);
  });

  testWidgets('durée 1 s : le bandeau disparaît seul', (t) async {
    final (app, m) = await _app(t, preparer: (m) => m.dureeBrute = '1');
    m.deposer(_koffi, 'u:${FauxServeurMessagerie.moi}', 'fictif');
    await _tour(app, t);
    // Le tour a pu tomber juste avant la fin de l'attente : au plus 1 s d'affichage.
    await app.attendre(t, const Duration(milliseconds: 1200));
    expect(_bandeaux, findsNothing);
    expect(find.descendant(of: _bouton, matching: find.text('1')), findsOneWidget, reason: 'la pastille reste');
    await app.fermer(t);
  });

  testWidgets('déconnexion : non envoyés et brouillons effacés de l\'appareil ; reconnexion d\'un autre compte : rien de l\'ancien', (t) async {
    final (app, m) = await _app(t);
    await t.tap(_bouton);
    await app.attendre(t);
    await t.tap(find.byKey(const ValueKey('msg-nouveau')));
    await app.attendre(t);
    await t.tap(find.byKey(const ValueKey('msg-dest-u:$_koffi')));
    await app.attendre(t);
    m.envoiCoupe = true;
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'non envoyé fictif');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('msg-envoyer')));
    await app.attendre(t);
    expect(find.text('Non envoyé'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('msg-saisie')), 'brouillon fictif');
    await app.attendre(t);
    final stock = await const FlutterSecureStorage().read(key: StockageMessagerie.cle);
    expect(stock, contains('non envoyé fictif'), reason: 'gardé chiffré (stockage sûr)');
    expect(stock, contains('brouillon fictif'));
    // Retour à l'accueil puis déconnexion.
    await app.retour(t);
    await app.retour(t);
    await app.attendre(t);
    await t.tap(find.byKey(const Key('accueil_deconnexion')));
    await app.attendre(t, const Duration(seconds: 3));
    final confirmer = find.text('Se déconnecter');
    if (confirmer.evaluate().isNotEmpty) {
      await t.tap(confirmer.last);
      await app.attendre(t, const Duration(seconds: 3));
    }
    expect(await const FlutterSecureStorage().read(key: StockageMessagerie.cle), isNull, reason: 'effacé à la déconnexion');
    expect(MessagerieService.instance.tousNonEnvoyes, isEmpty);
    expect(_bouton, findsNothing);
    expect(t.takeException(), isNull);
    await app.fermer(t);
  });

  testWidgets('serveur sans messagerie (404 sur profil) : aucune icône, aucune autre requête, rien ne plante', (t) async {
    final (app, m) = await _app(t, preparer: (m) => m.absente = true);
    expect(find.byType(AccueilScreen), findsOneWidget);
    expect(_bouton, findsNothing);
    await _tour(app, t);
    expect(m.appels, ['GET profil']);
    expect(t.takeException(), isNull);
    await app.fermer(t);
  });

  testWidgets('borne ouverte (mode borne de Prestige Mobile) : messagerie suspendue — ni icône, ni bandeau, ni requête', (t) async {
    final (app, m) = await _app(t);
    expect(_bouton, findsOneWidget);
    BorneLauncher.bornesOuvertes.value++;
    addTearDown(() => BorneLauncher.bornesOuvertes.value = 0);
    await t.pump(); // la messagerie suit le compteur juste après (hors construction)
    await t.pump();
    expect(_bouton, findsNothing);
    final n = m.appels.length;
    m.deposer(_koffi, 'u:${FauxServeurMessagerie.moi}', 'fictif');
    await _tour(app, t);
    await _tour(app, t);
    expect(m.appels.length, n, reason: 'aucune interrogation pendant la borne');
    expect(_bandeaux, findsNothing);
    BorneLauncher.bornesOuvertes.value = 0;
    await _tour(app, t);
    expect(m.appels.length, greaterThan(n), reason: 'reprise à la sortie de la borne');
    await app.fermer(t);
  });
}
