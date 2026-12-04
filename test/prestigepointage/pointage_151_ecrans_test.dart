// ÉCRANS — Prestige Pointage 1.5.1 : « Mes demandes », bouton « Nouvelle demande » TOUJOURS visible (retour d'un
// employé sur iPhone : « je ne vois pas où créer une demande, aucun bouton ») :
//  - première lecture en cours : bouton visible, désactivé ;
//  - route absente (serveur sans les demandes RH) : bouton désactivé, avec JUSTE AU-DESSUS « Les demandes RH ne sont
//    pas encore activées sur le serveur de l'officine (mise à jour du serveur nécessaire). » ;
//  - autre erreur de lecture (refus, coupure, réponse illisible) : bouton utilisable, types par défaut (Congé,
//    Permission, Repos, Maladie, Autre), l'envoi affiche la réponse du serveur ;
//  - lecture réussie : bouton utilisable, aucune phrase.
// Téléphone 360 dp. Données fictives.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes_screen.dart';

const _phrase = 'Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).';

class _Api extends MesDemandesApi {
  _Api(this.issue)
      : super(
            envoyer: (m, c, {corps, clientRef}) async => (status: 500, body: null),
            horsReseau: (e) async => '',
            reouvrir: () async => false,
            surLecture: (_) {});

  IssueDemandes issue;
  Completer<void>? bloquer;
  IssueDemande reponseEnvoi = const IssueDemande(false, 'Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.');
  final envois = <NouvelleDemande>[];

  @override
  Future<IssueDemandes> lire() async {
    if (bloquer != null) await bloquer!.future;
    return issue;
  }

  @override
  Future<IssueDemande> demander(NouvelleDemande d, String cle) async {
    envois.add(d);
    return reponseEnvoi;
  }
}

