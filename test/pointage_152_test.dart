// UNITAIRES — Prestige Pointage 1.5.2 : lecture du champ `imprime` de GET v1/rh/moi/badge (demande 79, serveur
// plan/03122026, 62ff0ba1) :
//  - `imprime` présent et null (badge jamais imprimé, servi en QR avec un premier secret) → pasEncoreImprime VRAI ;
//  - clé absente (serveur plus ancien) → FAUX ;
//  - "QR", "CODE128" ou toute autre valeur (chaîne vide, "null", booléen, nombre) → FAUX ;
//  - `format` reste la SEULE information qui décide de l'affichage (QR / Code 128), quelle que soit `imprime`.
// Lecture complète en VRAI HTTP contre le faux serveur Prestige. Données fictives (aucun vrai badge).
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';

const _code = 'PRESTIGE-BADGE|1|000123|demo|xxxx';

class _Coffre implements CoffreEmploye {
  ({String login, String motDePasse})? v;
  @override
  Future<({String login, String motDePasse})?> lire() async => v;
  @override
  Future<void> ecrire(String login, String motDePasse) async => v = (login: login, motDePasse: motDePasse);
  @override
  Future<void> effacer() async => v = null;
}

void main() {
  group('BadgeAffiche.pasEncoreImprimeDe', () {
    test('clé présente et null → vrai', () {
      expect(BadgeAffiche.pasEncoreImprimeDe({'success': true, 'format': 'QR', 'imprime': null}), isTrue);
    });
    test('clé absente (serveur plus ancien) → faux', () {
      expect(BadgeAffiche.pasEncoreImprimeDe({'success': true, 'format': 'QR'}), isFalse);
      expect(BadgeAffiche.pasEncoreImprimeDe(<String, dynamic>{}), isFalse);
    });
    test('"QR", "CODE128" → faux', () {
      expect(BadgeAffiche.pasEncoreImprimeDe({'imprime': 'QR'}), isFalse);
      expect(BadgeAffiche.pasEncoreImprimeDe({'imprime': 'CODE128'}), isFalse);
    });
    test('toute autre valeur → faux', () {
      for (final v in <Object>['', 'null', 'NULL', ' ', false, true, 0, 1, const <String, dynamic>{}, const <Object>[]]) {
        expect(BadgeAffiche.pasEncoreImprimeDe({'imprime': v}), isFalse, reason: 'imprime = $v');
      }
    });
    test('valeur par défaut du badge : faux ; toString ne montre rien', () {
      const b = BadgeAffiche(_code, Duration(seconds: 60), 'QR');
      expect(b.pasEncoreImprime, isFalse);
      expect(const BadgeAffiche(_code, Duration(seconds: 60), 'QR', pasEncoreImprime: true).toString(), 'BadgeAffiche(***)');
    });
  });

  group('monBadge (vrai HTTP)', () {
    late FauxServeurPrestige srv;
    late SessionEmploye s;

    setUp(() => avecVraiHttp(() async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          ReseauTelephone.type = () async => TypeReseau.inconnu;
          ReseauTelephone.adresses = () async => const [];
          srv = FauxServeurPrestige();
          srv.activerPointageSession({DonneesFictives.login: 'Awa KOUASSI (fictif)'});
          await srv.demarrer();
          await DioClient.cookieJar.deleteAll();
          s = SessionEmploye(baseUrl: () => srv.base, coffre: _Coffre());
          expect(await s.connexion(DonneesFictives.login, DonneesFictives.motDePasse), isNull);
        }));
    tearDown(() => avecVraiHttp(() async {
          ReseauTelephone.reinitialiser();
          await srv.arreter();
          await DioClient.cookieJar.deleteAll();
        }));

    Future<IssueBadge> lire(Map<String, Object?> corps) => avecVraiHttp(() async {
          srv.routes['GET /rh/moi/badge'] = (_) => ReponseLocale(corps);
          return s.monBadge();
        });

    Map<String, Object?> qr([Map<String, Object?> plus = const {}]) =>
        {'success': true, 'badge': true, 'format': 'QR', 'contenu': _code, 'numero': '000123', ...plus};

    test('imprime: null → QR affiché, pasEncoreImprime vrai', () async {
      final i = await lire(qr({'imprime': null}));
      expect(i.type, IssueBadgeType.affiche);
      expect(i.badge!.symbologie, 'QR');
      expect(i.badge!.contenu, _code);
      expect(i.badge!.pasEncoreImprime, isTrue);
    });

    test('imprime absent (serveur plus ancien) → faux, affichage inchangé', () async {
      final i = await lire(qr());
      expect(i.badge!.symbologie, 'QR');
      expect(i.badge!.pasEncoreImprime, isFalse);
    });

    test('imprime "QR" → faux', () async {
      final i = await lire(qr({'imprime': 'QR'}));
      expect(i.badge!.symbologie, 'QR');
      expect(i.badge!.pasEncoreImprime, isFalse);
    });

    test('imprime "CODE128" (format CODE_BARRES) → faux, Code 128 du numéro', () async {
      final i = await lire({'success': true, 'badge': true, 'format': 'CODE_BARRES', 'contenu': '000123', 'numero': '000123', 'imprime': 'CODE128'});
      expect(i.badge!.symbologie, 'CODE128');
      expect(i.badge!.contenu, '000123');
      expect(i.badge!.pasEncoreImprime, isFalse);
    });

    test('`format` seul décide de l\'affichage, quelle que soit `imprime`', () async {
      // imprime "CODE128" avec format QR : QR ; imprime null avec format CODE_BARRES : Code 128 (mention sans effet).
      expect((await lire(qr({'imprime': 'CODE128'}))).badge!.symbologie, 'QR');
      final b = (await lire({'success': true, 'badge': true, 'format': 'CODE_BARRES', 'contenu': '000123', 'imprime': null})).badge!;
      expect(b.symbologie, 'CODE128');
      expect(b.contenu, '000123');
      expect((await lire({'success': true, 'badge': true, 'contenu': _code, 'imprime': 'CODE128'})).badge!.symbologie, 'QR',
          reason: 'format absent : QR (règle inchangée)');
    });

    test('autres valeurs d\'imprime → faux', () async {
      for (final v in <Object>['', 'inconnu', false, 0]) {
        expect((await lire(qr({'imprime': v}))).badge!.pasEncoreImprime, isFalse, reason: 'imprime = $v');
      }
    });

    test('refus, badge absent : aucun badge (rien à mentionner)', () async {
      expect((await lire({'success': true, 'badge': false, 'imprime': null})).badge, isNull);
      expect((await lire({'success': false, 'message': 'Badge à réimprimer par l\'administrateur.', 'imprime': null})).badge, isNull);
    });
  });
}
