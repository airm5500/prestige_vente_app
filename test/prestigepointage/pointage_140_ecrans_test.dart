// ÉCRANS — Prestige Pointage 1.4.0 : écran du badge (faux service) — QR dessiné, jamais le code en clair, décompte,
// « Masquer maintenant », masqué après le délai, écran protégé posé puis retiré, luminosité rendue, messages « route
// absente » / « pas de badge » / hors réseau avec Réessayer ; logo de Prestige Pointage ; étape « serveur » pré-remplie
// avec l'adresse par défaut de Prestige Mobile. Données fictives.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/badge_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/connexion_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _code = 'PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF-ECRANS-00000000000000000000000';

class _Session extends SessionEmploye {
  _Session(this.issues) : super(baseUrl: () => 'http://192.168.1.50:8080/prestige/api/v1');
  final List<IssueBadge> issues;
  int demandes = 0;
  @override
  Future<IssueBadge> monBadge({bool deuxieme = false}) async => issues[demandes++ % issues.length];
}

void main() {
  late List<String> ecran;
  setUp(() {
    ecran = [];
    EcranTelephone.envoyer = (m, a) async => ecran.add('$m:${a.values.join(',')}');
  });
  tearDown(EcranTelephone.reinitialiser);

  Future<void> ouvrir(WidgetTester t, _Session s, {Duration duree = const Duration(seconds: 60)}) async {
    t.view.physicalSize = const Size(720, 1440);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: EcranBadgeEmploye(key: UniqueKey(), session: s, dureeMax: duree)));
    await t.pump();
    await t.pump();
  }

  const affiche = IssueBadge(IssueBadgeType.affiche, '', BadgeAffiche(_code, Duration(seconds: 60), 'QR', numero: 'B-FICTIF', pinDemande: true));

  testWidgets('QR dessiné à partir du code, jamais écrit en clair ; écran protégé dès l\'ouverture, luminosité 1', (t) async {
    final s = _Session([affiche]);
    await ouvrir(t, s);
    expect(t.widget<QrImageView>(find.byKey(const Key('pe_badge_code'))).size, greaterThanOrEqualTo(160));
    expect(find.textContaining('SECRET-FICTIF'), findsNothing);
    expect(ecran.first, 'proteger:true');
    expect(ecran, contains('luminosite:1.0'));
    expect(find.text('Masqué dans 60 s'), findsOneWidget);
    expect(find.text('Badge n° B-FICTIF'), findsOneWidget);
    expect(find.text('Le code PIN de votre badge sera demandé au poste.'), findsOneWidget);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Masqué dans 59 s'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    expect(ecran, containsAllInOrder(['luminosite:-1.0', 'proteger:false']));
  });

  testWidgets('masqué après le délai, ou tout de suite par « Masquer maintenant » ; nouveau code = nouvelle demande', (t) async {
    final s = _Session([affiche]);
    await ouvrir(t, s, duree: const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('pe_badge_code')), findsNothing);
    expect(find.byKey(const Key('pe_badge_nouveau')), findsOneWidget);
    await t.tap(find.byKey(const Key('pe_badge_nouveau')));
    await t.pump();
    await t.pump();
    expect(s.demandes, 2);
    expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('pe_badge_masquer')));
    await t.tap(find.byKey(const Key('pe_badge_masquer')));
    await t.pump();
    expect(find.byKey(const Key('pe_badge_code')), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('route absente / pas de badge / hors réseau (Réessayer)', (t) async {
    await ouvrir(t, _Session([const IssueBadge(IssueBadgeType.routeAbsente, IssueBadge.routeAbsente)]));
    expect(find.text('Disponible avec une version plus récente du serveur.'), findsOneWidget);
    expect(find.byKey(const Key('pe_badge_reessayer')), findsNothing);
    await ouvrir(t, _Session([const IssueBadge(IssueBadgeType.pasDeBadge, IssueBadge.pasDeBadge)]));
    expect(find.text('Aucun badge créé pour votre compte : demandez-le à l\'administrateur.'), findsOneWidget);
    final s = _Session([IssueBadge(IssueBadgeType.horsReseau, HorsReseau.message('192.168.1.50')), affiche]);
    await ouvrir(t, s);
    expect(find.textContaining('Vous n\'êtes pas sur le réseau de la pharmacie'), findsOneWidget);
    await t.tap(find.byKey(const Key('pe_badge_reessayer')));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('pe_badge_code')), findsOneWidget);
    expect(ecran.where((x) => x == 'luminosite:1.0'), hasLength(1), reason: 'luminosité seulement pendant l\'affichage d\'un code');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('logo de Prestige Pointage (tuile du logo de Prestige Mobile, horloge et coche)', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: LogoPointage(taille: 72)))));
    expect(t.getSize(find.byKey(const Key('pe_logo'))), const Size(72, 72));
    expect(find.byIcon(Icons.schedule), findsOneWidget);
    expect(find.bySemanticsLabel('Logo Prestige Pointage'), findsOneWidget);
  });

  testWidgets('étape « serveur » : 192.168.1.50 / 8080 / prestige pré-remplis (configuration de Prestige Mobile)', (t) async {
    SharedPreferences.setMockInitialValues({});
    final s = SettingsProvider();
    await s.loadSettings();
    await t.pumpWidget(ChangeNotifierProvider<SettingsProvider>.value(
      value: s,
      child: MaterialApp(home: EtapeServeurEmploye(onFait: () async {}, onModeBorne: () async {})),
    ));
    await t.pump();
    expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_adresse'))).controller!.text, '192.168.1.50');
    expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_port'))).controller!.text, '8080');
    expect(t.widget<TextField>(find.byKey(const Key('pe_serveur_appli'))).controller!.text, 'prestige');
    expect(find.text('Vérifier et continuer'), findsOneWidget);
  });
}
