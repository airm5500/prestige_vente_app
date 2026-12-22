// lib/reception/ecarts_compenses.dart
// 5.19.0 — Pointage BL : écarts qui se compensent peut-être (demande du pharmacien du 22/12 : « une confusion à la
// vente ou à l'entrée donne -1 sur A et +1 sur B »).
//
// Règle PURE (sans écran, sans réseau, testée : test/ecarts_compenses_5190_test.dart) :
//  1. candidates : lignes du BL contrôlées EN ÉCART ; une paire = deux lignes d'écarts de même valeur absolue et de
//     signe opposé (A -n, B +n) ;
//  2. score de vraisemblance (plus il est haut, plus la confusion est probable) :
//       - même racine de désignation (premier mot du nom) : +4 ; la différence dit « même produit, autre dosage »
//         (chiffres / unités), « même produit, autre forme » (CPR, GEL, SIROP…), les deux, ou « même nom,
//         présentation différente » ; sinon racines proches (5 premières lettres communes) : +2 « noms proches » ;
//       - même emplacement : +2 ; emplacement voisin (même nom, numéro qui se suit : « RAYON A1 » / « RAYON A2 ») : +1 ;
//       - prix de vente proches (écart d'au plus 15 %) : +1 ;
//       - quantité vendue ou entrée non nulle sur l'une des deux lignes : +1 si elle va dans le sens d'une confusion
//         (vente sur la ligne en plus, entrée sur la ligne en moins), +0,5 sinon ;
//     une paire n'est proposée qu'à partir de [seuilPaire] (2) : deux écarts opposés sans aucun indice ne sont pas
//     rapprochés ;
//  3. appariement GLOUTON par score décroissant (à égalité : plus grand écart, puis ordre des lignes) ; une ligne
//     n'est jamais utilisée deux fois.
// Jamais de correction automatique : c'est une piste « à vérifier », affichée sous la ligne et dans le PDF.
import 'package:prestige_vente_app/api/models/bon_livraison_item.dart';
import 'package:prestige_vente_app/reception/mouvements_pointage.dart';

/// Ligne du BL vue par la règle (valeurs déjà calculées par l'écran ou le rapport).
class LigneEcart {
  final String id;
  final String designation;
  final String zone;
  final int prix;

  /// Écart = compté - stock de référence (non nul pour une candidate).
  final int ecart;
  final MouvementsLigne? mouvement;
  const LigneEcart({required this.id, required this.designation, this.zone = '', this.prix = 0, required this.ecart, this.mouvement});
}

/// Indice qui rapproche deux lignes.
enum IndicePaire {
  autreDosage('même produit, autre dosage'),
  autreForme('même produit, autre forme'),
  autreDosageForme('même produit, autre dosage et autre forme'),
  memeNom('même nom, présentation différente'),
  nomsProches('noms proches'),
  memeEmplacement('même emplacement'),
  emplacementVoisin('emplacement voisin'),
  prixProches('prix proches'),
  mouvement('vente ou entrée sur l\'une des lignes');

  const IndicePaire(this.libelle);
  final String libelle;
}

/// Deux lignes dont les écarts se compensent peut-être.
class PaireEcarts {
  /// Ligne en moins (écart < 0) et ligne en plus (écart > 0).
  final LigneEcart moins;
  final LigneEcart plus;
  final double score;
  final List<IndicePaire> indices;
  const PaireEcarts({required this.moins, required this.plus, required this.score, required this.indices});

  /// Valeur absolue commune des deux écarts.
  int get valeur => plus.ecart;

  /// « même produit, autre dosage, même emplacement ».
  String get libelle => indices.map((i) => i.libelle).join(', ');

  /// Paire probable (indice de nom et un autre indice au moins) ; sinon possible.
  bool get probable => score >= 5;

  /// L'autre ligne de la paire.
  LigneEcart autre(String id) => id == moins.id ? plus : moins;

