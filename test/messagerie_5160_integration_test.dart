// INTÉGRATION — Prestige Mobile V3 5.16.0 : la messagerie (MessagerieApi, MessagerieService, vrai client Dio de
// l'application, intercepteurs de session) contre un faux serveur HTTP LOCAL qui reproduit le code serveur lu le
// 21/12/2026 (test/outils/faux_serveur_messagerie.dart) :
//  - mode compatible : jamais `a-signaler` (le toast du poste web n'est jamais volé) ; pastille = somme des `nonLus` de
//    `conversations` = lignes non lues du serveur, sur 2 000 opérations tirées au hasard (graine fixe) ;
//  - nouveaux messages détectés d'un tour à l'autre (pas d'alerte au premier tour) ;
//  - session absente (200 `deconnecte:true`) : jamais un succès, traitée comme un 401 (reconnexion silencieuse puis
//    requête rejouée ; sinon interrogation arrêtée) ;
//  - envoi : à une personne, à un groupe (membre inactif, expéditeur membre), refus `success:false` (message tel
//    quel), X-Client-Ref envoyé et gardé au renvoi, échec réseau → « Non envoyé » gardé chiffré, JAMAIS renvoyé tout
//    seul ; `lus` limité aux messages affichés ; fil de 500 derniers ;
//  - serveur version ≥ 1 (faux lot S1) : détection et bascule (a-signaler?canal=mobile, fil par pages, renvoi
//    automatique avec la même clé, un seul message) ; capacités `messagerie` / `messagerieVersion` lues ;
//  - serveur sans messagerie (404) : absente, rien ne plante ; aucun texte de message dans le journal du terminal.
// Données fictives uniquement (noms inventés).
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/messagerie/messagerie_api.dart';
import 'package:prestige_vente_app/messagerie/messagerie_service.dart';
import 'package:prestige_vente_app/messagerie/messagerie_stockage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_messagerie.dart';
import 'outils/faux_serveur_prestige.dart';

const _awa = FauxServeurMessagerie.moi;
const _koffi = 'U-koffi';
const _ines = 'U-ines';
const _yao = 'U-yao';

class _Banc {
  final FauxServeurPrestige s;
  final FauxServeurMessagerie m;
  final ApiService api;
  final MessagerieService svc;
  final CoffreMemoire coffre;
  _Banc(this.s, this.m, this.api, this.svc, this.coffre);

  List<RequeteRecue> sur(String route) => s.recues.where((r) => r.chemin.endsWith('/messages-internes/$route')).toList();
}

