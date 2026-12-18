// Données FICTIVES des rapports PDF de pointage (5.14.0) : aucun vrai produit, aucune vraie officine.
import 'package:prestige_vente_app/api/models/bon_livraison.dart';
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/api/models/perime_models.dart';
import 'package:prestige_vente_app/api/models/reception_model.dart';

/// Désignation très longue (avec apostrophe typographique et tiret long, hors Latin-1) : doit passer à la ligne.
const nomTresLong = 'PRODUIT FICTIF D’ESSAI 500 MG COMPRIMÉS PELLICULÉS SÉCABLES — BOÎTE DE 16 — '
    'LIBELLÉ VOLONTAIREMENT TRÈS LONG POUR VÉRIFIER LE RETOUR À LA LIGNE';

final blFictif = BonLivraison(
  id: 'BL-ID-FICTIF',
  ref: 'BL-2026/0042',
  grossiste: 'GROSSISTE FICTIF SA',
  date: '17/12/2026',
  nbreLignes: 0,
  montantTotal: 0,
  statutTraitement: 'A_FAIRE',
  strStatut: '',
);

const _zones = ['RAYON A', 'RAYON B', 'FRIGO'];

/// [n] lignes de BL ; la 2e porte [nomTresLong]. Quantités pointées : 2 lignes sur 3, écarts réguliers.
({List<BonLivraisonItem> items, Map<String, int> pointees}) blItemsFictifs(int n) {
  final items = <BonLivraisonItem>[];
  final pointees = <String, int>{};
  for (var i = 0; i < n; i++) {
    final avant = (i * 7) % 23;
    final recu = 2 + i % 5;
    final ug = i % 4 == 0 ? 1 : 0;
    final machine = avant + recu + ug - (i % 6 == 0 ? 2 : 0);
    final it = BonLivraisonItem(
      id: 'L$i',
      produitId: 'P$i',
      nomProduit: i == 1 ? nomTresLong : 'PRODUIT FICTIF ${String.fromCharCode(65 + i % 26)}${i.toString().padLeft(2, '0')} 10 MG',
      cip: (8000000 + i * 137).toString(),
      qteCommandee: recu,
      qteRecue: recu,
      stockFinal: machine,
      stockInitialReel: avant,
      freeQty: ug,
      isChecked: false,
      checkedQuantity: 0,
      prixAchat: 1000,
      prixVente: 1500,
      zoneGeoName: _zones[i % 3],
    );
    items.add(it);
    if (i % 3 != 2) {
      final theo = avant + recu + ug;
      pointees[it.id] = theo + (i % 5 == 0 ? 3 : (i % 7 == 1 ? -5 : 0));
    }
  }
  return (items: items, pointees: pointees);
}

ReceptionBon receptionFictive(int n) {
  final details = <ReceptionItem>[
    for (var i = 0; i < n; i++)
      ReceptionItem(
        id: 'R$i',
        produitId: 'P$i',
        nomProduit: i == 1 ? nomTresLong : 'PRODUIT FICTIF ${String.fromCharCode(65 + i % 26)}${i.toString().padLeft(2, '0')} 10 MG',
        cip: (8100000 + i * 211).toString(),
        ean: '',
        qteCommandee: 4 + i % 3,
        qteRecue: 4 + i % 3,
        quantiteControle: i % 4 == 3 ? 0 : 4 + i % 3 + (i % 5 == 0 ? 2 : (i % 7 == 2 ? -1 : 0)),
        prixAchat: 1000,
        prixVente: 1500,
        emplacement: i % 5 == 4 ? '' : _zones[i % 3],
      ),
  ];
  return ReceptionBon(
    id: 'REC-FICTIF',
    ref: 'BL-2026/0077',
    grossiste: 'GROSSISTE FICTIF SA',
    dateLivraison: '16/12/2026',
    dateCreation: '16/12/2026',
    statutTraitement: 'NON_TRAITE',
    nbreLignes: n,
    montantHt: 0,
    details: details,
  );
}

List<ProduitPerime> perimesFictifs(int n) => [
      for (var i = 0; i < n; i++)
        ProduitPerime(
          libelleRayon: _zones[i % 3],
          numLot: 'LOT${1000 + i}',
          datePerement: '${(i % 28 + 1).toString().padLeft(2, '0')}/0${i % 9 + 1}/2027',
          libelleGrossiste: 'GROSSISTE FICTIF SA',
          libelle: i == 1 ? nomTresLong : 'PRODUIT FICTIF ${String.fromCharCode(65 + i % 26)}${i.toString().padLeft(2, '0')} 10 MG',
          statut: i % 2 == 0 ? 'Périmé il y a ${i % 6 + 1} mois' : 'Périme dans ${i % 5 + 1} mois',
          libelleFamille: 'FAMILLE FICTIVE',
          quantiteLot: 1 + i % 9,
          codeCip: (8200000 + i * 97).toString(),
          valeurVente: 1500,
          valeurAchat: 1000,
        ),
    ];
