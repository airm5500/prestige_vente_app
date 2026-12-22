// lib/api/models/sale.dart
// 09/11/2025 20:45 (Ajout strREF manquant)
import 'package:prestige_vente_app/paiements/prevente_payee.dart';
import 'package:prestige_vente_app/api/models/reference_tp.dart';
class SaleItemDetail {
  final String lgPREENREGISTREMENTDETAILID;
  final String lgFAMILLEID;
  final String strNAME;
  final String intCIP;
  final int intQUANTITY;
  final int intPRICEUNITAIR;
  final int intPRICE;
  // MODIFICATION : Ajout du champ de référence
  final String strREF;

  /// 5.20.0 — `referencesTp` de la ligne (vente assurance, KEY_PRIX_REF_CAISSE = 1) ; null si le serveur ne l'envoie
  /// pas (serveur ancien, fonction inactive, autre type de vente) : rien ne change alors.
  final List<ReferenceTp>? referencesTp;

  /// 5.20.0 — ligne cochée « C » (au comptant) d'une vente assurance : aucune saisie de prise en charge.
  final bool comptant;

  SaleItemDetail({
    required this.lgPREENREGISTREMENTDETAILID,
    required this.lgFAMILLEID,
    required this.strNAME,
    required this.intCIP,
    required this.intQUANTITY,
    required this.intPRICEUNITAIR,
    required this.intPRICE,
    // MODIFICATION : Ajout au constructeur
    required this.strREF,
    this.referencesTp,
    this.comptant = false,
  });

  factory SaleItemDetail.fromJson(Map<String, dynamic> json) {
    return SaleItemDetail(
      lgPREENREGISTREMENTDETAILID: json['lgPREENREGISTREMENTDETAILID'] ?? '',
      lgFAMILLEID: json['lgFAMILLEID'] ?? '',
      strNAME: json['strNAME'] ?? '',
      intCIP: json['intCIP'] ?? '',
      intQUANTITY: json['intQUANTITY'] ?? 0,
      intPRICEUNITAIR: json['intPRICEUNITAIR'] ?? 0,
      intPRICE: json['intPRICE'] ?? 0,
      // MODIFICATION : Lecture depuis le JSON
      strREF: json['strREF'] ?? '',
      referencesTp: ReferenceTp.listeDepuis(json['referencesTp'], detailId: '${json['lgPREENREGISTREMENTDETAILID'] ?? ''}'),
      comptant: json['comptant'] == true,
    );
  }
}

class SaleSummary {
  final int montant;
  final int remise;
  final int montantNet;
  final String venteId;
  final String reference;
  final int marge;
  final int montantTva;
  // Ajoutez d'autres champs de l'objet 'data' ici si nécessaire

  SaleSummary({
    this.montant = 0,
    this.remise = 0,
    this.montantNet = 0,
    this.venteId = '',
    this.reference = '',
    this.marge = 0,
    this.montantTva = 0,
  });

  factory SaleSummary.fromNetResponse(Map<String, dynamic> json) {
    final data = json['data'] as Map<String, dynamic>? ?? {};
    return SaleSummary(
      montant: data['montant'] ?? 0,
      remise: data['remise'] ?? 0,
      montantNet: data['montantNet'] ?? 0,
      marge: data['marge'] ?? 0,
      montantTva: data['montantTva'] ?? 0,
      venteId: json['lgPREENREGISTREMENTID'] ?? '',
      reference: json['strREF'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'montant': montant,
      'remise': remise,
      'montantNet': montantNet,
      'marge': marge,
      'montantTva': montantTva,
      'tierspayants': [], // Champ requis par l'API
    };
  }
}

class SaleLine {
  final String lgPREENREGISTREMENTDETAILID; // ID de la ligne
  final String lgFAMILLEID; // ID du produit
  final String strNAME;
  final int intPRICE; // Prix Total Ligne
  final int intPRICEUNITAIR; // PU
  final int intQUANTITY;

  SaleLine({
    required this.lgPREENREGISTREMENTDETAILID,
    required this.lgFAMILLEID,
    required this.strNAME,
    required this.intPRICE,
    required this.intPRICEUNITAIR,
    required this.intQUANTITY,
  });

  factory SaleLine.fromJson(Map<String, dynamic> json) {
    return SaleLine(
      lgPREENREGISTREMENTDETAILID: json['lgPREENREGISTREMENTDETAILID'] ?? '',
      lgFAMILLEID: json['lgFAMILLEID'] ?? '',
      strNAME: json['strNAME'] ?? '',
      intPRICE: (json['intPRICE'] as num?)?.toInt() ?? 0,
      intPRICEUNITAIR: (json['intPRICEUNITAIR'] as num?)?.toInt() ?? 0,
      intQUANTITY: (json['intQUANTITY'] as num?)?.toInt() ?? 0,
    );
  }
}

class PreventeListItem {
  final String lgPREENREGISTREMENTID;
  final String heure;
  final String dtUPDATED;
  final int intPRICE;
  final String strREF;
  final String userFullName;
  final String lgTYPEVENTEID;

  /// 4.15.0 (demande 62) : prévente déjà payée par mobile money (champ `paiementMobile` du serveur qui l'envoie,
  /// avec `typeReglementAttente`) ; null : serveur sans la demande 62, ou prévente non payée.
  final PreventePayee? paiementMobile;

  PreventeListItem({
    required this.lgPREENREGISTREMENTID,
    required this.heure,
    required this.dtUPDATED,
    required this.intPRICE,
    required this.strREF,
    required this.userFullName,
    required this.lgTYPEVENTEID,
    this.paiementMobile,
  });

  factory PreventeListItem.fromJson(Map<String, dynamic> json) {
    return PreventeListItem(
      lgPREENREGISTREMENTID: json['lgPREENREGISTREMENTID'] ?? '',
      heure: json['heure'] ?? '',
      dtUPDATED: json['dtUPDATED'] ?? '',
      intPRICE: json['intPRICE'] ?? 0,
      strREF: json['strREF'] ?? '',
      userFullName: json['userFullName'] ?? '',
      lgTYPEVENTEID: json['lgTYPEVENTEID'] ?? '',
      paiementMobile: PreventePayee.depuisVente(json),
    );
  }
}

class PaymentMethod {
  final String id;
  final String name;

  PaymentMethod({required this.id, required this.name});

  factory PaymentMethod.fromJson(Map<String, dynamic> json) {
    return PaymentMethod(
      id: json['lgTYPEREGLEMENTID'] ?? '',
      name: json['strNAME'] ?? '',
    );
  }
}