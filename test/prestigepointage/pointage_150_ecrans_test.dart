// ÉCRANS — Prestige Pointage 1.5.0 : « Mes demandes » (onglets « En cours » / « Traitées », « Retirer » confirmé DANS
// le bouton, aucune fenêtre) et « Nouvelle demande » (types et libellés, du / au, demi-journée seulement pour un seul
// jour, motif ≤ 250, « Envoyer » avec une clé par demande gardée pour un nouvel essai après une coupure, aucun choix de
// personne, retour à « En cours » relu) ; refus tels quels ; route absente. Téléphone 360 dp. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes.dart';
import 'package:prestige_vente_app/prestigepointage/employe/mes_demandes_screen.dart';

class _Api extends MesDemandesApi {
  _Api()
      : super(
            envoyer: (m, c, {corps, clientRef}) async => (status: 500, body: null),
            horsReseau: (e) async => '',
            reouvrir: () async => false,
            surLecture: (_) {});

  IssueDemandes issue = const IssueDemandes(IssueDemandesType.ok, types: ['CONGE', 'PERMISSION', 'REPOS', 'MALADIE', 'AUTRE'], enCours: [
    DemandeRh(id: 'A1', type: 'PERMISSION', debut: '2026-12-10', fin: '2026-12-10', demiJournee: 'APRES_MIDI', motif: 'Rendez-vous fictif', statut: 'DEMANDE'),
  ], traitees: [
    DemandeRh(id: 'A2', type: 'CONGE', debut: '2026-11-02', fin: '2026-11-06', statut: 'VALIDE', resultat: 'Validée', decidePar: 'Jean TRAORE (fictif)', decideLe: '2026-10-21 11:02'),
    DemandeRh(id: 'A3', type: 'MALADIE', debut: '2026-10-05', fin: '2026-10-05', statut: 'REFUSE', resultat: 'Refusée', decidePar: 'Jean TRAORE (fictif)', decideLe: '2026-10-04 17:30'),
  ]);
  int lectures = 0;
  final retraits = <String>[];
  final envois = <({NouvelleDemande d, String cle})>[];
  List<IssueDemande> reponsesEnvoi = const [IssueDemande(true, 'Demande enregistrée : elle attend d\'être validée.')];

  @override
  Future<IssueDemandes> lire() async {
    lectures++;
    return issue;
  }

  @override
  Future<IssueDemande> demander(NouvelleDemande d, String cle) async {
    envois.add((d: d, cle: cle));
    final r = reponsesEnvoi[(envois.length - 1) % reponsesEnvoi.length];
    if (r.ok) {
      issue = IssueDemandes(IssueDemandesType.ok, types: issue.types, traitees: issue.traitees, enCours: [
        ...issue.enCours,
        DemandeRh(id: 'N${envois.length}', type: d.type, debut: dateIso(d.debut), fin: dateIso(d.fin), demiJournee: d.demiJournee ?? '', motif: d.motif.trim()),
      ]);
    }
    return r;
  }

  @override
  Future<IssueDemande> retirer(String id) async {
    retraits.add(id);
    issue = IssueDemandes(IssueDemandesType.ok, types: issue.types, traitees: issue.traitees, enCours: [for (final d in issue.enCours) if (d.id != id) d]);
    return const IssueDemande(true, 'Demande retirée.');
  }
}

void _telephone(WidgetTester t) {
  t.view.physicalSize = const Size(360, 720) * 2;
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
}

String _texte(WidgetTester t, String cle) =>
    find.descendant(of: find.byKey(Key(cle)), matching: find.byType(Text), matchRoot: true).evaluate().map((e) => (e.widget as Text).data ?? '').join(' ');

