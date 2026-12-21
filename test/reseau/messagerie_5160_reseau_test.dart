// RÉSEAU — Prestige Mobile V3 5.16.0 : messagerie sur réseau difficile (vrai HTTP local) :
//  - serveur lent (2 s) : l'envoi aboutit une seule fois, la pastille suit ;
//  - JSON illisible / page HTML : jamais un succès, rien ne plante, pastille gardée (réponse tronquée : voir
//    test/reseau/reponses_tronquees_test.dart, même client Dio) ;
//  - coupure (serveur arrêté) pendant l'interrogation et l'envoi : pastille gardée, « Non envoyé », AUCUN renvoi
//    automatique au retour (serveur sans anti-doublon) ; renvoi manuel : un seul message ;
//  - deux serveurs (local / distant) : un message non envoyé n'est jamais envoyé à l'autre serveur.
// Données fictives uniquement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/messagerie/messagerie_api.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../outils/faux_serveur_messagerie.dart';
import '../outils/faux_serveur_prestige.dart';

const _moi = FauxServeurMessagerie.moi;
const _koffi = 'U-koffi';

Future<(FauxServeurPrestige, FauxServeurMessagerie, ApiService)> _serveur() async {
  final s = FauxServeurPrestige();
  final m = FauxServeurMessagerie(s)..collegue(_koffi, 'Koffi Exemple');
  await s.demarrer();
  addTearDown(s.arreter);
  final api = ApiService(baseUrl: s.base);
  expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
  return (s, m, api);
}

MessagerieService _service(CoffreMemoire coffre) {
  final svc = MessagerieService(stockage: StockageMessagerie(coffre: coffre))..activee = true;
  addTearDown(svc.reinitialiserPourTests);
  return svc;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    UtilisateurSession.id = null;
    SessionExpiree.instance = SessionExpiree();
    RoutesAppVente.vider();
    MessagerieService.intervalle = const Duration(hours: 1);
    await DioClient.cookieJar.deleteAll();
  });
  tearDown(() async {
    MessagerieService.intervalle = const Duration(seconds: 15);
    await DioClient.cookieJar.deleteAll();
  });

  test('serveur lent (2 s) : envoi abouti une seule fois, pastille à jour', () async {
    await avecVraiHttp(() async {
      final (s, m, api) = await _serveur();
      final svc = _service(CoffreMemoire());
      await svc.demarrer(dio: () => api.dio, serveur: s.base, compte: _moi);
      s.latence = const Duration(seconds: 2);
      m.deposer(_koffi, 'u:$_moi', 'fictif');
      final r = await svc.envoyer(cle: 'u:$_koffi', nom: 'Koffi Exemple', texte: 'réponse lente');
      expect(r, isA<EnvoiAccepte>());
      expect(m.messages.where((x) => x.texte == 'réponse lente'), hasLength(1));
      await svc.rafraichir();
      expect(svc.nonLus.value, 1);
    });
  });

  test('JSON illisible, page HTML : jamais un succès, pastille gardée', () async {
    await avecVraiHttp(() async {
      final (s, m, api) = await _serveur();
      final svc = _service(CoffreMemoire());
      m.deposer(_koffi, 'u:$_moi', 'fictif');
      await svc.demarrer(dio: () => api.dio, serveur: s.base, compte: _moi);
      expect(svc.nonLus.value, 1);
      for (final rep in [
        FauxServeurPrestige.jsonInvalide('{"success":true,"data":[{"avec":'),
        const ReponseLocale('<html><body>Erreur</body></html>'),
      ]) {
        s.routes['GET /messages-internes/conversations'] = (_) => rep;
        final r = await svc.api!.conversations();
        expect(r, isNot(isA<MsgOk>()));
        await svc.rafraichir();
        expect(svc.nonLus.value, 1, reason: 'pastille gardée');
        expect(svc.etat, EtatMessagerie.disponible);
      }
    });
  });

  test('coupure pendant l\'interrogation et l\'envoi : « Non envoyé », aucun renvoi automatique au retour ; renvoi manuel = 1 message', () async {
    await avecVraiHttp(() async {
      final (s, m, api) = await _serveur();
      final coffre = CoffreMemoire();
      final svc = _service(coffre);
      await svc.demarrer(dio: () => api.dio, serveur: s.base, compte: _moi);
      await s.couper();
      await svc.rafraichir();
      expect(svc.etat, EtatMessagerie.disponible);
      final r = await svc.envoyer(cle: 'u:$_koffi', nom: 'Koffi Exemple', texte: 'pendant la coupure');
      expect(r, isA<EnvoiNonEnvoye>());
      expect(coffre.valeurs[StockageMessagerie.cle], isNotNull);
      await s.retablir();
      for (var i = 0; i < 3; i++) {
        await svc.rafraichir();
      }
      expect(m.messages, isEmpty, reason: 'jamais envoyé tout seul');
      final ne = svc.tousNonEnvoyes.single;
      await svc.envoyer(cle: ne.cle, nom: ne.nom, texte: ne.texte, ref: ne.ref);
      expect(m.messages, hasLength(1));
      expect(svc.tousNonEnvoyes, isEmpty);
    });
  });

  test('deux serveurs : un message non envoyé au serveur local n\'est jamais envoyé au distant', () async {
    await avecVraiHttp(() async {
      final (s1, m1, api1) = await _serveur();
      final coffre = CoffreMemoire();
      final svc = _service(coffre);
      await svc.demarrer(dio: () => api1.dio, serveur: s1.base, compte: _moi);
      m1.envoiCoupe = true;
      await svc.envoyer(cle: 'u:$_koffi', nom: 'Koffi Exemple', texte: 'pour le local');
      expect(svc.tousNonEnvoyes, hasLength(1));
      svc.arreter();
      // Changement d'adresse : autre serveur (le même compte s'y connecte).
      await DioClient.cookieJar.deleteAll();
      final (s2, m2, api2) = await _serveur();
      await svc.demarrer(dio: () => api2.dio, serveur: s2.base, compte: _moi);
      expect(svc.tousNonEnvoyes, isEmpty, reason: 'rien de l\'autre serveur');
      expect(coffre.valeurs, isEmpty, reason: 'effacé');
      expect(m2.messages, isEmpty);
    });
  });
}