Future<_Banc> _banc({void Function(FauxServeurMessagerie m)? preparer, bool demarrer = true}) async {
  final s = FauxServeurPrestige();
  final m = FauxServeurMessagerie(s);
  m.collegue(_koffi, 'Koffi Exemple');
  m.collegue(_ines, 'Inès Fictive');
  m.collegue(_yao, 'Yao Inactif', actif: false);
  preparer?.call(m);
  await s.demarrer();
  addTearDown(s.arreter);
  await DioClient.cookieJar.deleteAll();
  addTearDown(DioClient.cookieJar.deleteAll);
  final api = ApiService(baseUrl: s.base);
  expect(await api.login(DonneesFictives.login, DonneesFictives.motDePasse), isNotNull);
  final coffre = CoffreMemoire();
  final svc = MessagerieService(stockage: StockageMessagerie(coffre: coffre))..activee = true;
  addTearDown(svc.reinitialiserPourTests);
  if (demarrer) await svc.demarrer(dio: () => api.dio, serveur: s.base, compte: _awa);
  return _Banc(s, m, api, svc, coffre);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late JournalTerminal journal;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UtilisateurSession.id = null;
    SessionExpiree.instance = SessionExpiree();
    RoutesAppVente.vider();
    MessagerieService.intervalle = const Duration(hours: 1); // tours pilotés par le test
    final prev = JournalTerminal.instance;
    journal = JournalTerminal(store: MemoryJournalStore());
    JournalTerminal.instance = journal;
    addTearDown(() => JournalTerminal.instance = prev);
  });
  tearDown(() => MessagerieService.intervalle = const Duration(seconds: 15));

  test('serveur sans messagerie (404 sur profil) : absente, entrée masquée, aucune autre requête, rien ne plante', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) => m.absente = true);
      expect(b.svc.etat, EtatMessagerie.absente);
      expect(b.svc.disponible, isFalse);
      await b.svc.rafraichir();
      expect(b.m.appels, ['GET profil'], reason: 'plus rien après le 404');
    });
  });

  test('profil lu : disponible ; premier tour = pastille seule ; nouveau message → une alerte (sans le texte)', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) {
        m.deposer(_koffi, 'u:$_awa', 'Il reste du sirop fictif en réserve ?');
        m.deposer(_ines, 'u:$_awa', 'Bonjour');
      });
      expect(b.svc.disponible, isTrue);
      expect(b.svc.profil!.moi, _awa);
      expect(b.svc.modeCompatible, isTrue);
      expect(b.svc.nonLus.value, 2);
      expect(b.svc.alertes.value, isEmpty, reason: 'pas d\'alerte pour les messages déjà là à la connexion');
      b.m.deposer(_koffi, 'u:$_awa', 'Second message fictif');
      b.m.deposer(_koffi, 'u:$_awa', 'Troisième message fictif');
      await b.svc.rafraichir();
      expect(b.svc.nonLus.value, 4);
      final a = b.svc.alertes.value.single;
      expect((a.avec, a.nom, a.nombre), (_koffi, 'Koffi Exemple', 2));
      expect(a.texte, 'Koffi Exemple : 2 nouveaux messages');
      // Jamais a-signaler en mode compatible : le toast du poste n'est pas volé.
      expect(b.m.appels.where((x) => x.contains('a-signaler')), isEmpty);
      expect(b.m.dest.every((d) => d.signaleLe == null), isTrue);
    });
  });

  test('pastille = somme des nonLus = lignes non lues du serveur : 2 000 opérations au hasard (graine 5160), jamais négative', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) {
        m.groupe('G1', 'Caisse', [_awa, _koffi, _ines, _yao]);
        m.groupe('G2', 'Réserve', [_koffi, _ines]);
      });
      final r = Random(5160);
      final autres = [_koffi, _ines];
      var verifs = 0;
      for (var i = 0; i < 2000; i++) {
        final x = r.nextInt(10);
        if (x < 4) {
          b.m.deposer(autres[r.nextInt(2)], 'u:$_awa', 'm$i');
        } else if (x < 6) {
          b.m.deposer(autres[r.nextInt(2)], 'g:G1', 'g$i');
        } else if (x < 7) {
          b.m.deposer(_awa, r.nextBool() ? 'u:$_koffi' : 'g:G1', 'e$i');
        } else if (x < 8) {
          b.m.deposer(_koffi, 'g:G2', 'hors$i'); // groupe dont Awa n'est pas membre
        } else if (x < 9) {
          // Lecture partielle par ids (comme l'écran : seulement des messages affichés).
          final avec = autres[r.nextInt(2)];
          final f = b.m.fil(_awa, avec)['data'] as List;
          final nonLus = [for (final l in f) if (l['sens'] == 'recu' && l['lu'] == false) l['id'] as String];
          final ids = [for (final id in nonLus) if (r.nextBool()) id];
          if (r.nextInt(5) == 0) {
            await b.svc.marquerLus(avec, ids);
          } else {
            b.m.lus(_awa, avec, ids);
          }
        }
        if (i % 20 == 19) {
          await b.svc.rafraichir();
          final somme = b.svc.conversations.fold<int>(0, (s, c) => s + c.nonLus);
          expect(b.svc.nonLus.value, b.m.nonLusDe(_awa), reason: 'opération $i');
          expect(somme, b.svc.nonLus.value, reason: 'somme des conversations, opération $i');
          expect(b.svc.conversations.every((c) => c.nonLus >= 0), isTrue);
          verifs++;
        }
      }
      expect(verifs, 100);
      expect(b.m.appels.where((x) => x.contains('a-signaler')), isEmpty);
    });
  });

  test('session absente (200 deconnecte:true) : jamais un succès ; sans reconnexion possible, interrogation arrêtée', () async {
    await avecVraiHttp(() async {
      final b = await _banc();
      expect(b.svc.disponible, isTrue);
      b.m.deconnecte = true;
      final r = await b.svc.api!.conversations();
      expect(r, isA<MsgSessionAbsente>());
      await b.svc.rafraichir();
      expect(b.svc.etat, EtatMessagerie.sessionAbsente);
      expect(b.svc.disponible, isFalse, reason: 'entrée et bandeau retirés');
      final n = b.m.appels.length;
      await b.svc.rafraichir();
      expect(b.m.appels.length, n, reason: 'plus aucune interrogation jusqu\'à la connexion suivante');
    });
  });

  test('session absente : même traitement qu\'un 401 — reconnexion silencieuse, requête rejouée une fois, succès', () async {
    await avecVraiHttp(() async {
      final b = await _banc();
      b.m.deposer(_koffi, 'u:$_awa', 'fictif');
      b.m.sessionsDeconnectees.add(b.s.derniereSession!);
      final s = SessionExpiree.instance;
      var versConnexion = 0;
      s.connecte = () => true;
      s.reconnecter = () async => await b.api.login(DonneesFictives.login, DonneesFictives.motDePasse) != null;
      s.versConnexion = (_) => versConnexion++;
      await b.svc.rafraichir();
      expect(s.reconnexions, 1);
      expect(s.rejouees, 1);
      expect(versConnexion, 0);
      expect(b.svc.etat, EtatMessagerie.disponible);
      expect(b.svc.nonLus.value, 1);
      // Reconnexion impossible : retour à la connexion (comme un 401), interrogation arrêtée.
      b.m.deconnecte = true;
      s.reconnecter = () async => false;
      await b.svc.rafraichir();
      expect(versConnexion, 1);
      expect(b.svc.etat, EtatMessagerie.sessionAbsente);
    });
  });

  test('envoi à une personne : X-Client-Ref envoyé, expéditeur jamais envoyé (celui de la session)', () async {
    await avecVraiHttp(() async {
      final b = await _banc();
      final r = await b.svc.envoyer(cle: 'u:$_koffi', nom: 'Koffi Exemple', texte: '  Bonjour 👍  ');
      expect(r, isA<EnvoiAccepte>().having((e) => e.destinataires, 'destinataires', 1));
      final req = b.sur('envoyer').single;
      expect(req.clientRef, startsWith('MSG-'));
      expect(req.json.keys.toSet(), {'destinataire', 'texte'}, reason: 'aucun expéditeur dans le corps');
      expect(b.m.messages.single.expediteur, _awa);
      expect(b.m.messages.single.texte, 'Bonjour 👍', reason: 'bords retirés par le serveur');
      expect(b.coffre.valeurs, isEmpty, reason: 'rien de gardé sur l\'appareil après un envoi accepté');
    });
  });

  test('envoi à un groupe : membres actifs, sans l\'expéditeur ni l\'inactif ; groupe supprimé : message du serveur tel quel', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) => m.groupe('G1', 'Caisse', [_awa, _koffi, _ines, _yao]));
      final r = await b.svc.envoyer(cle: 'g:G1', nom: 'Groupe Caisse', texte: 'Inventaire fictif à 18 h');
      expect(r, isA<EnvoiAccepte>().having((e) => e.destinataires, 'n', 2).having((e) => e.groupe, 'groupe', 'Caisse'));
      expect(b.m.dest.map((d) => d.destinataire).toSet(), {_koffi, _ines});
      b.m.groupes.remove('G1');
      final r2 = await b.svc.envoyer(cle: 'g:G1', nom: 'Groupe Caisse', texte: 'Encore');
      expect(r2, isA<EnvoiRefuse>().having((e) => e.message, 'message', 'Ce groupe n\'existe plus.'));
      expect(b.svc.tousNonEnvoyes, isEmpty, reason: 'un refus ne reste pas dans la file');
      // Refus local (vide, trop long) : aucune requête.
      final n = b.sur('envoyer').length;
      expect(await b.svc.envoyer(cle: 'u:$_koffi', nom: 'K', texte: '   '), isA<EnvoiRefuse>());
      expect(await b.svc.envoyer(cle: 'u:$_koffi', nom: 'K', texte: 'x' * 1001), isA<EnvoiRefuse>());
      expect(b.sur('envoyer'), hasLength(n));
    });
  });

  test('échec réseau pendant l\'envoi (mode compatible) : « Non envoyé » gardé chiffré, jamais renvoyé tout seul ; '
      'renvoi manuel avec la MÊME clé', () async {
    await avecVraiHttp(() async {
      final b = await _banc();
      b.m.envoiCoupe = true;
      final r = await b.svc.envoyer(cle: 'u:$_koffi', nom: 'Koffi Exemple', texte: 'Message fictif coupé');
      expect(r, isA<EnvoiNonEnvoye>());
      final m = (r as EnvoiNonEnvoye).message;
      expect(m.auto, isFalse, reason: 'serveur sans anti-doublon : pas d\'envoi automatique');
      expect(b.svc.nonEnvoyes('u:$_koffi').single.ref, m.ref);
      expect(b.coffre.valeurs[StockageMessagerie.cle], contains(m.ref));
      b.m.envoiCoupe = false;
      for (var i = 0; i < 3; i++) {
        await b.svc.rafraichir();
      }
      expect(b.sur('envoyer'), hasLength(1), reason: 'aucun renvoi automatique');
      final r2 = await b.svc.envoyer(cle: m.cle, nom: m.nom, texte: m.texte, ref: m.ref);
      expect(r2, isA<EnvoiAccepte>());
      expect(b.sur('envoyer').map((q) => q.clientRef).toSet(), {m.ref}, reason: 'même clé au renvoi');
      expect(b.svc.tousNonEnvoyes, isEmpty);
      expect(b.coffre.valeurs, isEmpty);
    });
  });

  test('lus : seulement les ids affichés ; un message arrivé après reste non lu ; pastille = réponse du serveur', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) {
        for (var i = 0; i < 3; i++) {
          m.deposer(_koffi, 'u:$_awa', 'fictif $i');
        }
      });
      final f = await b.svc.lireFil(_koffi);
      final ids = [for (final x in (f as MsgOk<PageFil>).valeur.messages) x.id];
      b.m.deposer(_koffi, 'u:$_awa', 'arrivé après l\'affichage');
      await b.svc.marquerLus(_koffi, ids.take(2).toList());
      expect(b.sur('lus').single.json, {'avec': _koffi, 'ids': ids.take(2).toList()});
      expect(b.m.nonLusDe(_awa), 2);
      expect(b.svc.nonLus.value, 2);
    });
  });

  test('fil : les 500 derniers (sur 520), du plus ancien au plus récent ; « Lu » lu sur le serveur', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) {
        final t0 = DateTime(2026, 12, 21, 8);
        for (var i = 0; i < 520; i++) {
          m.deposer(i.isEven ? _koffi : _awa, i.isEven ? 'u:$_awa' : 'u:$_koffi', 'n°$i', quand: t0.add(Duration(seconds: i)));
        }
      });
      final f = (await b.svc.lireFil(_koffi)) as MsgOk<PageFil>;
      expect(f.valeur.messages, hasLength(500));
      expect(f.valeur.messages.first.texte, 'n°20');
      expect(f.valeur.messages.last.texte, 'n°519');
      expect(b.sur('fil').single.query, {'avec': _koffi}, reason: 'serveur actuel : ni limite ni avant');
    });
  });

  test('serveur version ≥ 1 (faux lot S1) : bascule — a-signaler?canal=mobile (toast du poste intact), fil par pages, '
      'renvoi automatique avec la même clé (un seul message)', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) => m.version = 1);
      expect(b.svc.version, 1);
      expect(b.svc.modeCompatible, isFalse);
      final quand = DateTime(2026, 12, 21, 9);
      for (var i = 0; i < 120; i++) {
        b.m.deposer(_koffi, 'u:$_awa', 'p$i', quand: quand.add(Duration(seconds: i)));
      }
      await b.svc.rafraichir();
      expect(b.m.appels, contains('GET a-signaler'));
      expect(b.sur('a-signaler').last.query, {'canal': 'mobile'});
      expect(b.m.dest.every((d) => d.signaleLe == null), isTrue, reason: 'le toast du poste n\'est pas volé');
      // 20 messages signalés par tour (comme le serveur) ; un seul bandeau pour Koffi, avec l'extrait du dernier.
      final a = b.svc.alertes.value.single;
      expect((a.nombre, a.extrait), (20, 'p19'));
      // Fil par pages de 50.
      final p1 = (await b.svc.lireFil(_koffi)) as MsgOk<PageFil>;
      expect(p1.valeur.messages.map((x) => x.texte).first, 'p70');
      expect(p1.valeur.complet, isFalse);
      final p2 = (await b.svc.lireFil(_koffi, avant: p1.valeur.messages.first.id)) as MsgOk<PageFil>;
      expect(p2.valeur.messages.last.texte, 'p69');
      expect(b.sur('fil').last.query, {'avec': _koffi, 'limite': '50', 'avant': p1.valeur.messages.first.id});
      // Échec réseau : « En attente d'envoi », renvoyé tout seul au tour suivant, une seule fois.
      b.m.envoiCoupe = true;
      final r = await b.svc.envoyer(cle: 'u:$_koffi', nom: 'Koffi Exemple', texte: 'hors réseau');
      expect((r as EnvoiNonEnvoye).message.auto, isTrue);
      b.m.envoiCoupe = false;
      await b.svc.rafraichir();
      await b.svc.rafraichir();
      expect(b.svc.tousNonEnvoyes, isEmpty);
      expect(b.m.messages.where((x) => x.texte == 'hors réseau'), hasLength(1));
      expect(b.sur('envoyer').map((q) => q.clientRef).toSet(), {r.message.ref});
    });
  });

  test('capacités : `messagerie:false` → absente sans lire le profil ; `messagerieVersion:1` → bascule', () async {
    await avecVraiHttp(() async {
      final b = await _banc(demarrer: false);
      AnnonceMessagerie.noter(b.s.base, {'messagerie': false});
      await b.svc.demarrer(dio: () => b.api.dio, serveur: b.s.base, compte: _awa);
      expect(b.svc.etat, EtatMessagerie.absente);
      expect(b.m.appels, isEmpty);
      b.svc.arreter();
      AnnonceMessagerie.noter(b.s.base, {'messagerie': true, 'messagerieVersion': 1});
      await b.svc.demarrer(dio: () => b.api.dio, serveur: b.s.base, compte: _awa);
      expect(b.svc.version, 1);
      AnnonceMessagerie.noter(b.s.base, {'autre': 1});
      expect(AnnonceMessagerie.pour(b.s.base).annoncee, isNull, reason: 'pas d\'annonce : le profil décide');
    });
  });

  test('aucun texte de message dans le journal du terminal (envois, refus, échecs, lectures)', () async {
    await avecVraiHttp(() async {
      final b = await _banc(preparer: (m) => m.deposer(_koffi, 'u:$_awa', 'SECRET-RECU-7781'));
      await b.svc.envoyer(cle: 'u:$_koffi', nom: 'K', texte: 'SECRET-ENVOYE-4410');
      b.m.envoiCoupe = true;
      await b.svc.envoyer(cle: 'u:$_koffi', nom: 'K', texte: 'SECRET-COUPE-9902');
      await b.svc.envoyer(cle: 'u:inconnu', nom: 'K', texte: 'SECRET-REFUS-1203');
      await b.svc.lireFil(_koffi);
      final tout = (await journal.lire()).map((e) => e.toJson().toString()).join('\n');
      for (final s in ['SECRET-RECU', 'SECRET-ENVOYE', 'SECRET-COUPE', 'SECRET-REFUS']) {
        expect(tout, isNot(contains(s)));
      }
    });
  });
}
