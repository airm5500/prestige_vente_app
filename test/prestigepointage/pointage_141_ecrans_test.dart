// ÉCRANS — Prestige Pointage 1.4.1 : écran du badge (faux service) face aux refus de la demande 77 livrée (acdf470) :
// « Trop d'affichages du badge. Réessayez dans 30 s. » affiché TEL QUEL, « Réessayer » grisé pendant l'attente
// (décompte), jamais de lecture automatique (ni pendant, ni après l'attente, ni au retour au premier plan) ;
// « Badge à réimprimer par l'administrateur. » tel quel, sans « Réessayer » ; hors réseau : « Réessayer » actif
// (inchangé). Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/badge_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';

const _code = 'PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF-ECRANS-141-000000000000000000';
const _trop = 'Trop d\'affichages du badge. Réessayez dans 30 s.';
const _reimprimer = 'Badge à réimprimer par l\'administrateur.';

class _Session extends SessionEmploye {
  _Session(this.issues) : super(baseUrl: () => 'http://192.168.1.50:8080/prestige/api/v1');
  final List<IssueBadge> issues;
  int demandes = 0;
  @override
  Future<IssueBadge> monBadge({bool deuxieme = false}) async => issues[demandes++ % issues.length];
}

void main() {
  setUp(() => EcranTelephone.envoyer = (m, a) async {});
  tearDown(EcranTelephone.reinitialiser);

  Future<void> ouvrir(WidgetTester t, _Session s) async {
    t.view.physicalSize = const Size(720, 1440);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: EcranBadgeEmploye(key: UniqueKey(), session: s)));
    await t.pump();
    await t.pump();
  }

  ButtonStyleButton bouton(WidgetTester t) => t.widget<ButtonStyleButton>(find.byKey(const Key('pe_badge_reessayer')));

  const affiche = IssueBadge(IssueBadgeType.affiche, '', BadgeAffiche(_code, Duration(seconds: 60), 'QR', numero: 'B-FICTIF'));
  final trop = IssueBadge(IssueBadgeType.tropDAffichages, _trop, null, IssueBadge.attenteDe(_trop));

  testWidgets('« Trop d\'affichages » : message tel quel, Réessayer grisé avec décompte, puis actif ; aucune lecture seule', (t) async {
    final s = _Session([trop, affiche]);
    await ouvrir(t, s);
    expect(find.text(_trop), findsOneWidget);
    expect(find.text('Réessayer dans 30 s'), findsOneWidget);
    expect(bouton(t).onPressed, isNull, reason: 'grisé pendant l\'attente annoncée');
    await t.tap(find.byKey(const Key('pe_badge_reessayer')), warnIfMissed: false);
    await t.pump();
    expect(s.demandes, 1);
    await t.pump(const Duration(seconds: 10));
    expect(find.text('Réessayer dans 20 s'), findsOneWidget);
    // Retour au premier plan : pas de relecture.
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 25));
    expect(find.text('Réessayer'), findsOneWidget);
    expect(bouton(t).onPressed, isNotNull);
    expect(s.demandes, 1, reason: 'jamais de relecture automatique après l\'attente');
    await t.tap(find.byKey(const Key('pe_badge_reessayer')));
    await t.pump();
    await t.pump();
    expect(s.demandes, 2);
    expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('« Badge à réimprimer » : tel quel, sans Réessayer (une relecture compterait dans la limite)', (t) async {
    final s = _Session([const IssueBadge(IssueBadgeType.refusServeur, _reimprimer)]);
    await ouvrir(t, s);
    expect(find.text(_reimprimer), findsOneWidget);
    expect(find.byKey(const Key('pe_badge_reessayer')), findsNothing);
    await t.pump(const Duration(minutes: 2));
    expect(s.demandes, 1);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('hors réseau : Réessayer actif tout de suite (inchangé) ; masqué : « Afficher de nouveau » seulement au toucher', (t) async {
    final s = _Session([IssueBadge(IssueBadgeType.horsReseau, HorsReseau.message('192.168.1.50')), affiche]);
    await ouvrir(t, s);
    expect(bouton(t).onPressed, isNotNull);
    await t.tap(find.byKey(const Key('pe_badge_reessayer')));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
    await t.pump(const Duration(seconds: 61));
    expect(find.byKey(const Key('pe_badge_nouveau')), findsOneWidget);
    await t.pump(const Duration(minutes: 5));
    expect(s.demandes, 2, reason: 'masqué : aucune relecture automatique');
    await t.pumpWidget(const SizedBox());
  });
}
