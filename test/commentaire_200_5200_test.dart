// 5.20.0 — commentaire « Expliquer l'écart » du pointage BL : 120 → 200 caractères (décision du pharmacien).
//  - limite unique (saisie, compteur, nettoyage local, envoi serveur `explicationsEcarts`) : 200 ;
//  - cas limites : 200 gardés tels quels, 201 tronqués à 200 (comportement d'avant : troncature, jamais de refus) ;
//  - PDF : un commentaire de 200 caractères reste entier et lisible dans « Remarques du pointage » (retour à la ligne
//    dans la cellule, aucun mot perdu, pas de passage en paysage dû au commentaire).
// Données FICTIVES uniquement.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/reception/explications_ecarts.dart';
import 'package:prestige_vente_app/services/pdf_service.dart';

import 'outils/pdf_pointage_fictif.dart';
import 'pdf_sauts_page_5151_test.dart' show textePages;

/// Commentaire fictif d'exactement [n] caractères (mots courts, aucune donnée de patient).
String commentaireFictif(int n) {
  const mots = ['boites', 'rangees', 'cote', 'a', 'cote', 'meme', 'couleur', 'verifie', 'en', 'reserve', 'carton', 'ouvert'];
  final b = StringBuffer();
  var i = 0;
  while (b.length < n) {
    if (b.isNotEmpty) b.write(' ');
    b.write(mots[i++ % mots.length]);
  }
  final s = b.toString().substring(0, n);
  return s.endsWith(' ') ? '${s.substring(0, n - 1)}x' : s;
}

BonLivraisonItem _it(String id, String nom) => BonLivraisonItem(
    id: id, produitId: 'P$id', nomProduit: nom, cip: '9100$id', qteCommandee: 5, qteRecue: 5, stockFinal: 10, stockInitialReel: 5,
    freeQty: 0, isChecked: false, checkedQuantity: 0, prixAchat: 1000, prixVente: 1500, zoneGeoName: 'RAYON A1');

void main() {
  test('limite unique : 200', () {
    expect(longueurMaxCommentaireEcart, 200);
  });

  test('cas limites : 200 acceptés tels quels, 201 tronqués à 200', () {
    final c200 = commentaireFictif(200);
    expect(c200.length, 200);
    expect(normaliserCommentaireEcart(c200), c200);
    final c201 = commentaireFictif(201);
    expect(normaliserCommentaireEcart(c201).length, lessThanOrEqualTo(200));
    expect(normaliserCommentaireEcart(c201), c201.substring(0, 200).trim());
    expect(normaliserCommentaireEcart('é' * 201).runes.length, 200, reason: 'caractères, pas octets');
  });

  test('PDF : commentaire de 200 caractères entier dans « Remarques du pointage », retour à la ligne', () async {
    final items = [_it('1', 'ALPHA FICTIF 500MG CPR'), _it('2', 'BETA FICTIF SIROP')];
    final c = commentaireFictif(200);
    final o = await PdfService().construireRapportBl(
        bl: blFictif, items: items, checkedQuantities: const {'1': 9, '2': 10}, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 22, 11, 5), compress: false,
        explications: {
          '1': ExplicationEcart(detailId: '1', motif: MotifEcart.autre, commentaire: c, auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 42)),
        },
        lignesBl: items);
    final t = textePages(o).join(' ');
    final r = t.indexOf('Remarques du pointage (1)');
    expect(r, greaterThan(0));
    final section = t.substring(r).replaceAll(RegExp(r'\s+'), ' ');
    // Chaque mot du commentaire est imprimé, dans l'ordre (aucun mot coupé ni perdu au bord de la cellule).
    var pos = 0;
    for (final mot in c.split(' ')) {
      final i = section.indexOf(mot, pos);
      expect(i, greaterThanOrEqualTo(0), reason: 'mot « $mot » absent après la position $pos');
      pos = i + mot.length;
    }
    // Une seule page, en portrait : le commentaire passe à la ligne dans sa cellule (vérifié sur l'aperçu rastérisé
    // de test/outils/captures_5200_pdf_test.dart), il n'élargit pas le tableau.
    expect(textePages(o), hasLength(1));
    // Même orientation qu'avec un commentaire court : le commentaire n'élargit pas la page.
    final court = await PdfService().construireRapportBl(
        bl: blFictif, items: items, checkedQuantities: const {'1': 9, '2': 10}, filterTitle: 'Tous - Tout', comparisonMode: 'theorique',
        officine: 'PHARMACIE FICTIVE', utilisateur: 'Agent Essai', edition: DateTime(2026, 12, 22, 11, 5), compress: false,
        explications: {
          '1': ExplicationEcart(detailId: '1', motif: MotifEcart.autre, commentaire: 'court', auteur: 'Agent Essai', le: DateTime(2026, 12, 22, 10, 42)),
        },
        lignesBl: items);
    bool paysage(List<int> x) => String.fromCharCodes(x).contains('/MediaBox[0 0 841.');
    expect(paysage(o), paysage(court));
  });
}
