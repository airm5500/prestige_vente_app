// Prestige Pointage — UNITAIRES (sans serveur) :
//  - identité d'une ancienne borne : format écrit par 1.0.0 à 1.4.1 relu (secret décodé) ; incomplète → null ;
//    toString sans secret ; coffre sécurisé : relu à l'identique, rien dans les préférences, effacé ;
//  - messages des états (textes demandés) ; écart d'horloge et heure du serveur ;
//  - corps multipart de la photo (format exact) ; en-têtes signés : date strictement croissante, signature recalculée ;
//  - 1.4.2 : migration d'une ancienne borne sans réseau (file et identité gardées, rien supprimé), usage « borne » sans
//    identité remis à « employe », texte du bandeau. (Remplace le groupe « 72 h » : alerte des 60 h et bandeau de la
//    borne, supprimés avec l'écran de la borne de Prestige Pointage ; la borne de Prestige Mobile est inchangée.)
//  - Prestige Mobile 4.10.0 : bouton « Pointer » et tuile de l'accueil seulement si Prestige Pointage est installée.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/accueil/accueil_menus.dart';
import 'package:prestige_vente_app/prestigepointage/client_borne.dart';
import 'package:prestige_vente_app/prestigepointage/ancienne_borne.dart';
import 'package:prestige_vente_app/prestigepointage/identite_borne.dart';
import 'package:prestige_vente_app/prestigepointage/lanceur_pointage.dart';
import 'package:prestige_vente_app/prestigepointage/mode_pointage.dart';
import 'package:prestige_vente_app/prestigepointage/pointage_app.dart';
import 'package:prestige_vente_app/prestigepointage/signature_borne.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';
import 'package:prestige_vente_app/rh/rh_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _emp = 'AB' * 32;
final _secret = List<int>.generate(32, (i) => i * 5 + 1);

IdentiteBorne _identite() => IdentiteBorne(borneId: 'BORNE-0001-UNITE', secret: _secret, empreinte: _emp, nom: 'Borne entrée', serveur: 'http://192.0.2.10:8080/prestige/api/v1');

/// Aucun réseau : chaque appel échoue comme un serveur injoignable.
class _SansReseau implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async =>
      throw DioException(requestOptions: o, type: DioExceptionType.connectionError);
  @override
  void close({bool force = false}) {}
}

/// File SQLite illisible (base occupée…) tant que [panne].
class _StoreEnPanne extends MemoryRhStore {
  bool panne = false;
  @override
  Future<List<PointageBadge>> pointages() async => panne ? throw StateError('base occupée') : super.pointages();
}

ClientBorne _client(IdentiteBorne i) => ClientBorne(i, dio: Dio()..httpClientAdapter = _SansReseau());

