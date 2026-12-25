// NON-RÉGRESSION (garde-fous) — Prestige Pointage 1.4.3 (décision du pharmacien : « oui efface les empreintes de
// l'ancienne borne ») :
//  - version 1.4.3+9 ; Prestige Mobile V3 INCHANGÉE (5.7.1+59) : aucun code partagé modifié ;
//  - les clés effacées sont EXACTEMENT celles de lib/rh (modèles d'empreinte du stockage sécurisé, état du partage),
//    dans le stockage de Prestige Pointage (Prestige Mobile est une autre application : autre stockage) ;
//  - effacement AVANT la lecture et l'envoi de la file (elle n'en a pas besoin : corps du pointage sans modèle ni
//    copie des employés) ; marque de nettoyage retirée seulement si tout a réussi ; rien de journalisé.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/ancienne_borne.dart';
import 'package:prestige_vente_app/rh/empreintes_partagees.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('versions : Prestige Pointage 1.4.3+9 puis 1.5.0+10 puis 1.5.1+11 puis 1.5.2+12 puis 1.5.3+13 ; Prestige Mobile V3 5.7.1+59 puis 5.8.0+60 puis 5.8.0+60 (code partagé de 1.5.0) puis 5.8.1+61 puis 5.9.0+62 puis 5.10.0+63 puis 5.11.0+64 puis 5.12.0+65 puis 5.13.0+66 puis 5.14.0+67 puis 5.15.0+68 puis 5.15.1+69 puis 5.16.0+70 puis 5.17.0+71 puis 5.18.0+72 puis 5.19.0+73 puis 5.20.0+74 puis 5.21.0+75 puis 5.22.0+76 puis 5.23.0+77 puis 5.24.0+78 puis 5.25.0+79 puis 5.26.0+80 puis 5.27.0+81 puis 5.28.0+82 ; note de version', () {
    final p = _lire('android/app/prestigepointage-version.properties');
    expect(RegExp(r'^nomVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '1.5.3');
    expect(RegExp(r'^codeVersion=(.+)$', multiLine: true).firstMatch(p)!.group(1)!.trim(), '13');
    expect(RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(_lire('pubspec.yaml'))!.group(1), '5.28.0+82');
    expect(File('docs/prestigepointage/NOTE_VERSION_1.4.3.md').existsSync(), isTrue);
  });

  test('clés effacées = celles de lib/rh (inchangé) : modèles d\'empreinte et état du partage', () {
    expect(_lire('lib/rh/identification.dart'), contains("static const _cle = '${AncienneBorne.cleEmpreintes}';"));
    expect(AncienneBorne.prefPartageEmpreintes, EmpreintesPartagees.pref);
    expect(_lire('lib/rh/rh_store.dart'), contains("await txn.delete('rh_employes');"), reason: 'viderEmployes : copie des employés');
  });

  test('la file n\'a pas besoin des modèles ni de la copie des employés : effacement avant la lecture de la file', () {
    final corps = RegExp(r'Map<String, dynamic> get corps => \{[\s\S]*?\};').firstMatch(_lire('lib/rh/rh_models.dart'))!.group(0)!;
    for (final c in ["'id'", "'employeId'", "'jour'", "'heure'", "'sens'", "'motif'"]) {
      expect(corps, contains(c));
    }
    expect(corps, isNot(contains('modele')));
    final m = _lire('lib/prestigepointage/ancienne_borne.dart');
    final charger = RegExp(r'Future<void> charger\(\) async \{[\s\S]*?\n  \}').firstMatch(m)!.group(0)!;
    expect(charger.indexOf('await nettoyer('), greaterThan(0));
    expect(charger.indexOf('await nettoyer('), lessThan(charger.indexOf('_lireFile(')), reason: 'effacé tout de suite, sans attendre la file');
    final n = RegExp(r'Future<bool> nettoyer\([\s\S]*?\n  \}').firstMatch(m)!.group(0)!;
    expect(n.indexOf('if (ok) {'), lessThan(n.indexOf('remove(prefNettoyage)')), reason: 'marque retirée seulement après réussite');
    expect(n, contains('.timeout('), reason: 'jamais bloquant');
    expect(m, isNot(contains(RegExp(r'\b(debugPrint|print)\('))));
    expect(n, isNot(contains('journal')));
  });
}
