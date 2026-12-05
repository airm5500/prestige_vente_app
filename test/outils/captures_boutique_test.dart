// Captures des FICHES DES BOUTIQUES (Google Play ; App Store / TestFlight pour Prestige Pointage) de Prestige Mobile V3
// et de Prestige Pointage : rendu Flutter RÉEL (polices Roboto et icônes Material chargées), données FICTIVES
// uniquement (officine « PHARMACIE DÉMO », employée fictive, produits génériques, QR de badge fictif évident
// « PRESTIGE-BADGE|1|000123|demo|xxxx »). Mêmes 5 écrans en portrait et en paysage, sans bandeau « DEBUG », sans
// barre d'état (aucune marge système).
//   Prestige Mobile V3 : 1. accueil ; 2. vente (panier, 5.8.1) et encaissement de cette vente (mobile money) ;
//                        3. recherche d'article ;
//                        4. contrôle d'une suggestion de réserve par pointage (5.8.0) ; 5. rapport de ce contrôle.
//   Prestige Pointage  : 1. accueil (pointer mon retour) ; 2. badge QR ; 3. historique de mes pointages ; 4. mes demandes ;
//                        5. nouvelle demande.
// Formats : Google Play 1080 × 1920 et 1920 × 1080 (densité 2,625 : 411 × 731 dp) ; App Store, iPhone 6,9 pouces (Pointage
// seulement) 1320 × 2868 et 2868 × 1320 (440 × 956 dp × 3).
// Hors de la suite de la CI (ignoré sans CAPTURES). Pour régénérer :
//   CAPTURES=/dossier flutter test test/outils/captures_boutique_test.dart --update-goldens
// Options : APPLI=mobile ou APPLI=pointage (une seule application) ; ECRANS=vente (ou une liste : vente,encaissement ;
// noms : accueil, vente, encaissement, recherche, reserve) : seulement ces écrans de Prestige Mobile V3.
// → /dossier/prestige_mobile/play/{portrait,paysage}/*.png, /dossier/prestige_pointage/{play,appstore}/{portrait,paysage}/*.png
// Les PNG produits ont un canal alpha (entièrement opaque) : les boutiques veulent du RVB sans transparence, les
// convertir avant l'envoi (par exemple Image.open(f).convert('RGB').save(f) avec Python et Pillow).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/connexion/connexion_reglages.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/interface_version.dart';
import 'package:prestige_vente_app/prestigepointage/employe/pointage_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/reserve/reserve_controle_screen.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/utils/constants.dart';
import 'package:prestige_vente_app/widgets/presentation_style.dart';
import 'package:prestige_vente_app/widgets/responsive.dart';

import '../prestigepointage/outils/pointage_e2e.dart';
import '../prestigepointage/pointage_employe_140_e2e_test.dart' show CoffreMemoire, installationNeuve, toucher;
import 'app_e2e.dart';
import 'captures_store_v3_test.dart' show chargerPolicesReelles;
import 'parcours_vente.dart';
import 'reserve_560_fictive.dart';
import 'reserve_580_fictive.dart';
import 'version_installee.dart';

final _base = Platform.environment['CAPTURES'] ?? '/tmp/captures_boutique';
final _actif = Platform.environment['CAPTURES'] != null;

/// ECRANS=vente,encaissement : écrans de Prestige Mobile V3 à capturer (tous sans ECRANS).
final _ecrans = {for (final e in (Platform.environment['ECRANS'] ?? '').split(',')) if (e.trim().isNotEmpty) e.trim()};
bool _ecran(String nom) => _ecrans.isEmpty || _ecrans.contains(nom);

const _qrFictif = 'PRESTIGE-BADGE|1|000123|demo|xxxx';

/// Format d'une boutique : dossier, taille en pixels (exacte), densité (taille logique = pixels / densité).
typedef _Format = ({String dossier, Size pixels, double densite});

/// Google Play : téléphone 1080 × 1920 de densité 2,625 (411 × 731 dp), en portrait et en paysage.
const _play = <_Format>[
  (dossier: 'play/portrait', pixels: Size(1080, 1920), densite: 2.625),
  (dossier: 'play/paysage', pixels: Size(1920, 1080), densite: 2.625),
];

