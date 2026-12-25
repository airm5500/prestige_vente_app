// NON-RÉGRESSION (garde-fous) — Prestige Mobile V3 5.27.0 : quantités non enregistrées gardées sur le téléphone,
// confirmation avant de remplacer la saisie non envoyée d'un autre utilisateur, relecture du compte après un 409
// sessionChangee, bandeau des quantités compact.
//  - version 5.27.0+81 et note ; Prestige Pointage inchangée (1.5.3+13) ; demandes TestFlight non modifiées ; anciennes
//    notes intactes ; aucun numéro de version du serveur cité ;
//  - même coffre chiffré et même schéma que les explications d'écart (clé serveur + officine, 60 jours) ; effacée sur
//    200 ou remplacement ; restaurée sans envoi ;
//  - sécurité : aucune quantité, aucun identifiant d'auteur ni d'appareil journalisé ; l'identifiant d'auteur n'est
//    ajouté à aucune requête ; aucune requête avec un identifiant vide pendant la relecture ;
//  - hors périmètre : routes et corps de requête, file hors ligne du stock, EtatLocalVente non touchés.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';

String _lire(String p) => File(p).readAsStringSync();

final _journalisation = RegExp(r'journal\w*\(|debugPrint\(|print\(|\blog\(|JournalTerminal\.instance\.(ajouter|noter)');

String _section(String s, String debut, String fin) => s.substring(s.indexOf(debut), s.indexOf(fin, s.indexOf(debut)));

