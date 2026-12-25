// 5.28.0 — prix de référence en VRAI HTTP : la vente assurance (contrôleur réel) parle au faux serveur Prestige
// (port local, session par cookie) par la vraie passerelle [DioVenteGateway] pour tout ce que la 5.28 touche :
//  - PUT v1/prix-reference/vente/{venteId}/ligne/{detailId} et …/premier, POST …/parts (lecture seule) ;
//  - POST v1/vente/net/assurance (chemin habituel du net) et GET v1/vente/deatails (lignes, `referencesTp`).
// Le reste de la vente (client, ajout de produit, clôture) reste celui du serveur fictif en mémoire
// (test/outils/prix_reference_fictif.dart), qui fabrique aussi les montants renvoyés par les routes HTTP. Le téléphone
// ne calcule rien : ces calculs ne servent qu'à fabriquer les réponses du faux serveur.
//
// Réglages propres à la 5.28 (réponse du serveur du 25/12/2026) :
//  - [refus400Parts] : POST …/parts répond 400 avec ce motif (correction 1 proposée) ;
//  - [partsDansPremier] : …/premier renvoie `parts` (correction 3 proposée) ;
//  - [sansNetProchain] (hérité) : réponse 200 sans `net` ni `msgNet` (cas du point 5).
// Données entièrement fictives.
import 'package:prestige_vente_app/api/models/assurance_sale_summary.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
import 'package:prestige_vente_app/api/models/sale.dart';
import 'package:prestige_vente_app/ventes/assurance/prix_reference.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';

import 'faux_serveur_prestige.dart';
import 'prix_reference_fictif.dart';

Map<String, dynamic> _netJson(AssuranceSaleSummary s) => {'hasRestructuring': false, 'success': true, 'msg': null, 'data': s.toJson()};

List<Map<String, dynamic>> _partsJson(List<PartLigneTp> l) =>
    [for (final p in l) {'tiersPayantId': p.tiersPayantId, 'demande': p.demande, 'part': p.part, 'plafonne': p.plafonne}];

List<VenteTp> _tps(Object? l) => [
      for (final t in (l as List? ?? const []).cast<Map>())
        (compteTp: '${t['compteTp']}', numBon: '${t['numBon'] ?? ''}', taux: (t['taux'] as num).toInt()),
    ];

class GatewayPrixReferenceHttp extends GatewayPrixReferenceFictive implements ApercuPremierGateway {
  final FauxServeurPrestige srv;
  final DioVenteGateway http;

  /// POST …/parts : 400 avec ce motif (correction 1 du serveur, proposée).
  String? refus400Parts;

  /// …/premier : `parts` dans la réponse (correction 3 du serveur, proposée).
  bool partsDansPremier = false;

  GatewayPrixReferenceHttp(this.srv, this.http) {
    for (final l in const ['L1', 'L2']) {
      final base = '/prix-reference/vente/V-FICT-1/ligne/$l';
      srv.routes['PUT $base/premier'] = (r) async => _reponseEcriture(
          await super.passerEnPremier(
              venteId: 'V-FICT-1', detailId: l, tiersPayantId: '${r.json['tiersPayantId']}', valeur: r.json['valeur'] as int, taux: r.json['taux'] as int, tierspayants: _tps(r.json['tierspayants'])),
          l,
          premier: true);
      srv.routes['PUT $base'] = (r) async => _reponseEcriture(
          await super.enregistrerReference(
              venteId: 'V-FICT-1', detailId: l, tiersPayantId: '${r.json['tiersPayantId']}', valeur: r.json['valeur'] as int, taux: r.json['taux'] as int, tierspayants: _tps(r.json['tierspayants'])),
          l,
          premier: false);
      srv.routes['POST $base/parts'] = (r) async {
        if (refus400Parts case final m?) return ReponseLocale({'success': false, 'msg': m}, statut: 400);
        final p = await super.partsSiPremier(
            venteId: 'V-FICT-1', detailId: l, tiersPayantId: '${r.json['tiersPayantId']}', valeur: r.json['valeur'] as int, tierspayants: _tps(r.json['tierspayants']));
        if (p == null) return const ReponseLocale({'success': false, 'msg': 'route inconnue'}, statut: 404);
        return ReponseLocale({'success': true, 'avant': _partsJson(p.avant), 'parts': _partsJson(p.parts)});
      };
    }
    srv.routes['POST /vente/net/assurance'] = (r) async {
      final n = await super.netAssurance(venteId: 'V-FICT-1', tierspayants: _tps(r.json['tierspayants']));
      return switch (n) {
        VenteOk(:final value) => ReponseLocale(_netJson(value)),
        _ => FauxServeurPrestige.erreurServeur(),
      };
    };
    srv.routes['GET /vente/deatails'] = (r) async {
      final d = await super.saleDetails('${r.query['venteId']}');
      return d is VenteOk ? ReponseLocale({'success': true, 'data': lignesJson()}) : FauxServeurPrestige.erreurServeur();
    };
  }

