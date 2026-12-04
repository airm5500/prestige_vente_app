// NON-RÉGRESSION (garde-fous) — 5.7.0 : retours du pharmacien du 30/11.
//  - QR des modes : les deux lectures de GET v1/modereglement/all (ancienne interface / aperçu, nouvelle interface)
//    passent par QrImagesModes.completer ; aucune image ni adresse journalisée ;
//  - vue de validation finale : chaque validation de la page d'encaissement (un mode, deux modes) passe par elle,
//    sauf l'agrégateur B3 (paiement déjà confirmé) ; l'agrégateur (lib/paiements) n'est pas modifié ;
//  - Prestige Pointage, téléphone de l'employé : aucun écran de vente ni de Prestige Mobile importé ;
//  - contrôle des BL : aucun droit retiré sans réponse du serveur (droits connus exigés).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('QR : images lues par leur adresse dans les deux lectures de la liste ; rien au journal', () {
    expect(_lire('lib/api/api_service.dart'), contains('QrImagesModes.completer(_dio, methods)'));
    expect(_lire('lib/ventes/core/vente_gateway.dart'), contains('QrImagesModes.completer(_dio, value)'));
    final q = _lire('lib/api/qr_images_modes.dart');
    expect(q.contains('debugPrint('), isFalse);
    expect(q.contains('journalErreur('), isFalse);
    expect(q, contains('parallele = 3'));
  });

  test('vue de validation finale : un mode et deux modes ; B3 sans vue ; rien envoyé avant', () {
    final s = _lire('lib/ventes/prevente/encaissement_page.dart');
    expect(RegExp(r'await _confirmerFinale\(').allMatches(s).length, 2, reason: 'un mode, deux modes');
    expect(s, contains('await _validate(m, confirmer: false);'), reason: 'B3 : paiement déjà confirmé');
    final i = s.indexOf('Future<void> _validate(PaymentMethod method');
    final corps = s.substring(i, s.indexOf('Future<void> _validateMulti', i));
    expect(corps.indexOf('_confirmerFinale'), lessThan(corps.indexOf('_submit(')), reason: 'vue AVANT tout envoi');
  });

  test('Prestige Pointage (téléphone de l\'employé) : aucun écran de vente ni de Prestige Mobile', () {
    for (final f in Directory('lib/prestigepointage/employe').listSync().whereType<File>()) {
      final s = f.readAsStringSync();
      for (final interdit in ['/ventes/', '/accueil/', 'screens/home', 'main.dart', 'connexion/connexion_screen']) {
        expect(s.contains(interdit), isFalse, reason: '${f.path} : $interdit');
      }
      expect(s.contains('debugPrint('), isFalse, reason: f.path);
    }
    // 1.4.2 : l'usage « borne » ne décide plus de l'écran (application de l'employé seulement) : il n'est lu que par la
    // migration d'une ancienne borne (avant : ModePointage.charger() au lancement).
    expect(_lire('lib/main_pointage.dart'), contains('PointageApp.ancienneBorne.charger()'));
    expect(_lire('lib/main_pointage.dart'), isNot(contains('ModePointage.charger()')));
  });

  test('contrôle des BL : droits du profil seulement quand ils sont connus', () {
    final s = _lire('lib/reception/controle_bl_serveur.dart');
    expect(s, contains('_centralise && _droits.connus ? _droits.droits.contains(d) : null'));
  });
}