void main() {
  test('version 5.27.0+81 puis 5.28.0+82 (pubspec.yaml) ; note ; Prestige Pointage 1.5.3+13 ; demandes TestFlight inchangées', () {
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    final note = _lire('docs/NOTE_VERSION_5.27.0.md');
    expect(note, startsWith('# Prestige Mobile V3 5.27.0+81'));
    for (final m in [
      'Remplacer une saisie non envoyée ?',
      'Un autre utilisateur a saisi une quantité sur cette ligne, elle n\'a pas été envoyée. Votre saisie la remplacera.',
      'Saisie par un autre utilisateur : non envoyée',
      'pointage_quantite_v1.',
      'sessionChangee',
      'delaiRelecture',
      '360 × 640',
      '## Demande 90 : état côté serveur',
      'lib/horsligne/stock/',
      'EtatLocalVente',
      'PrestigePOS',
    ]) {
      expect(note, contains(m), reason: m);
    }
    expect(note, isNot(contains('V9.')), reason: 'aucun numéro de version du serveur');
    expect(_lire('docs/NOTE_VERSION_5.26.0.md'), startsWith('# Prestige Mobile V3 5.26.0+80'), reason: 'ancienne note intacte');
    expect(_lire('docs/NOTE_VERSION_5.25.0.md'), contains('Les quantités non enregistrées restent en mémoire (comme en 5.24)'), reason: 'ancienne note intacte');
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('**5.27.0+81**'));
    expect(_lire('docs/VERSIONS_SUNMI.md'), contains('Avant : **5.26.0+80**'));
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(_lire('ios/DEMANDE_TESTFLIGHT_MOBILE').split('\n').first.trim(), '5.8.1+61');
  });

  test('1. même coffre chiffré et même schéma que les explications ; effacée sur 200 ou remplacement ; restaurée sans envoi', () {
    final g = _lire('lib/providers/quantites_gardees.dart');
    expect(g, contains("const String prefixeQuantitesGardees = 'pointage_quantite_v1.';"));
    expect(g, contains('const CoffreExplicationsSecurise(CoffreExplicationsSecurise.stockageParDefaut, prefixeQuantitesGardees)'));
    expect(g, contains("empreinteCoffre('\${ctx.serveur}|\${ctx.officine}|\$bon')"), reason: 'clé par serveur + officine');
    expect(g, contains('horloge().subtract(dureeConservationExplications)'), reason: 'même limite que les explications');
    expect(dureeConservationExplications, const Duration(days: 60));
    expect(prefixeQuantitesGardees, isNot(startsWith(prefixeExplications)));
    final x = _lire('lib/reception/explications_ecarts.dart');
    expect(x, contains('if (e.key.startsWith(prefixe)) e.key: e.value'), reason: 'chaque coffre ne lit que ses entrées');
    final q = _lire('lib/providers/quantity_sync.dart');
    final envoi = _section(q, 'Future<bool> _send(', 'Future<int> retryUnsynced(');
    expect(envoi, contains('final b = _bons.remove(detailId);\n        if (b != null) _oublier(detailId, b);'));
    expect(envoi, contains('_garder(detailId, quantity, auteur);'));
    final restauration = _section(q, 'Future<void> restaurerQuantites() async {', 'Future<bool> sendQuantity(');
    expect(restauration, isNot(contains('post')), reason: 'restauration : jamais d\'envoi');
    expect(restauration, isNot(contains('sendQuantity')));
    for (final f in ['lib/providers/bl_control_provider.dart', 'lib/providers/reception_provider.dart', 'lib/providers/delivery_control_provider.dart']) {
      expect(_lire(f), contains('await restaurerQuantites();'), reason: f);
    }
    expect(_lire('lib/main.dart'), isNot(contains('restaurerQuantites')), reason: 'rien au démarrage de l\'application');
    expect(_lire('lib/providers/settings_provider.dart'), contains('QuantitesGardees.instance.toutEffacer()'), reason: 'changement de serveur');
  });

  test('2. confirmation avant de remplacer une saisie non envoyée : textes, trois écrans, aucune donnée de l\'autre', () {
    final s = _lire('lib/widgets/sync_status.dart');
    expect(s, contains("const String titreRemplacerSaisie = 'Remplacer une saisie non envoyée ?';"));
    expect(s, contains("'Un autre utilisateur a saisi une quantité sur cette ligne, elle n\\'a pas été envoyée. Votre saisie la remplacera.'"));
    final conf = _section(s, 'Future<bool> confirmerRemplacementSaisie(', '/// Message après un envoi refusé.');
    expect(conf, contains("child: const Text('Annuler')"));
    expect(conf, contains("child: const Text('Remplacer')"));
    expect(conf, contains('if (!sync.isUnsyncedAutre(detailId)) return true;'));
    expect(conf, isNot(contains('unsyncedQuantities')), reason: 'jamais la quantité de l\'autre');
    expect(conf, isNot(contains('UtilisateurSession')), reason: 'jamais de nom ni d\'identifiant');
    expect(RegExp(r'confirmerRemplacementSaisie\(').allMatches(_lire('lib/screens/bl_control/bl_detail_screen.dart')), hasLength(2));
    expect(RegExp(r'confirmerRemplacementSaisie\(').allMatches(_lire('lib/screens/reception_control/reception_detail_screen.dart')), hasLength(2));
    expect(RegExp(r'confirmerRemplacementSaisie\(').allMatches(_lire('lib/screens/delivery_control/delivery_detail_screen.dart')), hasLength(2));
  });

  test('3. relecture du compte : aucune requête avec un identifiant vide ; décision de rejeu après la relecture', () {
    final a = _lire('lib/providers/auth_provider.dart');
    final r = _section(a, 'Future<void> _relireSessionChangee() async {', 'Future<void> loadOfficineInfo() async {');
    expect(r.indexOf('UtilisateurSession.commencerRelecture();'), lessThan(r.indexOf('UtilisateurSession.id = null;')));
    expect(r, contains('extra: {UtilisateurSession.cleRelecture: true}'));
    expect(r.indexOf('UtilisateurSession.id = lu.userId;'), lessThan(r.indexOf('UtilisateurSession.terminerRelecture(true);')));
    expect(r.indexOf('UtilisateurSession.terminerRelecture(true);'), lessThan(r.indexOf('lireDroitsVente(')), reason: 'pas d\'attente circulaire');
    expect(a, contains('UtilisateurSession.terminerRelecture(false);'));
    final u = _lire('lib/api/utilisateur_session.dart');
    expect(u, contains('static Duration delaiRelecture = const Duration(seconds: 10);'));
    final req = _section(u, '  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {', '  @override\n  void onResponse(');
    expect(req.indexOf('if (!await UtilisateurSession.attendreRelecture()) {'), lessThan(req.indexOf('final id = _utilisateur();')));
    expect(req, contains('error: const RelectureCompte()'));
    final s = _lire('lib/api/session_expiree.dart');
    final rejeu = _section(s, 'Future<Response<dynamic>?> _rejouer(RequestOptions o) async {', '\n  }\n');
    expect(rejeu.indexOf('await UtilisateurSession.attendreRelecture()'), lessThan(rejeu.indexOf('reconnexionPartagee()')));
    expect(rejeu.indexOf('await UtilisateurSession.attendreRelecture()'), lessThan(rejeu.indexOf('dio.fetch')));
  });

  test('4. bandeau compact : texte défilant, part de l\'écran limitée ; écran du BL', () {
    final s = _lire('lib/widgets/sync_status.dart');
    final b = _section(s, 'class UnsyncedBanner', 'class LineSyncMark');
    expect(b, contains('static const double partMaxEcran = 0.13;'));
    expect(b, contains('SingleChildScrollView('));
    expect(_lire('lib/screens/bl_control/bl_detail_screen.dart'), contains('math.max(UnsyncedBanner.hauteurMin, corps.maxHeight * 0.25)'));
  });

  test('sécurité : aucune quantité, aucun identifiant d\'auteur ni d\'appareil journalisé ; auteur jamais dans une requête', () async {
    for (final f in [
      'lib/providers/quantites_gardees.dart',
      'lib/providers/quantity_sync.dart',
      'lib/widgets/sync_status.dart',
      'lib/api/utilisateur_session.dart',
    ]) {
      expect(_lire(f), isNot(matches(_journalisation)), reason: f);
    }
    final g = _lire('lib/providers/quantites_gardees.dart');
    expect(g, isNot(contains('appareil')), reason: 'aucun identifiant d\'appareil gardé ni journalisé');
    expect(_section(g, '  String toString() =>', ';'), isNot(contains('quantite')), reason: 'toString sans quantité');
    expect(_section(g, '  String toString() =>', ';'), isNot(contains('saisiPar')));
    final s = _lire('lib/api/session_expiree.dart');
    expect(_section(s, 'Future<Response<dynamic>?> _rejouer(RequestOptions o) async {', '\n  }\n'), isNot(matches(_journalisation)));
    for (final f in ['lib/api/api_service.dart', 'lib/api/dio_client.dart']) {
      expect(_lire(f), isNot(contains('quantitesGardees')), reason: f);
      expect(_lire(f), isNot(contains('saisiPar: ')), reason: f);
    }
    expect(_lire('lib/api/api_service.dart'), isNot(contains('saisiPar')));
    final q = _lire('lib/providers/quantity_sync.dart');
    expect(q, contains('ok = await UtilisateurSession.sousAuteur(auteur, post);'), reason: 'la requête est celle de l\'appelant (corps inchangé)');
    final u = _lire('lib/api/utilisateur_session.dart');
    expect(RegExp(r'options\.headers\[').allMatches(u), hasLength(1), reason: 'seul l\'en-tête X-Prestige-Utilisateur (utilisateur connecté)');
    expect(u, contains('if (id != null && id.isNotEmpty && !_sansEntete(options.uri.path)) {'));
    // Exécution : rien n'est journalisé par le coffre des quantités.
    final console = <String>[];
    final avant = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
    try {
      final c = CoffreExplicationsMemoire();
      final gardees = QuantitesGardees(coffre: c);
      const ctx = (serveur: 'http://serveur-fictif', officine: 'OFF-FICTIVE');
      await gardees.garder(EcranQuantites.pointageBl, ctx, 'BL-FICTIF', 'LIGNE-FICTIVE', 987654, 'U-AUTEUR-FICTIF');
      final lues = await gardees.lire(EcranQuantites.pointageBl, ctx);
      expect(lues.single.quantite, 987654);
      expect('$lues', isNot(contains('987654')));
      expect('$lues', isNot(contains('U-AUTEUR-FICTIF')));
      expect(c.entrees.keys.single, isNot(contains('LIGNE-FICTIVE')));
      expect(c.entrees.keys.single, isNot(contains('BL-FICTIF')));
      await gardees.oublier(EcranQuantites.pointageBl, ctx, 'BL-FICTIF', 'LIGNE-FICTIVE');
      expect(c.entrees, isEmpty);
    } finally {
      debugPrint = avant;
    }
    expect(console, isEmpty);
  });

  test('périmètre : routes et corps inchangés, file hors ligne du stock et EtatLocalVente non touchées', () {
    final api = _lire('lib/api/api_service.dart');
    expect(api, contains('\'/commande/bon/items/checked-quantities\', data: { "id": detailId, "checked": true, "checkedQuantity": quantity}'));
    expect(api, contains('\'/commande/item/checked-quantities\', data: { "id": detailId, "checked": true, "checkedQuantity": quantity}'));
    for (final f in Directory('lib/horsligne/stock').listSync().whereType<File>()) {
      final t = f.readAsStringSync();
      expect(t, isNot(contains('QuantitesGardees')), reason: f.path);
      expect(t, isNot(contains('relectureEnCours')), reason: f.path);
    }
    final c = _lire('lib/connexion/changement_utilisateur.dart');
    expect(_section(c, 'static Future<void> effacer() async {', '\n  }\n'), isNot(contains('Quantit')));
  });

  test('CI et catégories : nouveaux fichiers listés', () {
    final ci = _lire('.github/workflows/build-apk.yml');
    final cat = _lire('test/categories.json');
    for (final (f, c) in [
      ('test/quantites_gardees_5270_integration_test.dart', 'integration'),
      ('test/quantites_5270_ecrans_test.dart', 'ecrans'),
      ('test/garde_5270_test.dart', 'non_regression'),
    ]) {
      expect(ci, contains(' $f'), reason: f);
      expect(cat, contains('"$f": "$c"'), reason: f);
    }
    expect(_lire('test/README.md'), contains('| 5.27.0 : **quantités non enregistrées gardées sur le téléphone'));
  });
}