void main() {
  setUpAll(() => initializeDateFormatting('fr_FR'));

  testWidgets('onglets : en cours (type, date, demi-journée, motif, En attente) ; traitées (Validée vert, Refusée rouge, par, le)', (t) async {
    _telephone(t);
    final api = _Api();
    await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
    await t.pumpAndSettle();
    expect(find.text('En cours (1)'), findsOneWidget);
    expect(_texte(t, 'pd_demande_A1'), contains('Permission'));
    expect(find.text('le 10/12/2026 · après-midi'), findsOneWidget);
    expect(find.text('Motif : Rendez-vous fictif'), findsOneWidget);
    expect(_texte(t, 'pd_resultat_A1'), 'En attente');
    expect(find.text('Retirer'), findsOneWidget);
    await t.tap(find.byKey(const Key('pd_onglet_traitees')));
    await t.pumpAndSettle();
    expect(_texte(t, 'pd_resultat_A2'), 'Validée');
    expect(t.widget<Text>(find.descendant(of: find.byKey(const Key('pd_resultat_A2')), matching: find.byType(Text))).style!.color, const Color(0xFF166534));
    expect(_texte(t, 'pd_resultat_A3'), 'Refusée');
    expect(t.widget<Text>(find.descendant(of: find.byKey(const Key('pd_resultat_A3')), matching: find.byType(Text))).style!.color, const Color(0xFFB91C1C));
    expect(_texte(t, 'pd_decision_A2'), 'Décidée par Jean TRAORE (fictif) le 21/10/2026 à 11:02');
    expect(_texte(t, 'pd_decision_A3'), 'Refusée par Jean TRAORE (fictif) le 04/10/2026 à 17:30');
    expect(find.text('du 02/11/2026 au 06/11/2026'), findsOneWidget);
    expect(find.text('Retirer'), findsNothing, reason: 'une demande décidée ne se retire pas');
  });

  testWidgets('« Retirer » : confirmation DANS le bouton (5 s), aucune fenêtre ; second appui : retrait et liste relue', (t) async {
    _telephone(t);
    final api = _Api();
    await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pd_retirer_A1')));
    await t.pump();
    expect(find.text('Confirmer le retrait ?'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(api.retraits, isEmpty);
    await t.pump(const Duration(seconds: 5));
    expect(find.text('Retirer'), findsOneWidget, reason: 'confirmation abandonnée au bout de 5 s');
    await t.tap(find.byKey(const Key('pd_retirer_A1')));
    await t.pump();
    await t.tap(find.byKey(const Key('pd_retirer_A1')));
    await t.pumpAndSettle();
    expect(api.retraits, ['A1']);
    expect(find.text('Demande retirée.'), findsOneWidget);
    expect(find.byKey(const Key('pd_vide_encours')), findsOneWidget);
    expect(api.lectures, 2);
  });

  testWidgets('nouvelle demande : libellés des types, demi-journée seulement pour un seul jour, aucun choix de personne, retour à « En cours » relu',
      (t) async {
    _telephone(t);
    final api = _Api();
    await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pd_onglet_traitees')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pd_nouvelle')));
    await t.pumpAndSettle();
    for (final l in ['Congé', 'Permission', 'Repos', 'Maladie', 'Autre']) {
      expect(find.text(l), findsOneWidget);
    }
    expect(find.textContaining('mploy'), findsNothing, reason: 'aucun choix de personne');
    expect(t.widget<ElevatedButton>(find.byKey(const Key('pd_envoyer'))).onPressed, isNull, reason: 'type à choisir');
    await t.tap(find.byKey(const Key('pd_type_REPOS')));
    await t.pump();
    expect(find.byKey(const Key('pd_demi_MATIN')), findsOneWidget, reason: 'un seul jour');
    await t.tap(find.byKey(const Key('pd_demi_MATIN')));
    await t.pump();
    // « Au » : le lendemain → plus de demi-journée.
    final du = DateTime.now();
    final lendemain = DateTime(du.year, du.month, du.day + 1);
    await t.tap(find.byKey(const Key('pd_au')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pd_calendrier')), findsOneWidget);
    if (find.byKey(Key('pd_jour_${dateIso(lendemain)}')).evaluate().isEmpty) {
      await t.tap(find.byKey(const Key('pd_cal_suivant')));
      await t.pumpAndSettle();
    }
    await t.tap(find.byKey(Key('pd_jour_${dateIso(lendemain)}')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pd_demi_MATIN')), findsNothing);
    await t.enterText(find.byKey(const Key('pd_motif')), 'Motif fictif ${'x' * 300}');
    expect(t.widget<TextField>(find.byKey(const Key('pd_motif'))).maxLength, 250);
    await t.ensureVisible(find.byKey(const Key('pd_envoyer')));
    await t.tap(find.byKey(const Key('pd_envoyer')));
    await t.pumpAndSettle();
    expect(api.envois.single.d.toJson()['demiJournee'], isNull);
    expect(api.envois.single.d.toJson().keys, isNot(contains('employeId')));
    expect(api.envois.single.cle, startsWith('DM-'));
    expect(find.text('Demande enregistrée : elle attend d\'être validée.'), findsOneWidget);
    expect(find.text('En cours (2)'), findsOneWidget, reason: 'retour à « En cours », relu');
    expect(find.byKey(const Key('pd_demande_N1')), findsOneWidget);
  });

  testWidgets('envoi : coupure → MÊME clé au nouvel essai ; refus tel quel → nouvelle clé ; saisie changée → nouvelle clé', (t) async {
    _telephone(t);
    final api = _Api()
      ..reponsesEnvoi = const [
        IssueDemande(false, 'Hors réseau (fictif). La demande n\'est peut-être pas partie.', horsReseau: true),
        IssueDemande(false, 'Chevauche une absence déjà saisie : CONGE du 10/12/2026 au 12/12/2026.'),
        IssueDemande(true, 'Demande enregistrée : elle attend d\'être validée.'),
      ];
    await t.pumpWidget(MaterialApp(home: NouvelleDemandeEcran(api: api, types: libellesTypesDemande.keys.toList())));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('pd_type_CONGE')));
    await t.pump();
    Future<void> envoyer() async {
      await t.ensureVisible(find.byKey(const Key('pd_envoyer')));
      await t.tap(find.byKey(const Key('pd_envoyer')));
      await t.pumpAndSettle();
    }

    await envoyer();
    expect(find.text('Hors réseau (fictif). La demande n\'est peut-être pas partie.'), findsOneWidget);
    await envoyer();
    expect(api.envois[1].cle, api.envois[0].cle, reason: 'même clé après une coupure');
    expect(find.text('Chevauche une absence déjà saisie : CONGE du 10/12/2026 au 12/12/2026.'), findsOneWidget);
    await t.tap(find.byKey(const Key('pd_type_AUTRE')));
    await t.pump();
    await envoyer();
    expect(api.envois[2].cle, isNot(api.envois[1].cle));
    expect(api.envois[2].d.type, 'AUTRE');
  });

  // 1.5.1 : « Nouvelle demande » toujours visible, désactivé avec la phrase juste au-dessus (avant : bouton absent et
  // « Disponible avec une version plus récente du serveur. ») ; voir pointage_151_ecrans.
  testWidgets('route absente : phrase claire au-dessus de « Nouvelle demande » désactivé', (t) async {
    _telephone(t);
    final api = _Api()..issue = const IssueDemandes(IssueDemandesType.routeAbsente, message: IssueDemandes.routeAbsente);
    await t.pumpWidget(MaterialApp(home: MesDemandesEcran(api: api)));
    await t.pumpAndSettle();
    expect(find.text('Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).'), findsOneWidget);
    expect(find.byKey(const Key('pd_nouvelle')), findsOneWidget);
    expect(t.widget<ButtonStyleButton>(find.byKey(const Key('pd_nouvelle'))).onPressed, isNull);
    expect(find.byKey(const Key('pd_reessayer')), findsNothing);
  });
}