  @override
  String toString() => 'PaireEcarts(${moins.id} ${moins.ecart} <-> ${plus.id} +${plus.ecart}, $score, $libelle)';
}

/// Score minimal d'une paire proposée.
const double seuilPaire = 2;

// ---------------------------------------------------------------------------
// Analyse des désignations et des emplacements
// ---------------------------------------------------------------------------

const Map<String, String> _accents = {
  'À': 'A', 'Â': 'A', 'Ä': 'A', 'Á': 'A', 'Ã': 'A', 'Ç': 'C', 'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E', 'Î': 'I', 'Ï': 'I',
  'Í': 'I', 'Ô': 'O', 'Ö': 'O', 'Ó': 'O', 'Õ': 'O', 'Ù': 'U', 'Û': 'U', 'Ü': 'U', 'Ú': 'U', 'Ÿ': 'Y', 'Œ': 'OE', 'Æ': 'AE',
};

/// Majuscules sans accents, ponctuation remplacée par des espaces, mots séparés.
List<String> motsDesignation(String s) {
  final b = StringBuffer();
  for (final c in s.toUpperCase().split('')) {
    b.write(_accents[c] ?? c);
  }
  return b.toString().split(RegExp(r'[^A-Z0-9%]+')).where((m) => m.isNotEmpty).toList();
}

/// Unités de dosage ou de contenance (mot isolé après un nombre : « 500 MG »).
const Set<String> _unites = {
  'MG', 'G', 'GR', 'KG', 'MCG', 'UG', 'ML', 'CL', 'L', 'UI', 'U', 'M', 'MUI', '%', 'MMOL', 'MEQ', 'DOSE', 'DOSES',
};

/// Mots de forme galénique (abréviations courantes des désignations).
const Set<String> _formes = {
  'CP', 'CPR', 'CPS', 'COMP', 'COMPRIME', 'COMPRIMES', 'PELL', 'PELLICULE', 'PELLICULES', 'SEC', 'SECABLE', 'GEL', 'GELU',
  'GELULE', 'GELULES', 'GLE', 'GLES', 'CAPS', 'CAPSULE', 'CAPSULES', 'SIR', 'SIROP', 'SACH', 'SACHET', 'SACHETS', 'SUPPO',
  'SUPPOS', 'SUPPOSITOIRE', 'SUPPOSITOIRES', 'INJ', 'INJECTABLE', 'AMP', 'AMPOULE', 'AMPOULES', 'SOL', 'SOLUTION', 'BUV',
  'BUVABLE', 'SUSP', 'SUSPENSION', 'CREME', 'CR', 'PDE', 'POMMADE', 'COLLYRE', 'COLL', 'SPRAY', 'PULV', 'GTT', 'GTTES',
  'GOUTTES', 'EFF', 'EFFERV', 'EFFERVESCENT', 'ORODISP', 'ORODISPERSIBLE', 'LP', 'LM', 'PATCH', 'OVULE', 'OVULES', 'FL',
  'FLACON', 'TUBE', 'GRANULES', 'GRAN', 'PDR', 'POUDRE', 'LYOPH', 'NASAL', 'AUR', 'OPH', 'VAG', 'RECT', 'ENF', 'NRS',
  'ADULTE', 'ADULTES', 'PED', 'PEDIATRIQUE',
};

bool _aChiffre(String m) => m.contains(RegExp(r'[0-9]'));

/// Racine de la désignation : premier mot d'au moins 3 lettres sans chiffre (« DOLIPRANE »), vide sinon.
String racineDesignation(String designation) {
  for (final m in motsDesignation(designation)) {
    if (m.length >= 3 && !_aChiffre(m) && !_formes.contains(m)) return m;
  }
  return '';
}

