// lib/services/recherche_contient.dart
// 5.13.0 — Recherche « contient » dans une liste DÉJÀ CHARGÉE (retour du pharmacien du 18/12 : « permettre la
// recherche par contient, comme ça on peut saisir une partie du code ou du nom »).
//
// Règle commune des listes filtrées sur l'appareil (Pointage BL, Réception BL, Contrôle Livraison) :
//  - chaque mot tapé doit se trouver QUELQUE PART dans les champs de la ligne (numéro, grossiste, commande, nom,
//    CIP…), dans n'importe quel ordre ;
//  - sans tenir compte de la casse ni des accents (« eurapharma » trouve « EURAPHARMA », « creme » trouve « CRÈME ») ;
//  - % et _ tapés comptent comme des espaces (habitude de la recherche « contient » envoyée au serveur).
// Les codes scannés gardent leur traitement propre à chaque écran ; [rangRecherche] place en tête la ligne dont le
// numéro est EXACTEMENT celui tapé ou scanné, puis celles dont le numéro commence par lui.
// Rien n'est journalisé (la saisie peut être un nom de client ou de produit).

const String _avecAccents = 'àâäáãåāçćčéèêëēęěíìîïīñńóòôöõøōúùûüūýÿžšđ';
const String _sansAccents = 'aaaaaaaccceeeeeeeiiiiinnooooooouuuuuyyzsd';

/// Minuscules, sans accents (œ → oe, æ → ae, ß → ss), espaces multiples réduits.
String plierRecherche(String s) {
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final i = _avecAccents.indexOf(c);
    if (i >= 0) {
      b.write(_sansAccents[i]);
    } else if (c == 'œ') {
      b.write('oe');
    } else if (c == 'æ') {
      b.write('ae');
    } else if (c == 'ß') {
      b.write('ss');
    } else {
      b.write(c);
    }
  }
  return b.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

final RegExp _separateursMots = RegExp(r'[\s%_]+');

/// Mots de la saisie, pliés ([plierRecherche]) ; vide si rien à chercher.
List<String> motsRecherche(String saisie) =>
    plierRecherche(saisie).split(_separateursMots).where((m) => m.isNotEmpty).toList();

/// Vrai si TOUS les mots de [saisie] figurent quelque part dans [champs] (n'importe quel ordre, casse et accents
/// ignorés). Saisie vide : tout correspond.
bool contientTousLesMots(String saisie, Iterable<String?> champs) {
  final mots = motsRecherche(saisie);
  if (mots.isEmpty) return true;
  final texte = plierRecherche(champs.whereType<String>().join(' '));
  return mots.every(texte.contains);
}

/// 0 : [code] est exactement la saisie ; 1 : il commence par elle ; 2 : autre correspondance.
int rangRecherche(String saisie, String code) {
  final s = plierRecherche(saisie);
  final c = plierRecherche(code);
  if (s.isEmpty) return 2;
  if (c == s) return 0;
  return c.startsWith(s) ? 1 : 2;
}

/// Lignes de [lignes] qui correspondent à [saisie] ([contientTousLesMots]), dans leur ordre d'origine, sauf que le
/// numéro identique à la saisie passe en tête, puis ceux qui commencent par elle (tri stable).
List<T> filtrerContient<T>(List<T> lignes, String saisie, Iterable<String?> Function(T) champs, {String Function(T)? code}) {
  if (motsRecherche(saisie).isEmpty) return lignes;
  final trouvees = [for (final l in lignes) if (contientTousLesMots(saisie, champs(l))) l];
  if (code == null || trouvees.length < 2) return trouvees;
  final rangs = {for (var i = 0; i < trouvees.length; i++) i: rangRecherche(saisie, code(trouvees[i]))};
  final ordre = List<int>.generate(trouvees.length, (i) => i)
    ..sort((a, b) {
      final d = rangs[a]!.compareTo(rangs[b]!);
      return d != 0 ? d : a.compareTo(b);
    });
  return [for (final i in ordre) trouvees[i]];
}
