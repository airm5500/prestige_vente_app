// INTÉGRATION — 5.6.1 : demande 74 livrée (serveur integration 936be80), formes EXACTES du serveur en vrai HTTP :
//  - GET v1/reserve/articles (liste et REASSORT_RAYON / REAPPRO) : `str_CODE_GEO_ARTICLE_RESERVE` (trim, "" si vide) ;
//  - lignes des suggestions (GET v1/suggestion-reserve/{id}, PUT {id}/ouvrir, PUT {id}/traiter, PUT {id}/reessayer) :
//    `str_CODE_GEO_ARTICLE_RESERVE` et `lg_ZONE_GEO_ID` (libellé de la zone du rayon, "" si aucune) ;
//    GET {id}/compte-rendu n'est pas lue par l'application (même forme que traiter / reessayer).
// Pour chaque forme : champ présent → affiché ; "" → réserve « non renseigné », rayon : rien ; absent (serveur
// antérieur) → rien. Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/droits/droits_modules.dart';
import 'package:prestige_vente_app/reserve/reserve_api.dart';
import 'package:prestige_vente_app/reserve/reserve_models.dart';
import 'package:prestige_vente_app/reserve/reserve_widgets.dart';
import 'package:prestige_vente_app/serveur/client_prestige.dart';

import 'outils/reserve_560_fictive.dart';
import 'outils/serveur_json_local.dart';

/// Ligne de suggestion telle que le serveur 936be80 l'envoie ([rayon] / [reserve] null : champ absent).
Map<String, dynamic> _ligne(String id, {String? rayon, String? reserve}) => {
      ...ligneFictive(id, emplacements: false),
      if (rayon != null) 'lg_ZONE_GEO_ID': rayon,
      if (reserve != null) 'str_CODE_GEO_ARTICLE_RESERVE': reserve,
    };

/// Les trois formes : présent, "" et absent.
final _lignes = [_ligne('1', rayon: 'A12', reserve: 'R-03'), _ligne('2', rayon: '', reserve: ''), _ligne('3')];

void _verifierLignes(List<LigneSuggestion> l) {
  expect(l.map((x) => (x.emplacementRayon, x.emplacementReserve)), [('A12', 'R-03'), ('', ''), (null, null)]);
  expect(l.map((x) => texteEmplacement('Rayon', x.emplacementRayon)), ['Rayon : A12', null, null], reason: '"" = pas de zone rayon');
  expect(l.map((x) => texteEmplacement('Réserve', x.emplacementReserve)), ['Réserve : R-03', 'Réserve : non renseigné', null]);
}

Map<String, dynamic> _compteRendu() => {
      'success': true,
      'entete': enteteFictif(),
      'total_demande': 3,
      'total_reussi': 2,
      'total_echoue': 1,
      'articles_traites': _lignes.sublist(0, 2),
      'articles_non_traites': [
        {..._lignes[2], 'str_ETAT': 'ECHEC', 'str_RAISON': 'Stock insuffisant (fictif)'}
      ],
      'relancable': true,
    };

void main() {
  late ServeurJsonLocal srv;
  late ReserveApi api;
  setUp(() => avecVraiHttp(() async {
        srv = ServeurJsonLocal();
        await srv.demarrer();
        api = ReserveApi(ClientPrestige(() => srv.base, delaiConnexion: const Duration(seconds: 2), delaiReponse: const Duration(seconds: 2)));
        DroitsModules.instance.fixer(reserveDedie: true, reserveSuggestions: true);
      }));
  tearDown(() => avecVraiHttp(() async {
        await srv.arreter();
        DroitsModules.instance.oublier();
      }));

  test('GET v1/reserve/articles (liste, REASSORT_RAYON, REAPPRO) : présent, "" et absent', () => avecVraiHttp(() async {
        srv.routes['GET /reserve/articles'] = (_) => ReponseLocale({
              'total': 3,
              'results': [articleFictif(), articleFictif(id: 'FB', codeReserve: ''), articleFictif(id: 'FC', zone: '', codeReserve: null)]
            });
        for (final p in [
          await api.articles(''),
          await api.articlesProposes(SensReserve.versRayon),
          await api.articlesProposes(SensReserve.versReserve),
        ]) {
          expect(p.articles.map((a) => a.emplacementReserve), ['R-03', '', null]);
          expect(p.articles.map((a) => a.zone), ['A12', 'A12', '']);
        }
        expect(srv.recuesSur('/reserve/articles').map((r) => r.query['str_TYPE_TRANSACTION']), ['', 'REASSORT_RAYON', 'REAPPRO']);
      }));

  test('lignes de GET {id} et PUT {id}/ouvrir : lg_ZONE_GEO_ID et str_CODE_GEO_ARTICLE_RESERVE', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/S-CTL-1'] = (_) => ReponseLocale({'success': true, 'entete': enteteFictif(), 'lignes': _lignes});
        srv.routes['PUT /S-CTL-1/ouvrir'] = (_) => ReponseLocale({
              'success': true,
              'entete': enteteFictif(statut: 'EN_COURS'),
              'lignes': [
                for (final l in _lignes) {...l, 'str_ETAT': 'A_TRAITER', 'int_QTE_DEPLACEE': 0}
              ],
              'modifiable': true,
            });
        _verifierLignes((await api.detail('S-CTL-1')).lignes);
        final o = await api.ouvrir('S-CTL-1');
        expect(o.modifiable, isTrue);
        _verifierLignes(o.lignes);
        _verifierLignes(o.lignes.map((l) => l.avecQuantite(2)).toList());
      }));

  test('compte rendu de PUT {id}/traiter et PUT {id}/reessayer : mêmes champs sur les lignes traitées et non traitées',
      () => avecVraiHttp(() async {
            srv.routes['PUT /S-CTL-1/traiter'] = (_) => ReponseLocale(_compteRendu());
            srv.routes['PUT /S-CTL-1/reessayer'] = (_) => ReponseLocale(_compteRendu());
            for (final c in [await api.traiter('S-CTL-1'), await api.reessayer('S-CTL-1')]) {
              _verifierLignes([...c.traites, ...c.nonTraites]);
              expect(c.nonTraites.single.raison, 'Stock insuffisant (fictif)');
            }
          }));

  test('valeurs envoyées avec des espaces : retirées, comme le serveur', () => avecVraiHttp(() async {
        srv.routes['GET /suggestion-reserve/S-CTL-1'] =
            (_) => ReponseLocale({'success': true, 'entete': enteteFictif(), 'lignes': [_ligne('9', rayon: ' A12 ', reserve: ' R-03 ')]});
        srv.routes['GET /reserve/articles'] = (_) => ReponseLocale({'total': 1, 'results': [articleFictif(codeReserve: ' R-03 ')]});
        final l = (await api.detail('S-CTL-1')).lignes.single;
        expect((l.emplacementRayon, l.emplacementReserve), ('A12', 'R-03'));
        expect((await api.articles('')).articles.single.emplacementReserve, 'R-03');
      }));
}
