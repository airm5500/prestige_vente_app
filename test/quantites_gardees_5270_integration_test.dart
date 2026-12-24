// INTÉGRATION (vrai client HTTP de la session, vrai AuthProvider, faux serveur Prestige) — Prestige Mobile V3 5.27.0 :
//  1. quantités « non enregistrées » gardées sur le téléphone (même coffre chiffré et même schéma que les explications
//     d'écart) avec leur auteur : restaurées après un arrêt de l'application (nouveau fournisseur, nouveau coffre lu),
//     jamais envoyées au démarrage, « Réessayer » de leur auteur seulement ; effacées dès qu'elles sont enregistrées
//     (200) ou remplacées ; purge (60 jours, autre serveur / officine) ; contrôle réception et livraisons aussi ;
//  2. saisie de Marie sur une ligne qui a une quantité non envoyée de Paul (ou d'auteur inconnu) : la ligne est signalée
//     (condition de la confirmation « Remplacer une saisie non envoyée ? ») ; après « Remplacer », la quantité de Marie
//     part sous SA session et remplace celle de Paul sur le téléphone ;
//  3. relecture du compte après un 409 sessionChangee : aucune requête ne part avec un identifiant vide ; la décision
//     de rejeu attend la fin de la relecture (même utilisateur → rejeu ; autre → pas de rejeu ; échec → pas de rejeu) ;
//  et rien dans le journal (ni quantité, ni identifiant de compte ou d'appareil).
// Données fictives.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/dio_client.dart';
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/commande.dart';
import 'package:prestige_vente_app/api/session_expiree.dart';
import 'package:prestige_vente_app/api/utilisateur_session.dart';
import 'package:prestige_vente_app/providers/auth_provider.dart';
import 'package:prestige_vente_app/providers/bl_control_provider.dart';
import 'package:prestige_vente_app/providers/delivery_control_provider.dart';
import 'package:prestige_vente_app/providers/quantites_gardees.dart';
import 'package:prestige_vente_app/providers/reception_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/reception/presence_bl.dart';
import 'package:prestige_vente_app/services/identifiants_securises.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'outils/faux_serveur_prestige.dart';

const _paul = DonneesFictives.login;
const _mdpPaul = DonneesFictives.motDePasse;
const _marie = DonneesFictives.admin;
const _mdpMarie = DonneesFictives.motDePasseAdmin;

const _cheminQuantite = '/commande/bon/items/checked-quantities';

BonLivraison _bl([String id = 'bl1']) => BonLivraison(
    id: id, ref: 'BL-FICTIF-1', grossiste: 'GROSSISTE FICTIF', date: '24/12/2026', nbreLignes: 3, montantTotal: 1000, statutTraitement: 'EN_COURS', strStatut: '');