void _telephone(WidgetTester t) {
  t.view.physicalSize = const Size(360, 720) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

bool _actif(WidgetTester t) => t.widget<ButtonStyleButton>(find.byKey(const Key('pd_nouvelle'))).onPressed != null;

void _visible(WidgetTester t) {
  final f = find.byKey(const Key('pd_nouvelle'));
  expect(f, findsOneWidget);
  final r = t.getRect(f);
  expect(r.top >= 0 && r.bottom <= 720 && r.left >= 0 && r.right <= 360, isTrue, reason: 'bouton dans l\'écran sans défiler : $r');
  expect(r.height, greaterThanOrEqualTo(48));
}

Future<void> _ouvrir(WidgetTester t, _Api api) async {
  _telephone(t);
  await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  testWidgets('première lecture en cours : « Nouvelle demande » visible, désactivé ; puis utilisable', (t) async {
    _telephone(t);
    final api = _Api(const IssueDemandes(IssueDemandesType.ok, types: ['CONGE']))..bloquer = Completer<void>();
    await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
    await t.pump();
    _visible(t);
    expect(_actif(t), isFalse);
    expect(find.text(_phrase), findsNothing);
    api.bloquer!.complete();
    await t.pumpAndSettle();
    expect(_actif(t), isTrue);
  });

  testWidgets('route absente : bouton visible et désactivé, phrase claire JUSTE au-dessus, rien d\'autre en double', (t) async {
    final api = _Api(const IssueDemandes(IssueDemandesType.routeAbsente, message: IssueDemandes.routeAbsente));
    await _ouvrir(t, api);
    _visible(t);
    expect(_actif(t), isFalse);
    expect(find.text(_phrase), findsOneWidget, reason: 'une seule fois');
    final phrase = t.getRect(find.byKey(const Key('pd_route_absente')));
    final bouton = t.getRect(find.byKey(const Key('pd_nouvelle')));
    expect(phrase.bottom, lessThanOrEqualTo(bouton.top), reason: 'au-dessus du bouton');
    expect(bouton.top - phrase.bottom, lessThan(24), reason: 'juste au-dessus');
    expect(find.text('Disponible avec une version plus récente du serveur.'), findsNothing);
    expect(find.text('Aucune demande à afficher.'), findsOneWidget);
    expect(find.byKey(const Key('pd_reessayer')), findsNothing);
    await t.tap(find.byKey(const Key('pd_nouvelle')), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pd_nouvelle_ecran')), findsNothing, reason: 'désactivé : aucun formulaire');
    expect(IssueDemandes.routeAbsente, _phrase);
  });

  for (final (nom, issue) in [
    ('refus du serveur', const IssueDemandes(IssueDemandesType.refus, message: 'Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.')),
    ('réponse illisible', const IssueDemandes(IssueDemandesType.refus, message: 'Réponse illisible du serveur (200).')),
    ('hors réseau', const IssueDemandes(IssueDemandesType.horsReseau, message: 'Serveur injoignable (fictif).')),
  ]) {
    testWidgets('$nom : message tel quel, « Réessayer », « Nouvelle demande » utilisable (types par défaut) ; l\'envoi affiche la réponse', (t) async {
      final api = _Api(issue);
      await _ouvrir(t, api);
      _visible(t);
      expect(_actif(t), isTrue);
      expect(find.text(issue.message), findsOneWidget);
      expect(find.byKey(const Key('pd_reessayer')), findsOneWidget);
      expect(find.text(_phrase), findsNothing);
      await t.tap(find.byKey(const Key('pd_nouvelle')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('pd_nouvelle_ecran')), findsOneWidget);
      for (final k in ['CONGE', 'PERMISSION', 'REPOS', 'MALADIE', 'AUTRE']) {
        expect(find.byKey(Key('pd_type_$k')), findsOneWidget, reason: k);
      }
      await t.tap(find.byKey(const Key('pd_type_REPOS')));
      await t.pump();
      await t.tap(find.byKey(const Key('pd_envoyer')));
      await t.pumpAndSettle();
      expect(api.envois.single.type, 'REPOS');
      expect(find.text('Votre compte n\'est rattaché à aucun employé actif : voyez le responsable RH.'), findsOneWidget);
      expect(find.byKey(const Key('pd_message_envoi')), findsOneWidget);
    });
  }

  testWidgets('envoi sur un serveur sans la route : même phrase claire dans le formulaire', (t) async {
    final api = _Api(const IssueDemandes(IssueDemandesType.refus, message: 'Réponse illisible du serveur (502).'))
      ..reponseEnvoi = const IssueDemande(false, IssueDemandes.routeAbsente, routeAbsente: true);
    await _ouvrir(t, api);
    await t.tap(find.byKey(const Key('pd_nouvelle')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pd_type_CONGE')));
    await t.pump();
    await t.tap(find.byKey(const Key('pd_envoyer')));
    await t.pumpAndSettle();
    expect(find.text(_phrase), findsOneWidget);
  });

  testWidgets('lecture réussie : bouton utilisable, aucune phrase', (t) async {
    final api = _Api(const IssueDemandes(IssueDemandesType.ok, types: ['CONGE', 'AUTRE']));
    await _ouvrir(t, api);
    _visible(t);
    expect(_actif(t), isTrue);
    expect(find.byKey(const Key('pd_route_absente')), findsNothing);
    await t.tap(find.byKey(const Key('pd_nouvelle')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pd_type_CONGE')), findsOneWidget);
    expect(find.byKey(const Key('pd_type_MALADIE')), findsNothing, reason: 'types du serveur quand il les donne');
  });

  testWidgets('route absente, texte ×1,3 sur 320 dp : phrase et bouton lisibles sans débordement', (t) async {
    t.view.physicalSize = const Size(320, 640) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final api = _Api(const IssueDemandes(IssueDemandesType.routeAbsente, message: IssueDemandes.routeAbsente));
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.3)), child: MesDemandesEcran(api: api))));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text(_phrase), findsOneWidget);
    final b = t.getRect(find.byKey(const Key('pd_nouvelle')));
    expect(b.bottom, lessThanOrEqualTo(640));
    expect(t.getRect(find.byKey(const Key('pd_route_absente'))).bottom, lessThanOrEqualTo(b.top));
  });
}
