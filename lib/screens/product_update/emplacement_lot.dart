// lib/screens/product_update/emplacement_lot.dart
// 5.12.0 (17/12/2026) : menu Mise à jour Emplacement, mode « Par emplacement » : on choisit l'emplacement cible,
// on scanne (ou cherche au clavier) les produits, puis « Valider » met à jour les produits UN PAR UN avec la route
// existante (POST fichearticle/produit/update-lite-info, { id, rayonId }). Une erreur ne bloque pas les suivants ;
// les produits mis à jour quittent la liste, ceux en erreur y restent pour réessayer.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:prestige_vente_app/api/models/product.dart';
import 'package:prestige_vente_app/api/models/rayon.dart';

/// Pseudo-emplacement « Tous » ajouté par GET common/rayons (CommonRessource.loadRayons) pour les filtres : ce n'est
/// pas une zone géographique. L'envoyer viderait l'emplacement du produit (em.find(TZoneGeographique, "ALL") → null).
const String rayonTousId = 'ALL';

/// Emplacement qu'un produit peut recevoir : identifiant et libellé renseignés, jamais « Tous ».
bool rayonAssignable(Rayon r) => r.id.trim().isNotEmpty && r.id.trim() != rayonTousId && r.libelle.trim().isNotEmpty;

/// Emplacements proposés, filtrés par la saisie (« contient », sans tenir compte de la casse ni des accents simples).
List<Rayon> filtrerRayons(List<Rayon> rayons, String saisie) {
  final q = _plat(saisie.trim());
  final ok = rayons.where(rayonAssignable);
  if (q.isEmpty) return ok.toList();
  final debut = <Rayon>[];
  final dedans = <Rayon>[];
  for (final r in ok) {
    final l = _plat(r.libelle);
    if (l.startsWith(q)) {
      debut.add(r);
    } else if (l.contains(q)) {
      dedans.add(r);
    }
  }
  return [...debut, ...dedans]; // ceux qui commencent par la saisie d'abord
}

