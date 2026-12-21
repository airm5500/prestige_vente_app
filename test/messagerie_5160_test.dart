// UNITAIRES — Prestige Mobile V3 5.16.0 : messagerie entre collègues (cahier docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md).
//  - texte compté comme le serveur (points de code : un emoji = 1 ; trim de Java ; CRLF → LF), 1 000 accepté, 1 001 et
//    vide refusés avec le message du serveur ;
//  - lecture des réponses : 200 `deconnecte:true` = session absente (jamais un succès), 401, 403 « Veuillez vous
//    connecter », `interdit`, `success:false` (message tel quel), 404 = messagerie absente ;
//  - « Lu » seulement sous MES messages à UNE personne ; heure du serveur affichée sans conversion ;
//  - stockage chiffré : seulement non envoyés et brouillons, rattachés au compte et au serveur (autre compte / autre
//    serveur / autre officine : tout effacé), retirés après 30 jours ;
//  - alertes : un collègue = un bandeau (nombre cumulé), texte sans contenu tant que le serveur n'envoie pas d'extrait.
// Données fictives uniquement.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:dio/dio.dart';
import 'package:prestige_vente_app/messagerie/messagerie_api.dart';
import 'package:prestige_vente_app/messagerie/messagerie_modeles.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';

ReponseMsg<Map> _lire(int code, Object? corps) => MessagerieApi.lireReponse<Map>(code, corps, (c) => c);