void main() {
  late FauxServeurPrestige srv;
  late ApiService api;
  late AuthProvider auth;
  late CoffreExplicationsMemoire telephone;
  late List<String> console;
  late DebugPrintCallback avant;
  late Future<void> Function(ApiService, String) droitsAvant;
  late Future<void> Function() nomAvant;
  var quantitesEnPanne = false;

  /// Nouveau fournisseur sur le même téléphone (redémarrage de l'application : la mémoire est perdue, le coffre reste).
  BlControlProvider redemarrer() {
    QuantitesGardees.instance = QuantitesGardees(coffre: telephone);
    return BlControlProvider(api);
  }

  setUp(() => avecVraiHttp(() async {
        SharedPreferences.setMockInitialValues({});
        FlutterSecureStorage.setMockInitialValues({});
        IdentifiantsSecurises.instance = IdentifiantsSecurises();
        await DioClient.cookieJar.deleteAll();
        srv = FauxServeurPrestige();
        await srv.demarrer();
        api = ApiService(baseUrl: srv.base);
        droitsAvant = AuthProvider.lireDroitsVente;
        nomAvant = AuthProvider.synchroniserNomAppareil;
        AuthProvider.lireDroitsVente = (_, __) async {};
        AuthProvider.synchroniserNomAppareil = () async {};
        auth = AuthProvider(api);
        SessionExpiree.instance = SessionExpiree()
          ..connecte = (() => auth.status == AuthStatus.Authenticated)
          ..reconnecter = (() async => false)
          ..versConnexion = ((_) => auth.sessionExpiree());
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
        telephone = CoffreExplicationsMemoire();
        QuantitesGardees.instance = QuantitesGardees(coffre: telephone);
        quantitesEnPanne = false;
        srv.routes['POST $_cheminQuantite'] =
            (_) => quantitesEnPanne ? FauxServeurPrestige.erreurServeur() : const ReponseLocale({'success': true});
        srv.routes['GET /commande/bon/items'] = (_) => const ReponseLocale({'data': [], 'total': 0});
        console = [];
        avant = debugPrint;
        debugPrint = (String? m, {int? wrapWidth}) => console.add(m ?? '');
      }));
  tearDown(() => avecVraiHttp(() async {
        debugPrint = avant;
        AuthProvider.lireDroitsVente = droitsAvant;
        AuthProvider.synchroniserNomAppareil = nomAvant;
        PresencePointageBl.reinitialiser();
        ControleBlServeur.instance.oublier();
        SessionExpiree.instance = SessionExpiree();
        UtilisateurSession.id = null;
        UtilisateurSession.terminerRelecture(false);
        UtilisateurSession.delaiRelecture = const Duration(seconds: 10);
        await srv.arreter();
        await DioClient.cookieJar.deleteAll();
      }));

  List<RequeteRecue> quantites() => [for (final r in srv.recues) if (r.methode == 'POST' && r.chemin.endsWith(_cheminQuantite)) r];

  Map<String, dynamic> entree() => jsonDecode(telephone.entrees.values.single) as Map<String, dynamic>;

  void rienDansLeJournal() {
    for (final l in console) {
      for (final m in [_paul, _marie, 'U-$_paul', 'U-$_marie', 'empreinte-fictive', '"checkedQuantity"', 'saisiPar', '"quantite"']) {
        expect(l, isNot(contains(m)), reason: 'journal : $l');
      }
    }
  }

  group('1. quantités gardées sur le téléphone', () {
    test('Paul : non enregistrée, application arrêtée ; au redémarrage elle est là, rien ne part ; « Réessayer » l\'envoie', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          var bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          quantitesEnPanne = true;
          expect(await bl.updateCheckedQuantity('d1', 7), isFalse);
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, hasLength(1));
          expect(telephone.entrees.keys.single, startsWith(prefixeQuantitesGardees));
          expect(telephone.entrees.keys.single, matches(RegExp(r'^pointage_quantite_v1\.bl\.[0-9a-f]{32}\.[0-9a-f]{32}$')),
              reason: 'aucun identifiant lisible dans la clé (empreintes)');
          expect(entree(), containsPair('quantite', 7));
          expect(entree(), containsPair('saisiPar', 'U-$_paul'));
          expect(entree(), containsPair('serveur', srv.base));
          quantitesEnPanne = false;

          // Arrêt de l'application : mémoire perdue.
          bl = redemarrer();
          expect(bl.unsyncedQuantities, isEmpty);
          final avantOuverture = quantites().length;
          await bl.selectBonLivraison(_bl());
          expect(bl.unsyncedQuantities, {'d1': 7}, reason: 'en 5.26, perdue à l\'arrêt de l\'application');
          expect(bl.checkedQuantities['d1'], 7, reason: 'valeur affichée de la ligne');
          expect(bl.isUnsyncedAutre('d1'), isFalse);
          expect(bl.unsyncedCount, 1);
          expect(quantites().length, avantOuverture, reason: 'jamais envoyée automatiquement au démarrage');

          expect(await bl.retryUnsyncedQuantities(), 0);
          expect(quantites().last.utilisateur, 'U-$_paul');
          expect(jsonDecode(quantites().last.corps), {'id': 'd1', 'checked': true, 'checkedQuantity': 7}, reason: 'corps inchangé');
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, isEmpty, reason: 'effacée dès l\'enregistrement (200)');
          rienDansLeJournal();
        }));

    test('restaurée alors que Marie est connectée : « autre utilisateur », rien ne part ; Paul revient : envoyée sous SA session', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          var bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          quantitesEnPanne = true;
          expect(await bl.updateCheckedQuantity('d1', 3), isFalse);
          quantitesEnPanne = false;
          await QuantitesGardees.instance.attendre();

          expect(await auth.login(_marie, _mdpMarie), isTrue);
          bl = redemarrer();
          await bl.selectBonLivraison(_bl());
          expect(bl.isUnsyncedAutre('d1'), isTrue);
          expect(bl.unsyncedCount, 0);
          expect(bl.unsyncedAutresCount, 1);
          expect(await bl.retryUnsyncedQuantities(), 0);
          expect(quantites(), hasLength(1), reason: 'rien sous la session de Marie');
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, hasLength(1), reason: 'rien n\'est effacé');

          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final sessionPaul = srv.derniereSession;
          expect(await bl.retryUnsyncedQuantities(), 0);
          expect(quantites(), hasLength(2));
          expect(quantites().last.jsessionid, sessionPaul);
          expect(quantites().last.utilisateur, 'U-$_paul');
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, isEmpty);
          rienDansLeJournal();
        }));

    test('remplacée par une nouvelle saisie : enregistrée → effacée ; de nouveau refusée → la nouvelle valeur remplace l\'ancienne', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          quantitesEnPanne = true;
          expect(await bl.updateCheckedQuantity('d1', 7), isFalse);
          expect(await bl.updateCheckedQuantity('d1', 8), isFalse);
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, hasLength(1));
          expect(entree(), containsPair('quantite', 8));
          quantitesEnPanne = false;
          expect(await bl.updateCheckedQuantity('d1', 9), isTrue);
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, isEmpty);
          expect(bl.unsyncedQuantities, isEmpty);
        }));

    test('purge : plus de 60 jours, autre serveur ou autre officine, entrée illisible : effacées, jamais restaurées', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          var bl = BlControlProvider(api);
          final ctx = bl.contexteQuantites;
          final vieux = QuantitesGardees(coffre: telephone, horloge: () => DateTime.now().subtract(const Duration(days: 61)));
          await vieux.garder(EcranQuantites.pointageBl, ctx, 'bl1', 'd1', 4, 'U-$_paul');
          final g = QuantitesGardees(coffre: telephone);
          await g.garder(EcranQuantites.pointageBl, (serveur: 'http://autre-serveur-fictif', officine: ctx.officine), 'bl1', 'd2', 5, 'U-$_paul');
          await g.garder(EcranQuantites.pointageBl, (serveur: ctx.serveur, officine: 'OFF-AUTRE'), 'bl1', 'd3', 6, 'U-$_paul');
          await g.garder(EcranQuantites.pointageBl, ctx, 'bl1', 'd4', 2, 'U-$_paul');
          await telephone.ecrire('${prefixeQuantitesGardees}bl.illisible', '{pas du json');
          expect(telephone.entrees, hasLength(5));
          bl = redemarrer();
          await bl.selectBonLivraison(_bl());
          expect(bl.unsyncedQuantities, {'d4': 2});
          expect(telephone.entrees, hasLength(1));
          expect(dureeConservationExplications, const Duration(days: 60), reason: 'même limite que les explications');
        }));

    test('stockage sûr réel (coffre chiffré du terminal, préfixe propre) : écrite puis relue après redémarrage', () => avecVraiHttp(() async {
          FlutterSecureStorage.setMockInitialValues({'pointage_bl_explication_v1.x': '{}'});
          QuantitesGardees.instance = QuantitesGardees();
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          var bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          quantitesEnPanne = true;
          expect(await bl.updateCheckedQuantity('d1', 5), isFalse);
          await QuantitesGardees.instance.attendre();
          final tout = await CoffreExplicationsSecurise.stockageParDefaut.readAll();
          expect(tout.keys.where((k) => k.startsWith(prefixeQuantitesGardees)), hasLength(1));
          expect(tout.containsKey('pointage_bl_explication_v1.x'), isTrue, reason: 'les explications ne sont pas touchées');
          QuantitesGardees.instance = QuantitesGardees();
          bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          expect(bl.unsyncedQuantities, {'d1': 5});
          expect(await const CoffreExplicationsSecurise().toutLire(), hasLength(1), reason: 'le coffre des explications ne lit pas les quantités');
        }));

    test('contrôle réception et contrôle des livraisons : même mécanisme (gardées, restaurées, rien au démarrage)', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          srv.routes['GET /etat-control-bon/list'] = (_) => const ReponseLocale({
                'data': [
                  {
                    'lgBONLIVRAISONID': 'rb1',
                    'strREFLIVRAISON': 'BR-FICTIF',
                    'bonLivraisonDetails': [
                      {'lgBONLIVRAISONDETAIL': 'r1', 'produit': {}, 'quantiteControle': 0},
                    ],
                  }
                ],
                'total': 1
              });
          srv.routes['GET /commande/commande-en-cours-items'] = (_) => const ReponseLocale({'data': [], 'total': 0});
          srv.routes['POST /commande/item/checked-quantities'] =
              (_) => quantitesEnPanne ? FauxServeurPrestige.erreurServeur() : const ReponseLocale({'success': true});
          final cmd = Commande(id: 'c1', ref: 'CMD-FICTIVE', grossiste: 'GROSSISTE FICTIF', date: '', nbreProduit: 1, prixAchatTotal: 0, statut: '', statutTraitement: 'EN_COURS');
          var rec = ReceptionProvider(api);
          var liv = DeliveryControlProvider(api);
          await rec.fetchReceptionBons();
          rec.selectBon(rec.receptionBons.single);
          await liv.selectCommande(cmd);
          quantitesEnPanne = true;
          expect(await rec.updateQuantity('r1', 4), isFalse);
          expect(await liv.updateCheckedQuantity('l1', 2), isFalse);
          quantitesEnPanne = false;
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, hasLength(2));
          final envoisAvant = srv.recues.where((r) => r.methode == 'POST').length;

          QuantitesGardees.instance = QuantitesGardees(coffre: telephone);
          rec = ReceptionProvider(api);
          liv = DeliveryControlProvider(api);
          await rec.fetchReceptionBons();
          rec.selectBon(rec.receptionBons.single);
          await liv.selectCommande(cmd);
          expect(rec.unsyncedQuantities, {'r1': 4});
          expect(rec.currentCheckedQuantities['r1'], 4);
          expect(liv.unsyncedQuantities, {'l1': 2});
          expect(liv.checkedQuantities['l1'], 2);
          expect(srv.recues.where((r) => r.methode == 'POST').length, envoisAvant, reason: 'rien au démarrage');
          expect(await rec.retryUnsyncedQuantities(), 0);
          expect(await liv.retryUnsyncedQuantities(), 0);
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, isEmpty);
          rienDansLeJournal();
        }));
  });

  group('2. saisie de Marie sur une ligne non envoyée de Paul', () {
    test('ligne signalée (confirmation) ; « Remplacer » : quantité de Marie sous SA session, celle de Paul remplacée', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          final bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          quantitesEnPanne = true;
          expect(await bl.updateCheckedQuantity('d1', 7), isFalse);
          quantitesEnPanne = false;
          expect(bl.isUnsyncedAutre('d1'), isFalse, reason: 'sa propre saisie : pas de confirmation');
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          expect(bl.isUnsyncedAutre('d1'), isTrue, reason: 'Marie : confirmation demandée avant de remplacer');
          expect(bl.isUnsyncedAutre('d2'), isFalse, reason: 'ligne sans saisie non envoyée : pas de confirmation');
          // « Remplacer » : comportement d'avant (la saisie de Marie part sous sa session).
          expect(await bl.updateCheckedQuantity('d1', 9), isTrue);
          expect(quantites().last.utilisateur, 'U-$_marie');
          expect(quantites().last.jsessionid, srv.derniereSession);
          expect(bl.unsyncedQuantities, isEmpty);
          await QuantitesGardees.instance.attendre();
          expect(telephone.entrees, isEmpty, reason: 'la quantité gardée de Paul est remplacée');
        }));

    test('auteur inconnu (saisie sans utilisateur connecté) : signalée aussi', () => avecVraiHttp(() async {
          final g = QuantitesGardees(coffre: telephone);
          expect(await auth.login(_marie, _mdpMarie), isTrue);
          final bl = BlControlProvider(api);
          await g.garder(EcranQuantites.pointageBl, bl.contexteQuantites, 'bl1', 'd1', 3, null);
          await bl.selectBonLivraison(_bl());
          expect(bl.isUnsyncedAutre('d1'), isTrue);
        }));
  });

  group('3. relecture du compte après un 409 sessionChangee', () {
    /// GET v1/user/account retenu jusqu'à [libre] (relecture en cours, identifiant vide).
    Completer<void> retenirCompte({bool echec = false}) {
      final libre = Completer<void>();
      final filtre = srv.filtreAvantSession;
      srv.filtreAvantSession = (r) async {
        if (r.methode == 'GET' && r.chemin.endsWith('/user/account')) {
          await libre.future;
          if (echec) return FauxServeurPrestige.erreurServeur();
        }
        return filtre == null ? null : await filtre(r);
      };
      return libre;
    }

    /// La première écriture des quantités est retenue jusqu'à [libre] (null : non retenue), puis refusée en 401.
    void premiere401({Completer<void>? libre}) {
      var premiere = true;
      srv.filtreAvantSession = (r) async {
        if (r.methode == 'POST' && r.chemin.endsWith(_cheminQuantite) && premiere) {
          premiere = false;
          if (libre != null) await libre.future;
          return FauxServeurPrestige.nonConnecte401;
        }
        return null;
      };
    }

    test('requête lancée PENDANT la relecture : elle attend (rien ne part sans identifiant) ; même utilisateur : 401 puis rejeu', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          SessionExpiree.instance.reconnecter = () async => true;
          final bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          final auteurEcran = UtilisateurSession.id; // comme BlDetailScreen.initState
          premiere401();
          final compte = retenirCompte();
          final relecture = auth.relireSessionChangee();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          expect(UtilisateurSession.id, isNull, reason: 'relecture en cours');
          final envoi = bl.updateCheckedQuantity('d1', 5, auteur: auteurEcran);
          // Requête directe du client de la session (sans auteur) lancée au même moment : elle attend aussi.
          final directe = api.dio.get<dynamic>('/commande/bon/items', queryParameters: {'blId': 'bl1'});
          await Future<void>.delayed(const Duration(milliseconds: 200));
          expect(quantites(), isEmpty, reason: 'en 5.26, partie tout de suite sans identifiant');
          expect(srv.recues.where((r) => r.chemin.endsWith('/commande/bon/items')), isEmpty);
          compte.complete();
          await relecture;
          await directe;
          expect(srv.recues.where((r) => r.chemin.endsWith('/commande/bon/items')).single.utilisateur, 'U-$_paul');
          expect(await envoi, isTrue, reason: 'en 5.26, pas de rejeu : quantité non enregistrée');
          expect(quantites(), hasLength(2));
          expect(quantites().every((r) => r.utilisateur == 'U-$_paul'), isTrue, reason: 'jamais d\'identifiant vide');
          expect(SessionExpiree.instance.rejouees, 1);
          rienDansLeJournal();
        }));

    test('401 reçu pendant la relecture, compte relu = Paul : décision après la relecture → rejeu', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          SessionExpiree.instance.reconnecter = () async => true;
          final bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          final libreR = Completer<void>();
          premiere401(libre: libreR);
          final envoi = bl.updateCheckedQuantity('d1', 6);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          final compte = retenirCompte();
          final relecture = auth.relireSessionChangee();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          libreR.complete(); // 401 pendant la relecture
          await Future<void>.delayed(const Duration(milliseconds: 200));
          expect(quantites(), hasLength(1), reason: 'pas de rejeu avant la fin de la relecture');
          compte.complete();
          await relecture;
          expect(await envoi, isTrue, reason: 'en 5.26 : comparé à un identifiant vide, pas de rejeu');
          expect(quantites(), hasLength(2));
          expect(quantites().last.utilisateur, 'U-$_paul');
          expect(SessionExpiree.instance.rejouees, 1);
        }));

    test('401 reçu pendant la relecture, compte relu = Marie : pas de rejeu ; la quantité reste à Paul', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          SessionExpiree.instance.reconnecter = () async => true;
          final bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          final libreR = Completer<void>();
          premiere401(libre: libreR);
          final envoi = bl.updateCheckedQuantity('d1', 6);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          srv.basculerSession(_marie);
          final compte = retenirCompte();
          final relecture = auth.relireSessionChangee();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          libreR.complete();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          compte.complete();
          await relecture;
          expect(UtilisateurSession.id, 'U-$_marie');
          expect(await envoi, isFalse);
          expect(quantites(), hasLength(1), reason: 'jamais sous Marie');
          expect(SessionExpiree.instance.rejouees, 0);
          expect(bl.isUnsyncedAutre('d1'), isTrue);
        }));

    test('relecture échouée : pas de rejeu ; une requête lancée pendant la relecture ne part pas', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          SessionExpiree.instance.reconnecter = () async => true;
          final bl = BlControlProvider(api);
          await bl.selectBonLivraison(_bl());
          final libreR = Completer<void>();
          premiere401(libre: libreR);
          final envoi = bl.updateCheckedQuantity('d1', 6);
          await Future<void>.delayed(const Duration(milliseconds: 100));
          final compte = retenirCompte(echec: true);
          final relecture = auth.relireSessionChangee();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          final pendant = bl.updateCheckedQuantity('d2', 3);
          libreR.complete();
          await Future<void>.delayed(const Duration(milliseconds: 100));
          compte.complete();
          await relecture;
          expect(auth.status, AuthStatus.Unauthenticated);
          expect(await envoi, isFalse);
          expect(await pendant, isFalse);
          expect(quantites(), hasLength(1), reason: 'ni rejeu, ni requête sans identifiant');
          expect(SessionExpiree.instance.rejouees, 0);
        }));

    test('relecture trop longue (délai nommé dépassé) : la requête en attente est refusée sur le téléphone', () => avecVraiHttp(() async {
          expect(await auth.login(_paul, _mdpPaul), isTrue);
          UtilisateurSession.delaiRelecture = const Duration(milliseconds: 300);
          final compte = retenirCompte();
          final relecture = auth.relireSessionChangee();
          await Future<void>.delayed(const Duration(milliseconds: 50));
          final avantEnvoi = srv.recues.length;
          expect(await api.postBonItemCheckedQuantity(detailId: 'd1', quantity: 1), isFalse);
          expect(srv.recues.length, avantEnvoi, reason: 'aucune requête sur le réseau');
          compte.complete();
          await relecture;
        }));
  });
}