({Set<String> dosage, Set<String> forme, Set<String> autres}) _parties(List<String> mots, String racine) {
  final dosage = <String>{}, forme = <String>{}, autres = <String>{};
  var racineVue = false;
  for (final m in mots) {
    if (!racineVue && m == racine) {
      racineVue = true;
      continue;
    }
    if (_aChiffre(m) || _unites.contains(m)) {
      dosage.add(m);
    } else if (_formes.contains(m)) {
      forme.add(m);
    } else {
      autres.add(m);
    }
  }
  return (dosage: dosage, forme: forme, autres: autres);
}

bool _memeEnsemble(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

/// Indice de nom entre deux désignations, avec ses points ; null : noms sans rapport.
(IndicePaire, double)? indiceNom(String a, String b) {
  final ra = racineDesignation(a), rb = racineDesignation(b);
  if (ra.isEmpty || rb.isEmpty) return null;
  if (ra == rb) {
    final pa = _parties(motsDesignation(a), ra), pb = _parties(motsDesignation(b), rb);
    final dosage = !_memeEnsemble(pa.dosage, pb.dosage);
    final forme = !_memeEnsemble(pa.forme, pb.forme);
    if (dosage && forme) return (IndicePaire.autreDosageForme, 4);
    if (dosage) return (IndicePaire.autreDosage, 4);
    if (forme) return (IndicePaire.autreForme, 4);
    return (IndicePaire.memeNom, 4);
  }
  var commun = 0;
  while (commun < ra.length && commun < rb.length && ra[commun] == rb[commun]) {
    commun++;
  }
  return commun >= 5 ? (IndicePaire.nomsProches, 2) : null;
}

bool _zoneConnue(String z) {
  final t = motsDesignation(z).join(' ');
  return t.isNotEmpty && t != 'NON DEFINI' && t != 'AUCUN' && t != 'SANS';
}

/// Indice d'emplacement : même emplacement (+2), voisin (+1) ou rien.
(IndicePaire, double)? indiceEmplacement(String a, String b) {
  if (!_zoneConnue(a) || !_zoneConnue(b)) return null;
  final za = motsDesignation(a).join(' '), zb = motsDesignation(b).join(' ');
  if (za == zb) return (IndicePaire.memeEmplacement, 2);
  final ma = RegExp(r'^(.*?)(\d+)$').firstMatch(za), mb = RegExp(r'^(.*?)(\d+)$').firstMatch(zb);
  if (ma != null && mb != null && ma.group(1) == mb.group(1)) {
    final d = (int.parse(ma.group(2)!) - int.parse(mb.group(2)!)).abs();
    if (d == 1) return (IndicePaire.emplacementVoisin, 1);
  }
  return null;
}

/// Prix proches : écart d'au plus 15 % du plus grand.
bool prixProches(int a, int b) {
  if (a <= 0 || b <= 0) return false;
  final hi = a > b ? a : b, lo = a > b ? b : a;
  return (hi - lo) <= hi * 0.15;
}

// ---------------------------------------------------------------------------
// Règle
// ---------------------------------------------------------------------------

/// Score et indices d'une paire candidate ([moins] : écart < 0, [plus] : écart > 0, même valeur absolue).
({double score, List<IndicePaire> indices}) evaluerPaire(LigneEcart moins, LigneEcart plus) {
  var score = 0.0;
  final indices = <IndicePaire>[];
  final nom = indiceNom(moins.designation, plus.designation);
  if (nom != null) {
    score += nom.$2;
    indices.add(nom.$1);
  }
  final empl = indiceEmplacement(moins.zone, plus.zone);
  if (empl != null) {
    score += empl.$2;
    indices.add(empl.$1);
  }
  if (prixProches(moins.prix, plus.prix)) {
    score += 1;
    indices.add(IndicePaire.prixProches);
  }
  final mm = moins.mouvement, mp = plus.mouvement;
  final sens = (mp?.vendu ?? 0) > 0 || (mm?.entre ?? 0) > 0; // vente de B au lieu de A, ou entrée de A au lieu de B
  final autre = !(mm?.vide ?? true) || !(mp?.vide ?? true);
  if (sens || autre) {
    score += sens ? 1 : 0.5;
    indices.add(IndicePaire.mouvement);
  }
  return (score: score, indices: indices);
}

/// Paires d'écarts qui se compensent peut-être, de la plus probable à la moins probable. Une ligne n'apparaît que dans
/// une paire au plus. [lignes] : lignes en écart (les écarts nuls sont ignorés), dans l'ordre de l'écran.
List<PaireEcarts> ecartsCompenses(Iterable<LigneEcart> lignes, {double seuil = seuilPaire}) {
  final liste = lignes.where((l) => l.ecart != 0).toList();
  final ordre = {for (var i = 0; i < liste.length; i++) liste[i].id: i};
  final candidates = <PaireEcarts>[];
  for (final m in liste.where((l) => l.ecart < 0)) {
    for (final p in liste.where((l) => l.ecart == -m.ecart)) {
      if (p.id == m.id) continue;
      final e = evaluerPaire(m, p);
      if (e.score >= seuil) candidates.add(PaireEcarts(moins: m, plus: p, score: e.score, indices: e.indices));
    }
  }
  int rang(PaireEcarts p) {
    final a = ordre[p.moins.id]!, b = ordre[p.plus.id]!;
    return a < b ? a : b;
  }

  candidates.sort((x, y) {
    final s = y.score.compareTo(x.score);
    if (s != 0) return s;
    final v = y.valeur.compareTo(x.valeur);
    if (v != 0) return v;
    final r = rang(x).compareTo(rang(y));
    if (r != 0) return r;
    return (ordre[x.plus.id]! + ordre[x.moins.id]!).compareTo(ordre[y.plus.id]! + ordre[y.moins.id]!);
  });
  final pris = <String>{};
  final retenues = <PaireEcarts>[];
  for (final c in candidates) {
    if (pris.contains(c.moins.id) || pris.contains(c.plus.id)) continue;
    pris
      ..add(c.moins.id)
      ..add(c.plus.id);
    retenues.add(c);
  }
  return retenues;
}

/// Paire de chaque ligne appariée (les deux lignes de la paire pointent vers elle).
Map<String, PaireEcarts> pairesParLigne(Iterable<PaireEcarts> paires) => {
      for (final p in paires) ...{p.moins.id: p, p.plus.id: p},
    };

/// Écart signé pour l'affichage : « +1 », « -1 ».
String ecartSigne(int e) => e > 0 ? '+$e' : '$e';

/// Texte sous la ligne [id] : « Peut-être confondu avec <B> (+1) ».
String textePeutEtreConfondu(PaireEcarts p, String id) {
  final b = p.autre(id);
  final nom = b.designation.trim().isEmpty ? 'une autre ligne' : b.designation.trim();
  return 'Peut-être confondu avec $nom (${ecartSigne(b.ecart)})';
}

/// Lignes du BL en écart vues par la règle : contrôlées, écart = compté - stock de référence ([comparaison] :
/// 'theorique' | 'machine', le paramètre « Comparaison » de l'écran et du rapport), dans l'ordre de [items].
List<LigneEcart> lignesEcartDuBl(List<BonLivraisonItem> items, Map<String, int> comptees, String comparaison,
    {MouvementsLigne? Function(String id)? mouvement}) {
  return [
    for (final i in items)
      if (comptees[i.id] case final q?)
        if (q - (comparaison == 'machine' ? i.stockFinal : i.stockFinalTheorique) != 0)
          LigneEcart(
            id: i.id,
            designation: i.nomProduit,
            zone: i.zoneGeoName,
            prix: i.prixVente,
            ecart: q - (comparaison == 'machine' ? i.stockFinal : i.stockFinalTheorique),
            mouvement: mouvement?.call(i.id),
          ),
  ];
}
