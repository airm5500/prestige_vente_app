// UNITAIRES — Prestige Pointage 1.4.0 (retours du pharmacien du 01/12) : message « hors du réseau de la pharmacie »
// selon le réseau du téléphone, adresse par défaut alignée sur Prestige Mobile, pointage en attente « sortie
// momentanée » (relu après une mise à jour), motif rendu par le serveur (demande 78), code de badge jamais rendu par
// toString. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/connexion_employe_screen.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/prestigepointage/employe/telephone_employe.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(ReseauTelephone.reinitialiser);

  group('hors du réseau de la pharmacie', () {
    const base = 'Vous n\'êtes pas sur le réseau de la pharmacie : connectez le téléphone au Wi-Fi de l\'officine (serveur 192.168.1.50 injoignable).';

    Future<String> avec(TypeReseau t, List<String> a) {
      ReseauTelephone.type = () async => t;
      ReseauTelephone.adresses = () async => a;
      return HorsReseau.expliquer('192.168.1.50');
    }

    test('message demandé par le pharmacien, mot pour mot', () {
      expect(HorsReseau.message('192.168.1.50'), base);
    });

    test('réseau inconnu (pas de canal natif) : message de base', () async {
      expect(await avec(TypeReseau.inconnu, const []), base);
    });

    test('données mobiles / aucun réseau / autre Wi-Fi : précisé', () async {
      expect(await avec(TypeReseau.cellulaire, const ['10.64.3.2']), '$base Le téléphone utilise les données mobiles.');
      expect(await avec(TypeReseau.aucun, const []), '$base Le téléphone n\'est connecté à aucun réseau.');
      expect(await avec(TypeReseau.wifi, const ['192.168.0.17']), '$base Le téléphone est connecté à un autre Wi-Fi.');
    });

    test('même Wi-Fi que le serveur : le PC serveur est en cause, pas le réseau', () async {
      final m = await avec(TypeReseau.wifi, const ['192.168.1.23']);
      expect(m, HorsReseau.memeReseau('192.168.1.50'));
      expect(m, contains('vérifiez que le PC serveur est allumé'));
      expect(m, isNot(contains('pas sur le réseau')));
    });

    test('réseau du téléphone illisible (exception, lenteur) : message de base, jamais d\'exception', () async {
      ReseauTelephone.type = () async => throw StateError('canal');
      ReseauTelephone.adresses = () => Future.delayed(const Duration(seconds: 10), () => const ['192.168.1.2']);
      expect(await HorsReseau.expliquer('192.168.1.50'), base);
    });

    test('même réseau local : adresses privées seulement (/24)', () {
      expect(HorsReseau.memeReseauLocal('192.168.1.50', ['192.168.1.9']), isTrue);
      expect(HorsReseau.memeReseauLocal('10.0.0.5', ['10.0.0.200']), isTrue);
      expect(HorsReseau.memeReseauLocal('172.16.4.1', ['172.16.4.77']), isTrue);
      expect(HorsReseau.memeReseauLocal('192.168.1.50', ['192.168.2.9']), isFalse);
      expect(HorsReseau.memeReseauLocal('pharmacie.example.com', ['192.168.1.9']), isFalse);
      expect(HorsReseau.memeReseauLocal('8.8.8.8', ['8.8.8.1']), isFalse);
    });
  });

  test('adresse par défaut : celle de Prestige Mobile (SettingsProvider) — 192.168.1.50, 8080, « prestige »', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SettingsProvider();
    await s.loadSettings();
    expect(adresseParDefaut, '192.168.1.50');
    expect(s.localIp, adresseParDefaut);
    expect(s.port, portParDefaut);
    expect(s.appName, applicationParDefaut);
    expect(s.urlServeur(false), 'http://192.168.1.50:8080/prestige/api/v1');
    s.dispose();
  });

  group('pointage en attente', () {
    test('sortie momentanée gardée puis relue (motif compris)', () {
      final a = PointageEnAttente(cle: 'PT-1', sens: SensPointage.sortie, tapeA: DateTime(2026, 12, 1, 12, 30), momentanee: true);
      final b = PointageEnAttente.fromJson(a.toJson())!;
      expect(b.momentanee, isTrue);
      expect(b.sens, SensPointage.sortie);
      expect(b.avecMotif('réseau').momentanee, isTrue);
    });

    test('pointage en attente d\'une 1.3.0 (sans « momentanee ») : relu tel quel', () {
      final b = PointageEnAttente.fromJson({'cle': 'PT-2', 'sens': 'ENTREE', 'tapeA': '2026-11-30T08:00:00.000'})!;
      expect(b.momentanee, isFalse);
      expect(b.sens, SensPointage.entree);
    });
  });

  test('demande 78 : motif lu sur les pointages (absent : vide)', () {
    expect(PointageMobile.fromJson({'heure': '12:30', 'sens': 'SORTIE', 'motif': 'Sortie momentanée'}).motif, 'Sortie momentanée');
    expect(PointageMobile.fromJson({'heure': '12:30', 'sens': 'SORTIE'}).motif, '');
  });

  test('code de badge : jamais rendu par toString (journal, rapport d\'erreur)', () {
    const b = BadgeAffiche('PRESTIGE-BADGE|1|B-FICTIF|demo.fictif|SECRET-FICTIF', Duration(seconds: 60), 'QR');
    expect('$b', isNot(contains('SECRET')));
    expect('${const IssueBadge(IssueBadgeType.affiche, '', b)}', isNot(contains('SECRET')));
  });

  test('messages du badge, mot pour mot', () {
    expect(IssueBadge.routeAbsente, 'Disponible avec une version plus récente du serveur.');
    expect(IssueBadge.pasDeBadge, 'Aucun badge créé pour votre compte : demandez-le à l\'administrateur.');
  });
}