String _plat(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c');

/// Longueur max du champ de scan : un DataMatrix GS1 complet (GTIN, lot, date, série) dépasse 60 caractères.
const int lotSaisieMax = 120;

final RegExp _controleSaufGs = RegExp(r'[\x00-\x1C\x1E\x1F\x7F]');

/// Filtres du champ de scan : séparateur GS (FNC1) d'un DataMatrix rendu visible (« ␝ ») au lieu d'être supprimé
/// (comme la recherche de l'accueil), autres caractères de contrôle retirés, longueur bornée.
final List<TextInputFormatter> lotSaisieFormatters = [
  const _GsVisible(),
  FilteringTextInputFormatter.deny(_controleSaufGs),
  LengthLimitingTextInputFormatter(lotSaisieMax),
];

class _GsVisible extends TextInputFormatter {
  const _GsVisible();
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.text.contains('\u001d') ? newValue.copyWith(text: newValue.text.replaceAll('\u001d', '␝')) : newValue;
}

/// Saisie nettoyée (scan ou clavier) : contrôles retirés (GS gardé visible), espaces aux bords, longueur bornée.
String nettoyerSaisieLot(String raw) {
  var s = raw.replaceAll('\u001d', '␝').replaceAll(_controleSaufGs, '').trim();
  if (s.length > lotSaisieMax) s = s.substring(0, lotSaisieMax).trim();
  return s;
}

/// Clé d'un produit dans la liste (doublons) : identifiant Prestige, sinon le CIP.
String cleProduit(ProductSearchResult p) => p.lgFAMILLEID.trim().isNotEmpty ? p.lgFAMILLEID.trim() : 'cip:${p.intCIP.trim()}';

enum EtatLigneLot { attente, envoi, ok, erreur }

class LigneLot {
  final ProductSearchResult produit;
  EtatLigneLot etat = EtatLigneLot.attente;
  String? message;
  LigneLot(this.produit);
  String get cle => cleProduit(produit);

  /// Emplacement actuel connu (libellé de la recherche), vide sinon.
  String get emplacementActuel => produit.strLIBELLEE.trim();
}

enum AjoutLot { ajoute, doublon, sansIdentifiant, envoiEnCours }

/// Résultat d'une validation : produits mis à jour et produits en erreur (restés dans la liste).
class ResumeLot {
  final Rayon cible;
  final int reussis;
  final int erreurs;
  final bool interrompu;
  const ResumeLot({required this.cible, required this.reussis, required this.erreurs, this.interrompu = false});
}

/// Mise à jour d'UN produit : null si enregistré, sinon le message d'erreur à afficher sur la ligne.
typedef MajEmplacementProduit = Future<String?> Function(ProductSearchResult produit, Rayon cible);

/// Liste de produits à ranger dans un emplacement cible.
class LotEmplacement extends ChangeNotifier {
  Rayon? _cible;
  final List<LigneLot> _lignes = [];
  bool _envoi = false;
  bool _arret = false;
  int _traites = 0;
  int _total = 0;

  Rayon? get cible => _cible;
  List<LigneLot> get lignes => List.unmodifiable(_lignes);
  int get nombre => _lignes.length;
  bool get envoi => _envoi;

  /// Progression de l'envoi en cours : produits traités / produits envoyés.
  int get traites => _traites;
  int get total => _total;

  bool get peutValider => !_envoi && _cible != null && _lignes.isNotEmpty;

  void choisirCible(Rayon r) {
    if (_envoi || !rayonAssignable(r)) return;
    _cible = r;
    notifyListeners();
  }

  void oublierCible() {
    if (_envoi) return;
    _cible = null;
    notifyListeners();
  }

  /// Ligne déjà présente pour ce produit (doublon), null sinon.
  LigneLot? ligneDe(ProductSearchResult p) {
    final c = cleProduit(p);
    for (final l in _lignes) {
      if (l.cle == c) return l;
    }
    return null;
  }

  /// Ajoute le produit en tête de liste (le dernier scanné reste visible). Un doublon n'est pas ajouté.
  AjoutLot ajouter(ProductSearchResult p) {
    if (_envoi) return AjoutLot.envoiEnCours;
    if (p.lgFAMILLEID.trim().isEmpty) return AjoutLot.sansIdentifiant;
    if (ligneDe(p) != null) return AjoutLot.doublon;
    _lignes.insert(0, LigneLot(p));
    notifyListeners();
    return AjoutLot.ajoute;
  }

  bool retirer(String cle) {
    if (_envoi) return false;
    final n = _lignes.length;
    _lignes.removeWhere((l) => l.cle == cle);
    if (_lignes.length == n) return false;
    notifyListeners();
    return true;
  }

  void vider() {
    if (_envoi) return;
    _lignes.clear();
    notifyListeners();
  }

  /// Arrête l'envoi après le produit en cours (écran fermé).
  void arreter() => _arret = true;

  /// Envoie les produits UN PAR UN, dans l'ordre de la liste. Une erreur (réponse du serveur, réseau, exception) est
  /// notée sur sa ligne et n'empêche pas les suivants. À la fin, les lignes réussies sont retirées.
  /// null : rien à envoyer ou envoi déjà en cours (pas de double envoi).
  Future<ResumeLot?> valider(MajEmplacementProduit maj) async {
    final cible = _cible;
    if (_envoi || cible == null || _lignes.isEmpty) return null;
    _envoi = true;
    _arret = false;
    final aEnvoyer = List<LigneLot>.of(_lignes);
    for (final l in aEnvoyer) {
      l.etat = EtatLigneLot.attente;
      l.message = null;
    }
    _total = aEnvoyer.length;
    _traites = 0;
    notifyListeners();
    var reussis = 0;
    var erreurs = 0;
    var interrompu = false;
    try {
      for (final l in aEnvoyer) {
        if (_arret) {
          interrompu = true;
          break;
        }
        l.etat = EtatLigneLot.envoi;
        notifyListeners();
        String? erreur;
        try {
          erreur = await maj(l.produit, cible);
        } catch (_) {
          erreur = 'Mise à jour impossible. Vérifiez la connexion au serveur.';
        }
        if (erreur == null) {
          l.etat = EtatLigneLot.ok;
          reussis++;
        } else {
          l.etat = EtatLigneLot.erreur;
          l.message = erreur.trim().isEmpty ? 'Échec de la mise à jour de l\'emplacement.' : erreur;
          erreurs++;
        }
        _traites++;
        notifyListeners();
      }
    } finally {
      _lignes.removeWhere((l) => l.etat == EtatLigneLot.ok);
      for (final l in _lignes) {
        if (l.etat == EtatLigneLot.envoi) l.etat = EtatLigneLot.attente;
      }
      _envoi = false;
      notifyListeners();
    }
    return ResumeLot(cible: cible, reussis: reussis, erreurs: erreurs, interrompu: interrompu);
  }
}

/// « 1 produit » / « 3 produits ».
String nProduits(int n) => n <= 1 ? '$n produit' : '$n produits';

/// Texte du résumé de fin d'envoi.
String texteResume(ResumeLot r) {
  final b = StringBuffer();
  if (r.reussis > 0) {
    b.write('${nProduits(r.reussis)} mis à jour dans ${r.cible.libelle}.');
  } else {
    b.write('Aucun produit mis à jour.');
  }
  if (r.erreurs > 0) {
    b.write('\n${nProduits(r.erreurs)} en erreur : ${r.erreurs <= 1 ? 'il reste' : 'ils restent'} dans la liste pour réessayer.');
  }
  if (r.interrompu) b.write('\nEnvoi interrompu : les produits non envoyés restent dans la liste.');
  return b.toString();
}