void main() {
  group('identité de la borne', () {
    test('identité écrite par 1.0.0 à 1.4.1 relue ; secret décodé (32 octets, « = » toléré) ; incomplète → null', () async {
      final b64 = base64Url.encode(_secret);
      const c = CoffreBorneSecurise();
      for (final sec in [b64, b64.replaceAll('=', '')]) {
        FlutterSecureStorage.setMockInitialValues({
          CoffreBorneSecurise.cle:
              jsonEncode({'v': 1, 'borneId': 'B-1', 'secret': sec, 'empreinte': _emp, 'nom': 'Borne', 'serveur': 'http://x', 'creeLe': '2026-10-26T08:00:00.000'}),
        });
        final i = (await c.lire())!;
        expect(i.secret, _secret);
        expect(i.empreinte, _emp.toLowerCase(), reason: 'empreinte en minuscules (le serveur compare sans la casse)');
        expect(i.creeLe, DateTime(2026, 10, 26, 8));
      }
      for (final incomplet in [
        {'borneId': 'B-1', 'secret': 'court'},
        {'secret': b64},
        {'borneId': 'B-1'},
      ]) {
        FlutterSecureStorage.setMockInitialValues({CoffreBorneSecurise.cle: jsonEncode(incomplet)});
        expect(await c.lire(), isNull, reason: '$incomplet');
      }
    });

    test('toString : ni le secret ni l\'empreinte', () {
      final s = _identite().toString();
      expect(s, isNot(contains(base64Url.encode(_secret).substring(0, 12))));
      expect(s, isNot(contains(_emp.toLowerCase())));
      expect(s, contains('Borne entrée'));
    });

    test('coffre sécurisé : relu à l\'identique, rien dans les préférences ; effacé', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      const c = CoffreBorneSecurise();
      expect(await c.lire(), isNull);
      await c.ecrire(_identite());
      final i = (await c.lire())!;
      expect([i.borneId, i.secret, i.empreinte, i.nom, i.serveur], [_identite().borneId, _secret, _emp.toLowerCase(), 'Borne entrée', _identite().serveur]);
      final p = await SharedPreferences.getInstance();
      expect([for (final k in p.getKeys()) '$k=${p.get(k)}'].join(), isNot(contains(base64Url.encode(_secret).substring(0, 12))));
      await c.effacer();
      expect(await c.lire(), isNull);
      await const FlutterSecureStorage().write(key: CoffreBorneSecurise.cle, value: '{illisible');
      expect(await c.lire(), isNull, reason: 'contenu illisible : enrôlement demandé, pas de plantage');
    });
  });

  group('messages', () {
    test('textes demandés pour chaque état ; en ligne : rien', () {
      expect(messageEtatBorne(EtatBorne.ok), isEmpty);
      expect(messageEtatBorne(EtatBorne.inconnu), isEmpty);
      expect(messageEtatBorne(EtatBorne.revoquee), startsWith('Appareil retiré : faites-le enrôler à nouveau'));
      expect(messageEtatBorne(EtatBorne.reseau), startsWith('Borne utilisable seulement sur le réseau de l\'officine'));
      expect(messageEtatBorne(EtatBorne.serveurAncien), startsWith('Serveur à mettre à jour'));
      expect(messageEtatBorne(EtatBorne.horloge), startsWith('Heure du terminal incorrecte'));
      final h = messageEtatBorne(EtatBorne.horloge, ecart: const Duration(minutes: -9), heureServeur: DateTime(2026, 10, 26, 8, 5));
      expect(h, contains('écart de 9 min'));
      expect(h, contains('08:05'));
      expect(messageEtatBorne(EtatBorne.horloge, ecart: const Duration(hours: 3)), contains('3 h'));
      for (final e in EtatBorne.values.where((e) => e != EtatBorne.ok && e != EtatBorne.inconnu)) {
        expect(messageEtatBorne(e), isNotEmpty, reason: '$e');
      }
    });
  });

  group('requête signée', () {
    test('photo : multipart exact (champ photo JPEG puis prise), Content-Type avec la frontière', () {
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 1, 2, 3, 0xFF, 0xD9]);
      final (type, octets) = ClientBorne.multipartPhoto(jpeg, '2026-10-26T08:02:00', frontiere: 'XYZ');
      expect(type, 'multipart/form-data; boundary=XYZ');
      final attendu = [
        ...utf8.encode('--XYZ\r\nContent-Disposition: form-data; name="photo"; filename="controle.jpg"\r\nContent-Type: image/jpeg\r\n\r\n'),
        ...jpeg,
        ...utf8.encode('\r\n--XYZ\r\nContent-Disposition: form-data; name="prise"\r\n\r\n2026-10-26T08:02:00\r\n--XYZ--\r\n'),
      ];
      expect(octets, attendu);
      final (t2, _) = ClientBorne.multipartPhoto(jpeg, 'x');
      expect(t2, matches(RegExp(r'^multipart/form-data; boundary=PrestigePointage[0-9a-f]{16}$')));
    });

    test('en-têtes : date UTC strictement croissante (même milliseconde), signature = chaîne du serveur', () {
      final t = DateTime.utc(2026, 10, 26, 7, 30, 0, 123);
      final c = ClientBorne(_identite(), maintenant: () => t);
      final u = Uri.parse('http://192.0.2.10:8080/prestige/api/v1/borne-pointage/empreintes?format=SUNMI_A400_RAW&depuis=2026-10-26T08%3A00%3A00');
      final a = c.entetes('GET', u, const []);
      final b = c.entetes('GET', u, const []);
      expect(a['X-Borne-Date'], '2026-10-26T07:30:00.123Z');
      expect(b['X-Borne-Date'], '2026-10-26T07:30:00.124Z', reason: 'jamais deux fois la même signature (rejeu)');
      expect(a['X-Borne'], 'BORNE-0001-UNITE');
      expect(a['X-Borne-Empreinte'], _emp.toLowerCase());
      final chaine = SignatureBorne.chaine('GET', '/prestige/api/v1/borne-pointage/empreintes?format=SUNMI_A400_RAW&depuis=2026-10-26T08%3A00%3A00',
          '2026-10-26T07:30:00.123Z', _emp.toLowerCase(), const []);
      expect(a['X-Borne-Signature'], SignatureBorne.signer(_secret, chaine));
      expect(a.values.join(), isNot(contains(base64Url.encode(_secret).replaceAll('=', ''))));
    });

    test('sans réseau : hors ligne (le pointage reste en file) ; routes de gestion : 404 sans appel', () async {
      final c = _client(_identite());
      expect(await c.moi(), isNull);
      expect(c.etat, EtatBorne.horsLigne);
      expect(c.horsLigne, isTrue);
      expect((await c.get('/rh/presence')).status, 404);
      expect((await c.post('/rh/employes', const {})).status, 404);
    });
  });

  group('1.4.2 : migration d\'une ancienne borne (sans réseau)', () {
    PointageBadge p(String id, {StatutPointageBadge s = StatutPointageBadge.enAttente}) =>
        PointageBadge(id: id, employeId: 'E1', employeNom: 'Awa', lu: DateTime(2026, 12, 2, 8), sens: SensPointage.entree, motif: 'Badge terminal', statut: s);

    test('file non vide et serveur injoignable : file, identité et usage gardés ; rien de supprimé', () async {
      SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne});
      final store = MemoryRhStore();
      for (final x in [p('aaaaaaaa-1'), p('aaaaaaaa-2'), p('aaaaaaaa-3', s: StatutPointageBadge.envoye)]) {
        await store.enregistrer(x);
      }
      final coffre = CoffreBorneMemoire(_identite());
      final m = AncienneBorne(coffre: coffre, store: store, client: _client, intervalle: const Duration(hours: 1));
      await m.charger();
      expect(m.enAttente, 2, reason: 'seuls les pointages en attente comptent');
      await m.essayer();
      expect(m.enAttente, 2);
      expect(m.terminee, isFalse);
      expect(await coffre.lire(), isNotNull, reason: 'identité gardée pour l\'envoi');
      expect(await ModePointage.lire(), ModePointage.borne);
      expect(await store.pointages(), hasLength(3), reason: 'aucun pointage supprimé');
      m.dispose();
    });

    test('file vide : identité effacée, usage remis à « employe » ; usage « borne » sans identité : remis à « employe »', () async {
      SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne});
      final store = MemoryRhStore();
      await store.enregistrer(p('aaaaaaaa-9', s: StatutPointageBadge.envoye));
      final coffre = CoffreBorneMemoire(_identite());
      final m = AncienneBorne(coffre: coffre, store: store, client: _client);
      await m.charger();
      for (var i = 0; i < 20 && !m.terminee; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(m.terminee, isTrue);
      expect(await coffre.lire(), isNull);
      expect(await ModePointage.lire(), ModePointage.employe);
      expect(await store.pointages(), hasLength(1), reason: 'historique gardé');
      m.dispose();

      SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne});
      final store2 = MemoryRhStore();
      await store2.enregistrer(p('aaaaaaaa-8'));
      final m2 = AncienneBorne(coffre: CoffreBorneMemoire(), store: store2, client: _client);
      await m2.charger();
      expect(m2.terminee, isTrue);
      expect(m2.enAttente, 0, reason: 'sans identité : rien à envoyer, aucun bandeau');
      expect(await ModePointage.lire(), ModePointage.employe);
      expect(await store2.pointages(), hasLength(1), reason: 'file gardée sur l\'appareil (rien supprimé)');
      m2.dispose();
    });

    test('file illisible (base occupée) : rien effacé ; relue au nouvel essai puis migration', () async {
      SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne});
      final store = _StoreEnPanne()..panne = true;
      await store.enregistrer(p('aaaaaaaa-7', s: StatutPointageBadge.envoye));
      final coffre = CoffreBorneMemoire(_identite());
      final m = AncienneBorne(coffre: coffre, store: store, client: _client, intervalle: const Duration(hours: 1));
      await m.charger();
      await m.essayer();
      expect(m.terminee, isFalse);
      expect(await coffre.lire(), isNotNull, reason: 'jamais effacée sans avoir lu la file');
      store.panne = false;
      await m.essayer();
      expect(m.terminee, isTrue);
      expect(await coffre.lire(), isNull);
      m.dispose();
    });

    test('installation neuve : aucune préférence écrite', () async {
      SharedPreferences.setMockInitialValues({});
      final m = AncienneBorne(coffre: CoffreBorneMemoire(), store: MemoryRhStore(), client: _client);
      await m.charger();
      expect(m.terminee, isTrue);
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      m.dispose();
    });

    // 1.4.3 : effacement des empreintes et de la copie des employés de l'ancienne borne.
    test('1.4.3 : empreintes et employés effacés avant l\'envoi (file intacte) ; installation neuve : rien', () async {
      SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne, AncienneBorne.prefPartageEmpreintes: '{}'});
      final store = MemoryRhStore();
      await store.remplacerEmployes(const [EmployeRh(id: 'E1', nom: 'FICTIF')], DateTime(2026, 12, 2));
      await store.enregistrer(p('aaaaaaaa-5'));
      var effacements = 0;
      final m = AncienneBorne(
          coffre: CoffreBorneMemoire(_identite()), store: store, client: _client, intervalle: const Duration(hours: 1), effacerEmpreintes: () async => effacements++);
      await m.charger();
      expect(effacements, 1);
      expect(await store.employes(), isEmpty);
      expect((await SharedPreferences.getInstance()).getKeys(), isNot(contains(AncienneBorne.prefPartageEmpreintes)));
      expect((await SharedPreferences.getInstance()).getKeys(), isNot(contains(AncienneBorne.prefNettoyage)));
      expect(m.enAttente, 1, reason: 'file intacte (envoi impossible ici)');
      expect(await m.nettoyer(ancienneBorne: true), isTrue, reason: 'idempotent : rien à effacer, sans erreur');
      m.dispose();

      SharedPreferences.setMockInitialValues({});
      var neuve = 0;
      final n = AncienneBorne(coffre: CoffreBorneMemoire(), store: MemoryRhStore(), client: _client, effacerEmpreintes: () async => neuve++);
      await n.charger();
      expect(neuve, 0, reason: 'installation neuve : rien');
      expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      n.dispose();
    });

    test('1.4.3 : échec d\'effacement → réessayé au lancement suivant (même redevenu « employe »), sans bloquer', () async {
      SharedPreferences.setMockInitialValues({ModePointage.cle: ModePointage.borne});
      var essais = 0;
      Future<void> effacer() async {
        essais++;
        if (essais == 1) throw StateError('stockage indisponible');
      }

      final m = AncienneBorne(coffre: CoffreBorneMemoire(), store: MemoryRhStore(), client: _client, effacerEmpreintes: effacer);
      await m.charger();
      expect(m.terminee, isTrue, reason: 'jamais bloquant : l\'employé continue');
      expect(await ModePointage.lire(), ModePointage.employe);
      expect((await SharedPreferences.getInstance()).getBool(AncienneBorne.prefNettoyage), isTrue, reason: 'à refaire');
      m.dispose();
      // Lancement suivant : plus d'identité ni d'usage « borne », mais le nettoyage en attente est refait.
      final m2 = AncienneBorne(coffre: CoffreBorneMemoire(), store: MemoryRhStore(), client: _client, effacerEmpreintes: effacer);
      await m2.charger();
      expect(essais, 2);
      expect((await SharedPreferences.getInstance()).containsKey(AncienneBorne.prefNettoyage), isFalse);
      m2.dispose();
      // Lancement d'après : plus rien à faire.
      final m3 = AncienneBorne(coffre: CoffreBorneMemoire(), store: MemoryRhStore(), client: _client, effacerEmpreintes: effacer);
      await m3.charger();
      expect(essais, 2);
      m3.dispose();
    });

    testWidgets('bandeau : « N pointage(s) de l\'ancienne borne en attente d\'envoi »', (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: BandeauAncienneBorne(enAttente: 3))));
      expect(find.text('3 pointage(s) de l\'ancienne borne en attente d\'envoi'), findsOneWidget);
    });
  });

  group('Prestige Mobile 4.10.0 : « Pointer »', () {
    setUp(LanceurPointage.reinitialiser);
    tearDown(LanceurPointage.reinitialiser);

    testWidgets('bouton masqué tant que Prestige Pointage n\'est pas installée ; visible sinon ; ouvre l\'application', (t) async {
      var ouvertures = 0;
      LanceurPointage.detecteur = () async => false;
      LanceurPointage.ouvreur = () async {
        ouvertures++;
        return true;
      };
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: BoutonPointer(couleur: Colors.teal))));
      await t.pump();
      expect(find.byKey(const Key('bouton_pointer')), findsNothing);
      LanceurPointage.detecteur = () async => true;
      await LanceurPointage.detecter();
      await t.pump();
      expect(find.byKey(const Key('bouton_pointer')), findsOneWidget);
      await t.tap(find.byKey(const Key('bouton_pointer')));
      await t.pump();
      expect(ouvertures, 1);
    });

    testWidgets('canal absent : masqué ; désinstallée entre-temps : ouverture impossible : message, bouton masqué', (t) async {
      LanceurPointage.detecteur = () async => throw MissingPluginException('prestige/pointage');
      expect(await LanceurPointage.detecter(), isFalse, reason: 'canal natif absent : masqué');
      LanceurPointage.detecteur = () async => true;
      LanceurPointage.ouvreur = () async => false;
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: BoutonPointer(couleur: Colors.teal))));
      LanceurPointage.installee.value = true;
      await t.pump();
      expect(find.byKey(const Key('bouton_pointer')), findsOneWidget);
      LanceurPointage.detecteur = () async => false; // désinstallée entre-temps
      await t.tap(find.byKey(const Key('bouton_pointer')));
      await t.pump();
      await t.pump();
      expect(find.textContaining('Prestige Pointage n\'a pas pu être ouverte'), findsOneWidget);
      expect(find.byKey(const Key('bouton_pointer')), findsNothing);
    });

    test('tuile de l\'accueil : ajoutée au groupe Équipe seulement si installée ; hors des 23 menus', () {
      final f = {MenuFamille.equipe: <AccueilMenu>[], MenuFamille.ventes: <AccueilMenu>[]};
      expect(avecMenuPointage(f, installee: false), same(f));
      expect(avecMenuPointage(f, installee: true)[MenuFamille.equipe]!.single.id, 'prestige_pointage');
      expect(avecMenuPointage({MenuFamille.ventes: <AccueilMenu>[]}, installee: true)[MenuFamille.equipe]!.single, same(menuPrestigePointage));
      expect(LanceurPointage.paquet, 'com.dici.prestigepointage');
    });
  });
}