/// App Store, iPhone 6,9 pouces : 440 × 956 points × 3.
const _appStore = <_Format>[
  (dossier: 'appstore/portrait', pixels: Size(1320, 2868), densite: 3),
  (dossier: 'appstore/paysage', pixels: Size(2868, 1320), densite: 3),
];

bool _paysage(_Format f) => f.pixels.width > f.pixels.height;

void _appliquer(WidgetTester t, _Format f) {
  t.view.physicalSize = f.pixels;
  t.view.devicePixelRatio = f.densite;
  t.view.padding = FakeViewPadding.zero;
  t.view.viewPadding = FakeViewPadding.zero;
  addTearDown(t.view.reset);
}

/// Police de secours des symboles absents de Roboto (→, ✓ : écrits par l'application, dessinés par la police de
/// secours du système sur le téléphone) : DejaVu Sans de la machine, si elle est installée.
const _secours = 'DejaVu Sans';
const _fichiersSecours = ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'];

Future<void> _chargerSecours() async {
  final l = FontLoader(_secours);
  var n = 0;
  for (final f in _fichiersSecours.where((f) => File(f).existsSync())) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    n++;
  }
  if (n > 0) await l.load();
}

/// Police de secours sur chaque morceau du texte (un style `inherit: false`, celui du thème, n'hérite pas de celle
/// de l'enveloppe).
InlineSpan _avecSecours(InlineSpan s) {
  if (s is! TextSpan) return s;
  return TextSpan(
    text: s.text,
    style: s.style?.copyWith(fontFamily: s.style?.fontFamily ?? 'Roboto', fontFamilyFallback: [...?s.style?.fontFamilyFallback, _secours]),
    children: s.children?.map(_avecSecours).toList(),
    recognizer: s.recognizer,
    mouseCursor: s.mouseCursor,
    onEnter: s.onEnter,
    onExit: s.onExit,
    semanticsLabel: s.semanticsLabel,
    locale: s.locale,
    spellOut: s.spellOut,
  );
}

