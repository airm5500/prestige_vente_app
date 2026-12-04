// UNITAIRES — Prestige Pointage 1.4.1 (serveur : demandes 76, 77 et 78 livrées, branche PRES-/demandes-76-77-pointage,
// acdf470) : pointages au format EXACT du serveur (MobileServiceImpl.pointage : heure, sens, source, date, motif quand
// il est rempli), jour « hier » / « le 28/11 », sortie momentanée d'après le motif du serveur (du jour seulement),
// refus du badge (clé `message`) : « Trop d'affichages … dans 30 s. » (attente lue), « Badge à réimprimer … ».
// Données fictives.
import 'package:flutter_test/flutter_test.dart';
import 'package:prestige_vente_app/prestigepointage/employe/session_employe.dart';
import 'package:prestige_vente_app/rh/rh_models.dart';

void main() {
  // Horloge du téléphone (heure du serveur inconnue : aucune réponse lue) : 1er décembre 2026, 13:10.
  SessionEmploye session() => SessionEmploye(baseUrl: () => 'http://192.168.1.50:8080/prestige/api/v1', horloge: () => DateTime(2026, 12, 1, 13, 10));

  group('demande 76 : date des pointages', () {
    test('format du serveur (acdf470) : heure HH:mm, sens, source, date yyyy-MM-dd ; motif seulement s\'il est rempli', () {
      final p = PointageMobile.fromJson({'heure': '12:30', 'sens': 'SORTIE', 'source': 'MOBILE', 'date': '2026-12-01', 'motif': 'Sortie momentanée'});
      expect(p.date, '2026-12-01');
      expect(p.motif, 'Sortie momentanée');
      final q = PointageMobile.fromJson({'heure': '08:00', 'sens': 'ENTREE', 'source': 'POINTEUSE', 'date': '2026-12-01'});
      expect(q.motif, '');
      expect(q.sourceLabel, 'pointeuse');
    });

    test('jour : du jour → rien ; veille → « hier » ; avant → « le jj/mm » ; sans date (ancien serveur) → rien', () {
      final s = session();
      expect(s.jourServeur, '2026-12-01');
      expect(s.jourDe(const PointageMobile(heure: '08:00', date: '2026-12-01')), '');
      expect(s.jourDe(const PointageMobile(heure: '22:10', date: '2026-11-30')), 'hier');
      expect(s.jourDe(const PointageMobile(heure: '22:10', date: '2026-11-28')), 'le 28/11');
      expect(s.jourDe(const PointageMobile(heure: '22:10')), '');
      expect(s.jourDe(const PointageMobile(heure: '22:10', date: 'illisible')), '');
      expect(s.duJour(const PointageMobile(heure: '22:10')), isTrue, reason: 'tolérant : non daté = comme avant');
      expect(s.duJour(const PointageMobile(heure: '22:10', date: '2026-11-30')), isFalse);
    });

    test('« hier » au changement de mois et d\'année', () {
      final s = SessionEmploye(baseUrl: () => '', horloge: () => DateTime(2027, 1, 1, 0, 5));
      expect(s.jourDe(const PointageMobile(heure: '23:30', date: '2026-12-31')), 'hier');
      final m = SessionEmploye(baseUrl: () => '', horloge: () => DateTime(2026, 3, 1, 6, 0));
      expect(m.jourDe(const PointageMobile(heure: '23:30', date: '2026-02-28')), 'hier');
    });
  });

  group('demande 78 : motif', () {
    test('sortie momentanée reconnue par le motif du serveur (sans mémoire du téléphone)', () {
      final s = session();
      expect(s.estMomentanee(const PointageMobile(heure: '12:30', sens: SensPointage.sortie, date: '2026-12-01', motif: 'Sortie momentanée')), isTrue);
      expect(s.estMomentanee(const PointageMobile(heure: '12:30', sens: SensPointage.sortie, motif: 'sortie momentanee')), isTrue);
      expect(s.estMomentanee(const PointageMobile(heure: '18:00', sens: SensPointage.sortie, date: '2026-12-01')), isFalse);
      expect(s.estMomentanee(const PointageMobile(heure: '13:05', sens: SensPointage.entree, motif: 'Sortie momentanée')), isFalse,
          reason: 'seule une SORTIE est une sortie momentanée');
      expect(s.estMomentanee(const PointageMobile(heure: '09:00', sens: SensPointage.sortie, motif: 'Livraison')), isFalse, reason: 'autre motif');
    });

    test('sans aucun pointage : absent ; heure de sortie inconnue', () {
      final s = session();
      expect(s.etatJournee, EtatJournee.absent);
      expect(s.heureSortieMomentanee, '');
    });
  });

  group('demande 77 : refus du badge', () {
    test('« Trop d\'affichages » reconnu (message exact du serveur) ; « Badge à réimprimer » ne l\'est pas', () {
      expect(IssueBadge.estTropDAffichages('Trop d\'affichages du badge. Réessayez dans 30 s.'), isTrue);
      expect(IssueBadge.estTropDAffichages('Trop d\'affichages du badge. Réessayez dans 2 min.'), isTrue);
      expect(IssueBadge.estTropDAffichages('Badge à réimprimer par l\'administrateur.'), isFalse);
      expect(IssueBadge.estTropDAffichages(''), isFalse);
    });

    test('attente lue dans le message : 30 s, 60 s, 2 min ; illisible → 30 s', () {
      expect(IssueBadge.attenteDe('Trop d\'affichages du badge. Réessayez dans 30 s.'), const Duration(seconds: 30));
      expect(IssueBadge.attenteDe('Trop d\'affichages du badge. Réessayez dans 60 s.'), const Duration(seconds: 60));
      expect(IssueBadge.attenteDe('Trop d\'affichages du badge. Réessayez dans 2 min.'), const Duration(minutes: 2));
      expect(IssueBadge.attenteDe('Trop d\'affichages du badge.'), const Duration(seconds: 30));
    });

    test('issue « trop d\'affichages » : jamais de code, toString sans contenu', () {
      final i = IssueBadge(IssueBadgeType.tropDAffichages, 'Trop d\'affichages du badge. Réessayez dans 30 s.', null, IssueBadge.attenteDe('30 s'));
      expect(i.badge, isNull);
      expect('$i', 'IssueBadge(tropDAffichages)');
    });
  });
}
