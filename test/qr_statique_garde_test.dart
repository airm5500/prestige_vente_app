// NON-RÉGRESSION (garde-fous) — 5.6.0 : QR statique des modes de règlement. Le QR du mode choisi est amené à l'écran
// (paiement simple et paiement en deux modes) ; les contrôleurs des ventes et les anciens écrans passent par la même
// résolution (qrStatiquePour : type, puis id du mode, image d'abord, copie de la session) ; la page hors ligne ne lit
// rien du serveur ; l'attente des QR est bornée ; aucune image ni contenu de QR n'est journalisé.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String p) => File(p).readAsStringSync();

void main() {
  test('encaissement : vue du mode et parts amenées à l\'écran, attente des QR bornée', () {
    final s = _lire('lib/ventes/prevente/encaissement_page.dart');
    expect(s, contains('key: _cleVueMode'));
    expect(s, contains('Scrollable.ensureVisible'));
    expect(s, contains('_clesParts.putIfAbsent(id, GlobalKey.new)'));
    expect(s, contains('const Duration attenteQr = Duration(seconds: 6)'));
    expect(RegExp(r'_actions\.qrFor\(').allMatches(s).length, 2, reason: 'paiement simple et part d\'un autre mode');
  });

  test('même résolution partout (Pré-vente / Vente, Assurance, anciens écrans)', () {
    for (final p in ['lib/ventes/prevente/vente_controller.dart', 'lib/ventes/assurance/assurance_controller.dart']) {
      expect(_lire(p), contains('qrStatiquePour(methodId, [_qr, QrStatiquesSession.liste])'), reason: p);
      expect(_lire(p), contains('QrStatiquesSession.retenir(value)'), reason: p);
    }
    expect(_lire('lib/screens/pre_vente/tabs/vente_tab.dart'), contains('qrStatiquePour(method.id, [paymentQrMethods])'));
    expect(_lire('lib/screens/assurance_sale/widgets/assurance_summary_footer.dart'), contains('qrStatiquePour(paymentMethod.id'));
    expect(_lire('lib/providers/sale_provider.dart'), contains('QrStatiquesSession.retenir(_paymentMethodsWithQr)'));
    expect(_lire('lib/ventes/prevente/vente_screen.dart'), contains('qrFor: c.qrFor,'), reason: 'hors ligne : copie de la session');
  });

  test('aucune image de QR ni contenu journalisé', () {
    for (final p in ['lib/api/models/payment_method_qr.dart', 'lib/ventes/prevente/encaissement_page.dart']) {
      final s = _lire(p);
      expect(s.contains('debugPrint('), isFalse, reason: p);
      expect(RegExp(r'journal\w*\([^)]*qr', caseSensitive: false).hasMatch(s), isFalse, reason: p);
    }
  });
}