/// Capture fidèle, comme capturerFidele (captures_store_v3_test.dart) : images décodées, ombres réelles, texte en
/// Roboto, ici AVEC la police de secours des symboles (le texte est habillé juste avant le rendu, après le dernier
/// rafraîchissement de l'écran).
Future<void> _capture(WidgetTester t, String appli, _Format f, String nom) async {
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate().toList()) {
      try {
        await precacheImage((e.widget as Image).image, e);
      } catch (_) {}
    }
  });
  await t.pump();
  void visiter(RenderObject r) {
    if (r is RenderParagraph) {
      final texte = r.text;
      if (!(texte is TextSpan && texte.style?.debugLabel == 'capture-roboto')) {
        r.text = TextSpan(style: const TextStyle(fontFamily: 'Roboto', fontFamilyFallback: [_secours], debugLabel: 'capture-roboto'), children: [_avecSecours(texte)]);
      }
    }
    r.markNeedsPaint();
    r.visitChildren(visiter);
  }

  for (final v in t.binding.renderViews) {
    visiter(v);
  }
  debugDisableShadows = false;
  try {
    await t.pump();
    await expectLater(find.byType(MaterialApp).first, matchesGoldenFile(Uri.file('$_base/$appli/${f.dossier}/$nom.png')));
  } finally {
    debugDisableShadows = true;
    for (final v in t.binding.renderViews) {
      v.visitChildren((r) => r.markNeedsPaint());
    }
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// Prestige Mobile V3
// ---------------------------------------------------------------------------------------------------------------------

/// Produits génériques fictifs (dénominations communes, aucun nom de marque) : nom, prix (F CFA), stock.
const _produits = [
  ('PARACETAMOL 1000MG CPR B/8', 1250, 46),
  ('AMOXICILLINE 500MG GEL B/12', 2850, 18),
  ('VITAMINE C 500MG CPR B/20', 1900, 32),
  ('SIROP TOUX ADULTE 125ML', 3200, 9),
  ('SERUM PHYSIOLOGIQUE 5ML B/40', 2400, 25),
  ('PARACETAMOL 500MG CPR B/16', 900, 64),
  ('PARACETAMOL 150MG SUPPO B/10', 1100, 12),
  ('PARACETAMOL SIROP ENFANT 100ML', 1600, 21),
  ('IBUPROFENE 400MG CPR B/30', 1800, 27),
  ('METFORMINE 850MG CPR B/30', 2100, 40),
  ('OMEPRAZOLE 20MG GEL B/14', 2600, 15),
  ('CETIRIZINE 10MG CPR B/15', 1500, 30),
];

void _catalogue(AppE2E app) {
  final c = CatalogueFictif(app.serveur, nombre: _produits.length);
  for (final (i, (nom, prix, stock)) in _produits.indexed) {
    c.produits[i]
      ..['strNAME'] = nom
      ..['intPRICE'] = prix
      ..['intNUMBERAVAILABLE'] = stock
      ..['strLIBELLEE'] = 'MEDICAMENTS';
  }
  // Lignes du panier : nom et CIP du produit fictif (le faux serveur ne garde que son identifiant).
  app.serveur.routes['GET /vente/deatails'] = (r) {
    final l = app.serveur.ventes[r.query['venteId']] ?? const <Map<String, dynamic>>[];
    for (final ligne in l) {
      final p = c.produits.where((p) => p['lgFAMILLEID'] == ligne['lgFAMILLEID']).firstOrNull;
      if (p != null) {
        ligne['strNAME'] = p['strNAME'];
        ligne['intCIP'] = p['intCIP'];
      }
    }
    return ReponseLocale({'data': l, 'total': l.length});
  };
}

Future<AppE2E> _appMobile(WidgetTester t, _Format f) async {
  _appliquer(t, f);
  final app = AppE2E(serveur: FauxServeurPrestige(comptes: {DonneesFictives.login: DonneesFictives.motDePasse, DonneesFictives.admin: DonneesFictives.motDePasseAdmin}));
  _catalogue(app);
  simulerVersionInstallee();
  await app.preparer(prefs: {
    ...prefsVente,
    'enabled_payment_method_ids': ['1', '10', '7'],
    ConnexionReglages.cleOfficine: 'PHARMACIE DÉMO',
  });
  await app.lancer(t);
  expect(await app.seConnecter(t, login: DonneesFictives.admin, motDePasse: DonneesFictives.motDePasseAdmin), isTrue);
  await app.attendre(t, const Duration(seconds: 2));
  return app;
}

Future<void> _ajouter(WidgetTester t, AppE2E app, int i, String qte) async {
  expect(await ajouterAuPanier(t, app, _produits[i].$1, qte: qte), isTrue, reason: _produits[i].$1);
  await app.attendre(t, const Duration(seconds: 2));
}

/// Suggestion de réserve fictive « réserve → rayon » aux produits génériques.
ApiPointageFictive _apiReserve() {
  final api = ApiPointageFictive();
  api.sim.suggestions['S-PT-1'] = SuggestionSimulee('S-PT-1', 'SR-RAY-261205-090000', 'RAYON', [
    LigneSimulee('D1', 'FA', '3400930000014', 'PARACETAMOL 1000MG CPR B/8', deplacee: 4),
    LigneSimulee('D2', 'FB', '3400930000021', 'PHLOROGLUCINOL 80MG CPR B/10', deplacee: 2),
    LigneSimulee('D3', 'FC', '3400930000038', 'DIOSMECTITE 3G SACHETS B/30', deplacee: 1),
  ]);
  final n = DateTime.now();
  String d2(int x) => x.toString().padLeft(2, '0');
  api.sim
    ..controleurCourant = 'Admin Démo'
    ..horodatage = '${d2(n.day)}/${d2(n.month)}/${n.year} 10:15';
  return api;
}

/// Écran monté seul, avec le thème et la charte de l'application (lib/main.dart).
Widget _commeLApplication(Widget ecran) => MaterialApp(
      theme: AppTheme.lightTheme,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => CharteNouvelleInterface(nouvelle: InterfaceVersion.useNew, child: ResponsiveTheme(child: child ?? const SizedBox.shrink())),
      home: ecran,
    );

void _mobile(_Format f) {
  const appli = 'prestige_mobile';

  testWidgets('Prestige Mobile — 1. accueil — ${f.dossier}', (t) async {
    final app = await _appMobile(t, f);
    await _capture(t, appli, f, '1_accueil');
    await app.fermer(t);
  }, skip: !_actif || !_ecran('accueil'));

  // 2. Vente (panier) puis son encaissement. Depuis la 5.8.1, la vente tient en paysage sur un téléphone (zones qui
  // défilent au-dessus du panier, pied sur une ligne) : aucun débordement n'est plus toléré.
  testWidgets('Prestige Mobile — 2. vente et encaissement — ${f.dossier}', (t) async {
    final app = await _appMobile(t, f);
    await app.ouvrirMenu(t, ListPresentation.dashboard, 'prevente');
    await _ajouter(t, app, 0, '2');
    await _ajouter(t, app, 2, '1');
    await _ajouter(t, app, 4, '3');
    FocusManager.instance.primaryFocus?.unfocus();
    await app.attendre(t, const Duration(seconds: 1));
    if (_ecran('vente')) {
      if (_paysage(f)) {
        // Paysage : zones (client, remise) défilées jusqu'à la remise, en haut ; les lignes du panier dessous.
        Scrollable.ensureVisible(t.element(find.byKey(const ValueKey('remise-vente-zone'))));
        await app.attendre(t, const Duration(milliseconds: 400));
      }
      await _capture(t, appli, f, '2_vente');
    }
    if (_ecran('encaissement')) {
      await t.tap(find.byKey(const ValueKey('vente-encaisser')));
      expect(await app.attendreQue(t, find.byKey(const ValueKey('mode-10'))), isTrue);
      await app.attendre(t, const Duration(seconds: 1));
      await t.tap(find.byKey(const ValueKey('mode-10')));
      await app.attendre(t, const Duration(seconds: 1));
      await _capture(t, appli, f, '2_encaissement');
    }
    await app.fermer(t);
  }, skip: !_actif || !(_ecran('vente') || _ecran('encaissement')));

  testWidgets('Prestige Mobile — 3. recherche d\'article — ${f.dossier}', (t) async {
    final app = await _appMobile(t, f);
    await app.ouvrirMenu(t, ListPresentation.dashboard, 'search');
    await t.enterText(find.byType(TextField).first, 'PARACETAMOL');
    expect(await app.attendreQue(t, find.text(_produits[5].$1)), isTrue);
    FocusManager.instance.primaryFocus?.unfocus();
    await app.attendre(t, const Duration(seconds: 1));
    await _capture(t, appli, f, '3_recherche_article');
    await app.fermer(t);
  }, skip: !_actif || !_ecran('recherche'));

  testWidgets('Prestige Mobile — 4. contrôle de réserve par pointage et 5. rapport — ${f.dossier}', (t) async {
    _appliquer(t, f);
    DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true);
    addTearDown(DroitsModules.instance.oublier);
    final api = _apiReserve();
    final s = api.sim.suggestions['S-PT-1']!;
    final entete = EnteteSuggestion.fromJson(enteteFictif(id: s.id, ref: s.ref, cat: s.categorie, controlee: false, observation: ''));
    await t.pumpWidget(_commeLApplication(ReserveControleDetailScreen(api: api, entete: entete)));
    await t.pumpAndSettle();
    Future<void> saisir(String id, String v) async {
      await t.ensureVisible(find.byKey(ValueKey('pointage-reel-$id'), skipOffstage: false));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(ValueKey('pointage-reel-$id')), v);
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
    }

    Future<void> enHaut() async {
      // Liste des lignes (et non le défilement horizontal d'un champ de saisie).
      final liste = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      t.state<ScrollableState>(liste.first).position.jumpTo(0);
      await t.pumpAndSettle();
    }

    await saisir('D1', '9');
    await saisir('D2', '3');
    await enHaut();
    if (_paysage(f)) {
      // Paysage : l'en-tête occupe la hauteur ; les lignes pointées (écarts colorés) sont amenées à l'écran.
      Scrollable.ensureVisible(t.element(find.text('PARACETAMOL 1000MG CPR B/8')), alignment: 0.05);
      await t.pumpAndSettle();
    }
    await _capture(t, appli, f, '4_controle_reserve_pointage');
    await saisir('D3', '1');
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('pointage-valider')));
    await t.pumpAndSettle();
    await enHaut();
    await _capture(t, appli, f, '5_rapport_controle');
    await t.pump(const Duration(seconds: 7));
    await t.pumpAndSettle();
  }, skip: !_actif || !_ecran('reserve'));
}