void main() {
  group('texte compté comme le serveur', () {
    test('points de code : emojis = 1 caractère ; bords retirés (trim de Java) ; CRLF → LF', () {
      expect(longueurMessage('👍👍👍'), 3);
      expect(longueurMessage('  bonjour \r\n'), 7);
      expect(texteEnregistre('a\r\nb'), 'a\nb');
      expect(texteEnregistre('\t\n  '), isNull);
      // trim de Java : U+00A0 (espace insécable) n'est PAS retiré (> U+0020), contrairement à String.trim de Dart.
      expect(trimJava('\u00A0x\u00A0'), '\u00A0x\u00A0');
      expect(longueurMessage('\u00A0x'), 2);
    });

    test('1 000 points de code acceptés, 1 001 refusés ; vide refusé : messages du serveur, mot pour mot', () {
      expect(refusTexteLocal('é' * 1000), isNull);
      expect(refusTexteLocal('😀' * 1000), isNull, reason: '1 000 emojis = 2 000 unités UTF-16 mais 1 000 caractères');
      expect(refusTexteLocal('a' * 1001), 'Le message dépasse 1000 caractères : rien n\'est envoyé.');
      expect(refusTexteLocal('😀' * 1001), 'Le message dépasse 1000 caractères : rien n\'est envoyé.');
      expect(refusTexteLocal('   '), 'Le message est vide : rien n\'est envoyé.');
      expect(refusTexteLocal('${' ' * 50}${'a' * 1000}${' ' * 50}'), isNull, reason: 'bords non comptés');
    });
  });

  group('lecture des réponses de v1/messages-internes', () {
    test('200 {deconnecte:true} = session absente, jamais un succès (comme un 401)', () {
      expect(_lire(200, {'success': false, 'deconnecte': true, 'message': 'Vous êtes déconnecté.'}), isA<MsgSessionAbsente>());
      expect(_lire(200, {'deconnecte': true}), isA<MsgSessionAbsente>(), reason: 'même sans success');
      expect(_lire(401, 'Veuillez vous connecter'), isA<MsgSessionAbsente>());
      expect(_lire(403, 'Veuillez vous connecter'), isA<MsgSessionAbsente>());
    });

    test('interdit (200 ou 403) : ne déconnecte pas ; refus métier : message du serveur tel quel ; 404 : absente', () {
      expect(_lire(200, {'success': false, 'interdit': true, 'message': 'Seuls le pharmacien…'}),
          isA<MsgInterdit>().having((m) => m.message, 'message', 'Seuls le pharmacien…'));
      expect(_lire(403, {'success': false, 'interdit': true, 'msg': 'Droit manquant'}), isA<MsgInterdit>());
      expect(_lire(200, {'success': false, 'message': 'Ce groupe n\'existe plus.'}),
          isA<MsgRefus>().having((m) => m.message, 'message', 'Ce groupe n\'existe plus.'));
      expect(_lire(404, '<html>Payara</html>'), isA<MsgAbsente>());
      expect(_lire(405, null), isA<MsgAbsente>());
      expect(_lire(500, '<html/>'), isA<MsgErreur>());
      expect(_lire(200, '<html>login</html>'), isA<MsgErreur>());
      expect(_lire(200, {'success': true, 'x': 1}), isA<MsgOk>());
    });

    test('l\'intercepteur de session traite `deconnecte:true` des routes de la messagerie comme un 401 (et seulement elles)', () {
      Response<dynamic> rep(String chemin, Object? corps, [int code = 200]) =>
          Response(requestOptions: RequestOptions(path: chemin, baseUrl: 'http://srv.test/prestige/api/v1'), statusCode: code, data: corps);
      expect(refusDeSession(rep('/messages-internes/conversations', {'success': false, 'deconnecte': true})), isTrue);
      expect(refusDeSession(rep('/messages-internes/fil', '{"success":false,"deconnecte":true}')), isTrue, reason: 'corps texte');
      expect(refusDeSession(rep('/messages-internes/conversations', {'success': true, 'data': []})), isFalse);
      expect(refusDeSession(rep('/vente/add/vno', {'success': false, 'deconnecte': true})), isFalse, reason: 'autres routes inchangées');
      expect(refusDeSession(rep('/vente/add/vno', 'Veuillez vous connecter', 401)), isTrue);
    });
  });

  group('modèles', () {
    test('« Lu » seulement sous MES messages à UNE personne, lus', () {
      MessageFil m({required bool envoye, String groupe = '', bool lu = true}) =>
          MessageFil.depuis({'id': '1', 'texte': 't', 'sens': envoye ? 'envoye' : 'recu', 'groupe': groupe, 'lu': lu});
      expect(m(envoye: true).afficherLu, isTrue);
      expect(m(envoye: true, groupe: 'Caisse').afficherLu, isFalse, reason: 'groupe : jamais « Lu »');
      expect(m(envoye: true, lu: false).afficherLu, isFalse);
      expect(m(envoye: false).afficherLu, isFalse, reason: 'message reçu');
      expect('${m(envoye: true)}', isNot(contains('t)')), reason: 'toString sans le texte');
    });

    test('groupe : « 3 membres » (serveur actuel, soi compris) ; « part à 2 personnes » si le serveur envoie `destinataires` (demande 87.2)', () {
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 3}).detailGroupe, '3 membres');
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 1}).detailGroupe, '1 membre');
      expect(DestinataireMsg.depuis({'cle': 'g:G1', 'nom': 'Groupe Caisse', 'type': 'groupe', 'membres': 3, 'destinataires': 2}).detailGroupe, 'part à 2 personnes');
      expect(DestinataireMsg.depuis({'cle': 'u:U2', 'nom': 'Koffi', 'type': 'collegue'}).groupe, isFalse);
    });

    test('heure du serveur affichée telle quelle (« HH:mm » le jour même, sinon « jj/mm HH:mm »)', () {
      final n = DateTime(2026, 12, 21, 18, 0);
      expect(heureAffichee('2026-12-21 09:05:59', maintenant: n), '09:05');
      expect(heureAffichee('2026-12-20 23:59:00', maintenant: n), '20/12 23:59');
      expect(heureAffichee('', maintenant: n), '');
    });

    test('profil : durée 0 à 600 gardée, hors bornes 45 ; version absente = 0 (mode compatible)', () {
      expect(ProfilMessagerie.depuis({'moi': 'U1', 'duree': 0}).duree, 0);
      expect(ProfilMessagerie.depuis({'moi': 'U1', 'duree': 600}).duree, 600);
      expect(ProfilMessagerie.depuis({'moi': 'U1', 'duree': 601}).duree, 45);
      expect(ProfilMessagerie.depuis({'moi': 'U1'}).version, 0);
      expect(ProfilMessagerie.depuis({'moi': 'U1', 'version': 1}).version, 1);
    });

    test('alerte : « Awa : nouveau message », « Awa : 3 nouveaux messages », extrait seulement si le serveur l\'envoie', () {
      expect(const AlerteMsg(numero: 1, avec: 'U2', nom: 'Awa', nombre: 1).texte, 'Awa : nouveau message');
      expect(const AlerteMsg(numero: 1, avec: 'U2', nom: 'Awa', nombre: 3).texte, 'Awa : 3 nouveaux messages');
      expect(const AlerteMsg(numero: 1, avec: 'U2', nom: 'Awa', nombre: 1, extrait: 'Il reste du…').texte, 'Awa : Il reste du…');
    });
  });

  group('stockage chiffré (non envoyés et brouillons seulement)', () {
    late CoffreMemoire coffre;
    late StockageMessagerie st;
    final m = MessageNonEnvoye(ref: 'MSG-1', cle: 'u:U2', nom: 'Koffi', texte: 'texte fictif', saisieLe: DateTime(2026, 12, 21, 10));
    setUp(() {
      coffre = CoffreMemoire();
      st = StockageMessagerie(coffre: coffre);
    });

    Future<void> ecrire() => withClock(Clock.fixed(DateTime(2026, 12, 21, 11)),
        () => st.ecrire(serveur: 'http://srv.test/prestige/api/v1/', compte: 'U1', officine: 'OFF-A', d: DonneesMessagerie(file: [m], brouillons: {'u:U3': (texte: 'brouillon', le: DateTime(2026, 12, 21, 10))})));

    test('relu pour le même compte, le même serveur et la même officine ; une seule entrée', () async {
      await ecrire();
      expect(coffre.valeurs.keys, [StockageMessagerie.cle]);
      final d = await withClock(Clock.fixed(DateTime(2026, 12, 22)), () => st.lire(serveur: 'http://SRV.test/prestige/api/v1', compte: 'U1', officine: 'off-a'));
      expect(d.file.single.ref, 'MSG-1');
      expect(d.brouillons['u:U3']!.texte, 'brouillon');
    });

    for (final cas in [
      ('autre compte', 'http://srv.test/prestige/api/v1', 'U9', 'OFF-A'),
      ('autre serveur', 'http://autre.test/prestige/api/v1', 'U1', 'OFF-A'),
      ('autre officine', 'http://srv.test/prestige/api/v1', 'U1', 'OFF-B'),
    ]) {
      test('${cas.$1} : rien n\'est rendu et tout est effacé (jamais envoyé ailleurs)', () async {
        await ecrire();
        final d = await withClock(Clock.fixed(DateTime(2026, 12, 22)), () => st.lire(serveur: cas.$2, compte: cas.$3, officine: cas.$4));
        expect(d.vide, isTrue);
        expect(coffre.valeurs, isEmpty);
      });
    }

    test('après 30 jours : retirés (et l\'entrée réécrite sans eux)', () async {
      await ecrire();
      final d = await withClock(Clock.fixed(DateTime(2027, 1, 21)), () => st.lire(serveur: 'http://srv.test/prestige/api/v1', compte: 'U1', officine: 'OFF-A'));
      expect(d.vide, isTrue);
      expect(coffre.valeurs, isEmpty);
      await ecrire();
      final d2 = await withClock(Clock.fixed(DateTime(2027, 1, 19)), () => st.lire(serveur: 'http://srv.test/prestige/api/v1', compte: 'U1', officine: 'OFF-A'));
      expect(d2.file, hasLength(1), reason: '29 jours : gardé');
    });

    test('effacer : plus rien ; contenu illisible : effacé', () async {
      await ecrire();
      await st.effacer();
      expect(coffre.valeurs, isEmpty);
      coffre.valeurs[StockageMessagerie.cle] = '{pas du json';
      expect((await st.lire(serveur: 's', compte: 'U1')).vide, isTrue);
      expect(coffre.valeurs, isEmpty);
    });

    test('le JSON gardé porte le compte et le serveur, et la clé X-Client-Ref fixée à la saisie', () async {
      await ecrire();
      final j = jsonDecode(coffre.valeurs[StockageMessagerie.cle]!) as Map;
      expect(j['compte'], 'U1');
      expect(j['serveur'], 'http://srv.test/prestige/api/v1');
      expect((j['file'] as List).single['ref'], 'MSG-1');
    });
  });

  test('nouvelle clé X-Client-Ref : unique à chaque saisie', () {
    final refs = {for (var i = 0; i < 1000; i++) MessagerieService.nouvelleRef()};
    expect(refs, hasLength(1000));
    expect(refs.every((r) => r.startsWith('MSG-') && r.length <= 64), isTrue);
  });
}
