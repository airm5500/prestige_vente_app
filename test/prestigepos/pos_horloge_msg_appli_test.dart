// PrestigePOS 1.19.1 (Prestige Mobile V3 5.6.1) — demande 73 livrée (serveur integration 936be80) : le 423 « heure du
// serveur fausse » porte `msgAppli` (texte propre aux applications) à côté du `msg`. Borne de PrestigePOS contre le faux
// serveur Prestige (vrai HTTP), pour chaque forme du champ : présent → `msgAppli` ; "" ou absent → `msg` comme en
// 1.18.0. Prévente non créée, une seule requête, journal par catégorie seulement (ni `msg` ni `msgAppli`), prévente
// créée après la correction. Données fictives uniquement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/api_service.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/borne/borne_panier.dart';
import 'package:prestige_vente_app/borne/borne_produit.dart';
import 'package:prestige_vente_app/borne/borne_service.dart';
import 'package:prestige_vente_app/horsligne/journal/journal_terminal.dart';
import 'package:prestige_vente_app/serveur/horloge_serveur.dart';
import 'package:prestige_vente_app/serveur/panne_serveur.dart';
import 'package:prestige_vente_app/ventes/core/vente_gateway.dart';
import 'package:prestige_vente_app/ventes/core/vente_result.dart';

import '../outils/faux_serveur_prestige.dart';

const _appli = 'Opération refusée : l\'heure du serveur Prestige est fausse (texte fictif des applications).';
const _variantes = [('présent', _appli, _appli), ('vide', '', FauxServeurPrestige.messageHorloge), ('absent', null, FauxServeurPrestige.messageHorloge)];

void main() {
  for (final (nom, appli, attendu) in _variantes) {
    test('msgAppli $nom : prévente de la borne refusée en 423 avec ce message, créée après la correction', () async {
      await avecVraiHttp(() async {
        HorlogeServeur.instance.reinitialiser();
        final store = MemoryJournalStore();
        final prev = JournalTerminal.instance;
        JournalTerminal.instance = JournalTerminal(store: store);
        addTearDown(() => JournalTerminal.instance = prev);
        final s = FauxServeurPrestige(exigerSession: false)
          ..horlogeBloquee = true
          ..msgAppliHorloge = appli;
        await s.demarrer();
        addTearDown(s.arreter);
        final service = BorneService(DioVenteGateway(ApiService(baseUrl: s.base)));
        final p = DonneesFictives.produitRecherche();
        final ligne = BorneLigne(
            BorneProduit(ProductSearchResult(
                lgFAMILLEID: '${p['lgFAMILLEID']}', strNAME: '${p['strNAME']}', intCIP: '${p['intCIP']}', intPRICE: p['intPRICE'] as int,
                intNUMBERAVAILABLE: 10, strLIBELLEE: '', intPAF: 0)),
            1);
        final r = await service.creerPrevente([ligne]);
        expect(r, isA<VenteRefused>().having((x) => x.horlogeBloquee, 'horloge', isTrue));
        expect(r.message, attendu);
        expect(r.message, isNot(contains(MessagesServeur.titreInjoignable)));
        expect(s.refusHorloge, hasLength(1), reason: 'aucune relance');
        expect(s.ventes, isEmpty);
        await JournalTerminal.instance.idle;
        final motifs = (await store.lire(const JournalFiltre())).map((e) => e.motif).join('\n');
        expect(motifs, contains(motifJournalHorloge));
        expect(motifs, isNot(contains(FauxServeurPrestige.messageHorloge)));
        expect(motifs, isNot(contains(_appli)));

        s.horlogeBloquee = false;
        expect((await service.creerPrevente([ligne])).isOk, isTrue);
        expect(s.ventes, hasLength(1));
      });
    });
  }
}