  /// Dernière réponse d'écriture envoyée par le faux serveur (pour vérifier la forme : `net` absent…).
  Map<String, dynamic>? derniereEcriture;

  ReponseLocale _reponseEcriture(VenteResult<ReponseSaisieReference> r, String detailId, {required bool premier}) {
    switch (r) {
      case VenteOk(:final value):
        final parts = premier && partsDansPremier ? partsDe(detailId) : value.parts;
        final corps = <String, dynamic>{
          'success': true,
          if (!premier) 'reference': {'tpId': '?', 'valeur': 0, 'taux': 0, 'defaut': false},
          if (value.net != null) 'net': _netJson(value.net!),
          if (value.msgNet != null) 'msgNet': value.msgNet,
          if (parts != null) 'parts': _partsJson(parts),
        };
        derniereEcriture = corps;
        return ReponseLocale(corps);
      case VenteRefused(:final message, :final code):
        if (code == RefusPrixReference.inactive) return ReponseLocale({'success': false, 'interdit': true, 'msg': message}, statut: 403);
        if (code == RefusPrixReference.absente) return const ReponseLocale({'success': false, 'msg': 'route inconnue'}, statut: 404);
        return ReponseLocale({'success': false, 'msg': message}, statut: 400);
      default:
        // Réponse perdue (simulation) : le serveur ne répond qu'après le délai du client.
        return const ReponseLocale('<html><body>Erreur 504</body></html>', statut: 504);
    }
  }

  // --- Ce que l'application appelle : la VRAIE passerelle HTTP ---

  @override
  Future<VenteResult<List<SaleItemDetail>>> saleDetails(String venteId) => http.saleDetails(venteId);

  @override
  Future<VenteResult<AssuranceSaleSummary>> netAssurance({required String venteId, required List<VenteTp> tierspayants}) =>
      http.netAssurance(venteId: venteId, tierspayants: tierspayants);

  @override
  Future<VenteResult<ReponseSaisieReference>> enregistrerReference({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  }) =>
      http.enregistrerReference(venteId: venteId, detailId: detailId, tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants);

  @override
  Future<VenteResult<ReponseSaisieReference>> passerEnPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required int taux,
    required List<VenteTp> tierspayants,
  }) =>
      http.passerEnPremier(venteId: venteId, detailId: detailId, tiersPayantId: tiersPayantId, valeur: valeur, taux: taux, tierspayants: tierspayants);

  @override
  Future<({List<PartLigneTp> avant, List<PartLigneTp> parts})?> partsSiPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  }) =>
      http.partsSiPremier(venteId: venteId, detailId: detailId, tiersPayantId: tiersPayantId, valeur: valeur, tierspayants: tierspayants);

  @override
  Future<ApercuPremier?> apercuPremier({
    required String venteId,
    required String detailId,
    required String tiersPayantId,
    required int valeur,
    required List<VenteTp> tierspayants,
  }) =>
      http.apercuPremier(venteId: venteId, detailId: detailId, tiersPayantId: tiersPayantId, valeur: valeur, tierspayants: tierspayants);

  /// Requêtes reçues par le faux serveur sur les routes des prix de référence (méthode + fin de chemin).
  List<String> get requetesPrixRef => [
        for (final r in srv.recues)
          if (r.chemin.contains('/prix-reference/')) '${r.methode} ${r.chemin.substring(r.chemin.indexOf('/ligne/'))}',
      ];

  int get requetesNet => srv.recues.where((r) => r.chemin.endsWith('/vente/net/assurance')).length;
}