// ---------------------------------------------------------------------------------------------------------------------
// Prestige Pointage
// ---------------------------------------------------------------------------------------------------------------------

String _jour(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Heure du serveur fictive (en-tête Date) : aujourd'hui à 12:30, heure locale.
String _dateHttp() {
  final n = DateTime.now();
  return HttpDate.format(DateTime(n.year, n.month, n.day, 12, 30).toUtc());
}

/// Toutes les réponses du faux serveur : en-tête Date fixé (heure du serveur 12:30) ; GET /rh/moi : employée fictive
/// au matricule neutre.
void _habiller(FauxServeurPrestige s) {
  for (final routes in [s.routes, s.routesParDefaut]) {
    for (final cle in routes.keys.toList()) {
      final f = routes[cle]!;
      routes[cle] = (r) async {
        var rep = await f(r);
        var corps = rep.corps;
        if (cle == 'GET /rh/moi' && corps is Map && corps['employe'] is Map) {
          corps = {
            ...corps,
            'utilisateur': {...(corps['utilisateur'] as Map), 'nom': 'Awa KOUASSI'},
            'employe': {...(corps['employe'] as Map), 'nom': 'Awa KOUASSI', 'matricule': '000123'},
          };
        }
        return ReponseLocale(corps, statut: rep.statut, delai: rep.delai, entetes: {...rep.entetes, 'date': _dateHttp()});
      };
    }
  }
}

Future<void> _connecterPointage(WidgetTester t, PointageE2E e) async {
  await e.attendreQue(t, find.byKey(const Key('pe_serveur')));
  await t.enterText(find.byKey(const Key('pe_serveur_adresse')), FauxServeurPrestige.hoteMemoire);
  await toucher(t, e, 'pe_serveur_suivant');
  await e.attendreQue(t, find.byKey(const Key('pe_connexion_ecran')));
  await t.enterText(find.byKey(const Key('pe_login')), DonneesFictives.login);
  await t.enterText(find.byKey(const Key('pe_mdp')), DonneesFictives.motDePasse);
  await toucher(t, e, 'pe_connexion');
  await e.attendreQue(t, find.byKey(const Key('pe_pointage')));
  await e.attendre(t, const Duration(seconds: 1));
}

void _pointage(_Format f) {
  const appli = 'prestige_pointage';
  testWidgets('Prestige Pointage — ${f.dossier}', (t) async {
    _appliquer(t, f);
    PointageEmployeOutils.coffre = CoffreMemoire();
    SessionEmploye.empreinteConnue = 'cafe2026' * 8;
    addTearDown(() {
      PointageEmployeOutils.coffre = null;
      SessionEmploye.empreinteConnue = null;
    });
    final e = await installationNeuve(heures: ['12:30']);
    final s = e.serveur;
    s.activerAppareilsEtDemandes();
    final auj = DateTime.now();
    String j(int jours) => _jour(auj.add(Duration(days: jours)));
    s.demandesRh.addAll([
      {'id': 'A-1', 'login': DonneesFictives.login, 'type': 'CONGE', 'debut': j(17), 'fin': j(24), 'demiJournee': '', 'motif': 'Congé annuel',
        'statut': 'DEMANDE', 'demandeLe': '${j(-1)} 09:12', 'decidePar': '', 'decideLe': ''},
      {'id': 'A-2', 'login': DonneesFictives.login, 'type': 'PERMISSION', 'debut': j(5), 'fin': j(5), 'demiJournee': 'APRES_MIDI',
        'motif': 'Rendez-vous médical', 'statut': 'DEMANDE', 'demandeLe': '${j(0)} 08:05', 'decidePar': '', 'decideLe': ''},
      {'id': 'A-8', 'login': DonneesFictives.login, 'type': 'REPOS', 'debut': j(-12), 'fin': j(-12), 'demiJournee': 'MATIN', 'motif': '',
        'statut': 'VALIDE', 'demandeLe': '${j(-15)} 08:30', 'decidePar': 'Responsable Démo', 'decideLe': '${j(-14)} 11:02'},
    ]);
    s.routesRetraitDemandes();
    // Historique du jour : arrivée, sortie momentanée, puis le retour pointé dans l'application (12:30).
    s.routes['GET /rh/moi/pointages'] = (r) => ReponseLocale({
          'success': true,
          'data': [
            {'heure': '07:58', 'sens': 'ENTREE', 'source': 'MOBILE', 'date': j(0)},
            {'heure': '11:45', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': j(0), 'motif': 'Sortie momentanée'},
            for (final p in s.pointagesSession) {'heure': '12:30', 'sens': p.sens, 'source': 'MOBILE', 'date': j(0)},
          ]
        });
    s.routes['GET /rh/moi/badge'] = (_) => const ReponseLocale({
          'success': true, 'badge': true, 'format': 'QR', 'contenu': _qrFictif, 'imprime': 'QR', 'numero': '000123',
          'expiration': '2027-12-31', 'pinDemande': false, 'pinDefini': false});
    _habiller(s);
    await e.lancer(t);
    await _connecterPointage(t, e);
    s.changerAppareil(DonneesFictives.login, 'ACTIF');
    await toucher(t, e, 'pe_verifier');
    // 1. Accueil : de retour d'une sortie momentanée, « Pointer mon retour ».
    await t.ensureVisible(find.byKey(const Key('pe_nom')));
    await e.attendre(t, const Duration(milliseconds: 400));
    await _capture(t, appli, f, '1_accueil_pointage');
    await toucher(t, e, 'pe_pointer');
    await e.attendre(t, const Duration(seconds: 1));
    // 2. Badge QR.
    await toucher(t, e, 'pe_badge');
    await e.attendre(t, const Duration(milliseconds: 600));
    if (_paysage(f)) {
      // Paysage : l'écran défile ; le cadre du QR entier, en haut sur le téléphone (411 dp de haut), centré sur
      // l'iPhone (440 points) : le titre et le décompte passent hors de l'écran.
      final cadre = find.ancestor(of: find.byKey(const Key('pe_badge_code')), matching: find.byType(Container)).first;
      Scrollable.ensureVisible(t.element(cadre), alignment: f.pixels.height / f.densite < 420 ? 0.0 : 0.5);
      await e.attendre(t, const Duration(milliseconds: 300));
    }
    await _capture(t, appli, f, '2_badge_qr');
    await t.pageBack();
    await e.attendre(t, const Duration(milliseconds: 500));
    // 3. Historique de mes pointages.
    // « Mes demandes » en haut, puis le badge et l'historique (au plus bas si la page est trop courte).
    Scrollable.ensureVisible(t.element(find.byKey(const Key('pe_demandes'))));
    await e.attendre(t, const Duration(milliseconds: 400));
    await _capture(t, appli, f, '3_historique_pointages');
    // 4. Mes demandes.
    await toucher(t, e, 'pe_demandes');
    await _capture(t, appli, f, '4_mes_demandes');
    // 5. Nouvelle demande.
    await toucher(t, e, 'pd_nouvelle');
    await toucher(t, e, 'pd_type_PERMISSION');
    await toucher(t, e, 'pd_demi_MATIN');
    await t.enterText(find.byKey(const Key('pd_motif')), 'Démarche administrative');
    FocusManager.instance.primaryFocus?.unfocus();
    await e.attendre(t, const Duration(milliseconds: 300));
    // Haut du formulaire ; en paysage, le bas (bouton « Envoyer » entier).
    final page = Scrollable.of(t.element(find.byKey(const Key('pd_type_PERMISSION')))).position;
    page.jumpTo(_paysage(f) ? page.maxScrollExtent : 0);
    await e.attendre(t, const Duration(milliseconds: 300));
    await _capture(t, appli, f, '5_nouvelle_demande');
    await e.fermer(t);
  }, skip: !_actif);
}

void main() {
  setUpAll(() async {
    if (_actif) {
      await chargerPolicesReelles();
      await _chargerSecours();
    }
  });
  final appli = Platform.environment['APPLI'] ?? '';
  if (appli != 'pointage') {
    for (final f in _play) {
      _mobile(f);
    }
  }
  if (appli != 'mobile') {
    for (final f in [..._play, ..._appStore]) {
      _pointage(f);
    }
  }
}
