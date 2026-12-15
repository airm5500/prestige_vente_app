// UNITAIRES — 5.10.0 : quantités vendue et entrée à côté de la saisie du pointage BL et du contrôle réserve
// (demande 81, lib/reception/mouvements_pointage.dart) ; total sur le ticket de prévente assurance (capacité
// `ticketPreventeTotal`, lib/services/ticket_serveur.dart). Données fictives.
//  - lecture tolérante de la réponse (texte JSON, nombres en texte, signes, lignes sans identifiant, échec) ;
//  - paramètre « Comparaison » : THEORIQUE (référence connue du serveur, pas d'heure envoyée) ou MACHINE (heure de la
//    lecture des lignes envoyée) ; paramètre imposé par le serveur (contrôle des BL centralisé) ;
//  - capacité `mouvementsPointageBl` (GET v1/reception/parametres) : absente, présente, route absente ;
//  - entête du pointage réserve : `mouvements` et `dt_LECTURE` ;
//  - capacité `ticketPreventeTotal` lue avec les capacités de l'application de vente.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/horsligne/routes_app_vente.dart';
import 'package:prestige_vente_app/providers/settings_provider.dart';
import 'package:prestige_vente_app/reception/controle_bl_serveur.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';
import 'package:prestige_vente_app/reserve/reserve_pointage.dart';
import 'package:prestige_vente_app/services/ticket_serveur.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ControleBlServeur.instance.oublier();
    TicketServeur.oublier();
    RoutesAppVente.vider();
  });
  tearDown(() {
    ControleBlServeur.instance.oublier();
    TicketServeur.oublier();
    RoutesAppVente.vider();
  });

  group('lecture de la réponse', () {
    test('lignes du BL : vendu et entré, nombres en texte acceptés, valeurs toujours positives', () {
      final m = lireMouvements({
        'success': true,
        'lignes': [
          {'lg_BON_LIVRAISON_DETAIL': 'D1', 'lg_FAMILLE_ID': 'F1', 'depuis': '2026-12-15T08:00:00Z', 'qteVendue': 5, 'qteEntree': 3},
          {'lg_BON_LIVRAISON_DETAIL': 'D2', 'qteVendue': '2', 'qteEntree': '0'},
          {'lg_BON_LIVRAISON_DETAIL': 'D3', 'qteVendue': -4},
          {'lg_BON_LIVRAISON_DETAIL': '', 'qteVendue': 9},
          {'qteVendue': 9},
        ],
      }, cleLigneBl)!;
      expect(m.keys, ['D1', 'D2', 'D3']);
      expect(m['D1'], const MouvementsLigne(vendu: 5, entre: 3));
      expect(m['D2'], const MouvementsLigne(vendu: 2));
      expect(m['D3']!.vendu, 4, reason: 'un signe envoyé par le serveur ne change pas le sens : vendu = sortie');
      expect(const MouvementsLigne().vide, isTrue);
      expect(m['D2']!.vide, isFalse);
    });

    test('réponse en texte JSON (ligne du contrôle réserve)', () {
      final m = lireMouvements('{"success":true,"lignes":[{"lg_SUGGESTION_RESERVE_DETAIL_ID":"R1","qteVendue":1,"qteEntree":6}]}', cleLigneReserve)!;
      expect(m['R1'], const MouvementsLigne(vendu: 1, entre: 6));
    });

    test('échec, réponse illisible ou sans lignes : null (indicateurs masqués)', () {
      expect(lireMouvements({'success': false, 'msg': 'Erreur'}, cleLigneBl), isNull);
      expect(lireMouvements({'success': true}, cleLigneBl), isNull);
      expect(lireMouvements('<html>500</html>', cleLigneBl), isNull);
      expect(lireMouvements(null, cleLigneBl), isNull);
      expect(lireMouvements([1, 2], cleLigneBl), isNull);
      expect(lireMouvements({'lignes': []}, cleLigneBl), isEmpty, reason: 'succès sans mouvement');
    });

    test('textes : « -5 » vendu, « +3 » entré ; lecture d\'écran', () {
      expect(TextesMouvements.vendu(5), '-5');
      expect(TextesMouvements.entre(3), '+3');
      expect(TextesMouvements.semantique(const MouvementsLigne(vendu: 5, entre: 3)), '5 vendus, 3 entrés');
      expect(TextesMouvements.semantique(const MouvementsLigne(vendu: 1)), '1 vendu');
      expect(TextesMouvements.couleurVendu, isNot(TextesMouvements.couleurEntre));
    });
  });

  group('paramètre « Comparaison » (stock théorique / machine)', () {
    final lu = DateTime.utc(2026, 12, 15, 9, 41, 7, 123);

    test('théorique : référence THEORIQUE, aucune heure envoyée (le serveur connaît l\'instant de Stock_Init)', () {
      expect(parametresMouvementsBl(comparaison: 'theorique', lignesLuesLe: lu), {'reference': 'THEORIQUE'});
      expect(parametresMouvementsBl(comparaison: 'theorique', lignesLuesLe: lu, detailId: 'D1'), {'reference': 'THEORIQUE', 'detailId': 'D1'});
    });

    test('machine : référence MACHINE et heure de la lecture des lignes (UTC, à la seconde)', () {
      expect(parametresMouvementsBl(comparaison: 'machine', lignesLuesLe: lu), {'reference': 'MACHINE', 'depuis': '2026-12-15T09:41:07Z'});
      expect(heureIso(DateTime.utc(2026, 1, 2, 3, 4, 5)), '2026-01-02T03:04:05Z');
      expect(referenceMouvements('autre'), 'THEORIQUE', reason: 'valeur inconnue : théorique, comme le paramètre');
    });

    test('paramètre du terminal, puis paramètre imposé par le serveur (contrôle des BL centralisé)', () async {
      SharedPreferences.setMockInitialValues({'bl_stock_comparison_mode': 'machine'});
      final s = SettingsProvider();
      await s.loadSettings();
      expect(parametresMouvementsBl(comparaison: s.blStockComparisonMode, lignesLuesLe: lu)['reference'], 'MACHINE');
      ControleBlServeur.instance.fixer(centralise: true, comparaison: 'THEORIQUE', mouvements: true);
      expect(parametresMouvementsBl(comparaison: s.blStockComparisonMode, lignesLuesLe: lu), {'reference': 'THEORIQUE'});
      s.dispose();
    });
  });

  group('capacités', () {
    test('mouvementsPointageBl : absente par défaut, fixée, oubliée au changement de serveur, route absente', () {
      expect(ControleBlServeur.instance.mouvementsPointage, isFalse);
      ControleBlServeur.instance.fixer(centralise: false, mouvements: true);
      expect(ControleBlServeur.instance.mouvementsPointage, isTrue);
      expect(ControleBlServeur.instance.centralise, isFalse, reason: 'indépendante du contrôle centralisé');
      ControleBlServeur.instance.mouvementsAbsents();
      expect(ControleBlServeur.instance.mouvementsPointage, isFalse);
      ControleBlServeur.instance.fixer(centralise: true, mouvements: true);
      ControleBlServeur.instance.oublier();
      expect(ControleBlServeur.instance.mouvementsPointage, isFalse);
    });

    test('entête du pointage réserve : mouvements et dt_LECTURE ; serveur actuel : rien', () {
      final avec = PointageSuggestion.fromJson({
        'entete': {'lg_SUGGESTION_RESERVE_ID': 'S1', 'str_STATUT': 'TRAITEE', 'mouvements': true, 'dt_LECTURE': '2026-12-15T10:00:00Z'},
        'lignes': [],
      });
      expect(avec.mouvements, isTrue);
      expect(avec.lecture, '2026-12-15T10:00:00Z');
      final sans = PointageSuggestion.fromJson({'entete': {'lg_SUGGESTION_RESERVE_ID': 'S1'}, 'lignes': []});
      expect(sans.mouvements, isFalse);
      expect(sans.lecture, isEmpty);
    });

    test('ticketPreventeTotal : lu avec les capacités ; absent, ancien préfixe ou ancien serveur → gabarit local', () async {
      const srv = 'http://10.0.0.1:8080/prestige/api/v1';
      expect(TicketServeur.preventeAvecTotal(srv), isFalse);
      await RoutesAppVente.lireCapacites(srv, (c) async => (status: 200, body: {'ticketPreventeTotal': true}));
      expect(TicketServeur.preventeAvecTotal(srv), isTrue);
      await RoutesAppVente.lireCapacites(srv, (c) async => (status: 200, body: {'synchronisation': true}));
      expect(TicketServeur.preventeAvecTotal(srv), isFalse, reason: 'capacité retirée');
      const autre = 'http://10.0.0.2:8080/prestige/api/v1';
      await RoutesAppVente.lireCapacites(autre, (c) async => c.startsWith('/app-vente') ? (status: 404, body: null) : (status: 200, body: {'ticketPreventeTotal': true}));
      expect(TicketServeur.preventeAvecTotal(autre), isFalse, reason: 'premières versions des patchs : jamais');
      TicketServeur.noterCapacites(srv, {'ticketPreventeTotal': true});
      TicketServeur.oublier();
      expect(TicketServeur.preventeAvecTotal(srv), isFalse);
    });
  });
}
