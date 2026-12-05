// lib/prestigepointage/employe/mes_demandes.dart
// Prestige Pointage 1.5.0 — MES DEMANDES RH (plan du serveur du 03/12, point 21 ; notice
// NOTICE_SERVEUR_2026-12-03_MOBILE_RH_POINTAGE.md § 5, code lu sur PRES-/plan0312-lot-f-facture-ca-500136 :
// RhRessource.mesDemandes / demanderPourMoi / annulerMaDemande, RhServiceImpl.mesDemandes / demanderPourMoi /
// enregistrerAbsence / annulerMaDemande, RegleRh) :
//   GET    v1/rh/moi/demandes      → {success, enCours[], traitees[], types[], demiJournees[]} (un an avant / après) ;
//   POST   v1/rh/moi/demandes      {type, debut, fin, demiJournee?, motif?} + X-Client-Ref (une demande = une clé ; un
//                                  refus n'est pas retenu par le serveur) → {success, id, message} ;
//   DELETE v1/rh/moi/demandes/{id} → {success, message} (seulement une de MES demandes encore en attente).
// Aucun choix de personne : le serveur ne lit ni `employeId` ni `id` (toujours l'employé de la session, toujours une
// nouvelle demande). Refus HTTP 200 {success:false, message, msg} affichés tels quels ; 401 : reconnexion ; route
// absente (404) : « Les demandes RH ne sont pas encore activées sur le serveur de l'officine (mise à jour du serveur
// nécessaire). » (1.5.1 ; avant : « Disponible avec une version plus récente du serveur. »). Ni motif ni nom dans un
// journal.
import 'package:prestige_vente_app/rh/mobile_api.dart';
import 'package:uuid/uuid.dart';

/// Types de demande (RegleRh.TYPES_ABSENCE) et libellés à afficher (notice § 5.2).
const Map<String, String> libellesTypesDemande = {
  'CONGE': 'Congé',
  'PERMISSION': 'Permission',
  'REPOS': 'Repos',
  'MALADIE': 'Maladie',
  'AUTRE': 'Autre',
};

const Map<String, String> libellesDemiJournee = {'MATIN': 'Matin', 'APRES_MIDI': 'Après-midi'};

String libelleType(String t) => libellesTypesDemande[t.toUpperCase()] ?? (t.isEmpty ? 'Demande' : t);
String libelleDemiJournee(String d) => libellesDemiJournee[d.toUpperCase()] ?? d;

/// Longueur maximale du motif (enregistrerAbsence : ControleSaisie.longueur(…, 250)).
const int motifMax = 250;

String _s(Object? v) => v == null ? '' : '$v'.trim();

/// Une demande (en cours ou traitée).
class DemandeRh {
  final String id;
  final String type;
  final String debut;
  final String fin;
  final String demiJournee;
  final String motif;

  /// DEMANDE, VALIDE, REFUSE.
  final String statut;

  /// « En attente », « Validée », « Refusée » (texte du serveur).
  final String resultat;
  final num jours;
  final String demandeLe;
  final String decidePar;
  final String decideLe;
  const DemandeRh({
    required this.id,
    this.type = '',
    this.debut = '',
    this.fin = '',
    this.demiJournee = '',
    this.motif = '',
    this.statut = 'DEMANDE',
    this.resultat = '',
    this.jours = 0,
    this.demandeLe = '',
    this.decidePar = '',
    this.decideLe = '',
  });

  factory DemandeRh.fromJson(Map<String, dynamic> j) => DemandeRh(
        id: _s(j['id']),
        type: _s(j['type']).toUpperCase(),
        debut: _s(j['debut']),
        fin: _s(j['fin']),
        demiJournee: _s(j['demiJournee']).toUpperCase(),
        motif: _s(j['motif']),
        statut: _s(j['statut']).toUpperCase(),
        resultat: _s(j['resultat']),
        jours: j['jours'] is num ? j['jours'] as num : (num.tryParse(_s(j['jours'])) ?? 0),
        demandeLe: _s(j['demandeLe']),
        decidePar: _s(j['decidePar']),
        decideLe: _s(j['decideLe']),
      );

  bool get validee => statut == 'VALIDE';
  bool get refusee => statut == 'REFUSE';
  bool get enAttente => statut == 'DEMANDE';

  /// « Validée », « Refusée », « En attente » (texte du serveur, sinon déduit du statut).
  String get texteResultat => resultat.isNotEmpty ? resultat : (validee ? 'Validée' : (refusee ? 'Refusée' : 'En attente'));

  /// « le 10/12/2026 » ou « du 02/11/2026 au 06/11/2026 ».
  String get texteDates => debut == fin || fin.isEmpty ? 'le ${dateFr(debut)}' : 'du ${dateFr(debut)} au ${dateFr(fin)}';

  @override
  String toString() => 'DemandeRh($statut)';
}

/// « 2026-12-10 » → « 10/12/2026 » (tel quel si le format est autre).
String dateFr(String iso) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  return m == null ? iso : '${m[3]}/${m[2]}/${m[1]}';
}

/// « 2026-12-10 » (format attendu par le serveur).
String dateIso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Nouvelle demande saisie (aucun employé : toujours celui de la session).
class NouvelleDemande {
  final String type;
  final DateTime debut;
  final DateTime fin;

  /// MATIN / APRES_MIDI, seulement si un seul jour ; null sinon.
  final String? demiJournee;
  final String motif;
  const NouvelleDemande({required this.type, required this.debut, required this.fin, this.demiJournee, this.motif = ''});

  bool get unSeulJour => dateIso(debut) == dateIso(fin);

  /// Contrôles faits AVANT l'envoi (mêmes règles que RegleRh.controlerAbsence) ; null : envoyable.
  String? get erreur {
    if (!libellesTypesDemande.containsKey(type)) return 'Choisissez le type de la demande.';
    if (dateIso(fin).compareTo(dateIso(debut)) < 0) return 'La date de fin est avant la date de début.';
    if (demiJournee != null && !unSeulJour) return 'Une demi-journée ne porte que sur un seul jour.';
    if (motif.trim().length > motifMax) return 'Le motif ne doit pas dépasser $motifMax caractères.';
    return null;
  }

  /// Corps de POST v1/rh/moi/demandes : ni `employeId` ni `id`.
  Map<String, dynamic> toJson() => {
        'type': type,
        'debut': dateIso(debut),
        'fin': dateIso(fin),
        if (demiJournee != null && unSeulJour) 'demiJournee': demiJournee,
        if (motif.trim().isNotEmpty) 'motif': motif.trim(),
      };
}

enum IssueDemandesType { ok, routeAbsente, horsReseau, refus }

/// Lecture de mes demandes.
class IssueDemandes {
  final IssueDemandesType type;
  final String message;
  final List<DemandeRh> enCours;
  final List<DemandeRh> traitees;
  final List<String> types;
  const IssueDemandes(this.type, {this.message = '', this.enCours = const [], this.traitees = const [], this.types = const []});
  bool get ok => type == IssueDemandesType.ok;

  /// 1.5.1 : route `v1/rh/moi/demandes` absente (404 / 405 : serveur sans le plan du 03/12, point 21). Affiché juste
  /// au-dessus du bouton « Nouvelle demande », alors désactivé (retour d'un employé : « aucun bouton »).
  static const routeAbsente =
      'Les demandes RH ne sont pas encore activées sur le serveur de l\'officine (mise à jour du serveur nécessaire).';
}

/// Envoi ou retrait d'une demande.
class IssueDemande {
  final bool ok;
  final String message;

  /// Pas de réponse (réseau) : à renvoyer avec la MÊME clé.
  final bool horsReseau;
  final bool routeAbsente;
  const IssueDemande(this.ok, this.message, {this.horsReseau = false, this.routeAbsente = false});
}

typedef EnvoiSession = Future<ReponseHttp> Function(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef});

/// Client des demandes de l'employé (par la session de Prestige Pointage, en-têtes de l'appareil compris).
class MesDemandesApi {
  final EnvoiSession envoyer;
  final Future<String> Function(MobileHorsLigne e) horsReseau;
  final Future<bool> Function() reouvrir;
  final void Function(int? enCours) surLecture;
  MesDemandesApi({required this.envoyer, required this.horsReseau, required this.reouvrir, required this.surLecture});

  /// Clé client d'une demande (X-Client-Ref).
  static String nouvelleCle() => 'DM-${const Uuid().v4()}';

  static String _message(Map<String, dynamic>? b, String defaut) {
    final m = _s(b?['message'] ?? b?['msg']);
    return m.isEmpty ? defaut : m;
  }

  Future<({ReponseHttp? r, String? horsReseau})> _appel(String methode, String chemin, {Map<String, dynamic>? corps, String? clientRef}) async {
    for (var essai = 0; essai < 2; essai++) {
      final ReponseHttp r;
      try {
        r = await envoyer(methode, chemin, corps: corps, clientRef: clientRef);
      } on MobileHorsLigne catch (e) {
        return (r: null, horsReseau: await horsReseau(e));
      }
      // Session expirée : reconnexion avec le mot de passe retenu, puis un seul nouvel essai (même clé).
      if (r.status == 401 && essai == 0 && await reouvrir()) continue;
      return (r: r, horsReseau: null);
    }
    return (r: (status: 401, body: null), horsReseau: null);
  }

  /// Mes demandes en cours et traitées. Jamais d'exception.
  Future<IssueDemandes> lire() async {
    final x = await _appel('GET', 'moi/demandes');
    if (x.horsReseau != null) return IssueDemandes(IssueDemandesType.horsReseau, message: x.horsReseau!);
    final r = x.r!;
    if (r.status == 404 || r.status == 405) {
      surLecture(null);
      return const IssueDemandes(IssueDemandesType.routeAbsente, message: IssueDemandes.routeAbsente);
    }
    if (r.status == 401) return const IssueDemandes(IssueDemandesType.refus, message: 'Session expirée : reconnectez-vous.');
    final b = r.body;
    if (b == null) return IssueDemandes(IssueDemandesType.refus, message: 'Réponse illisible du serveur (${r.status}).');
    if (b['success'] != true) return IssueDemandes(IssueDemandesType.refus, message: _message(b, 'Demandes refusées par le serveur.'));
    List<DemandeRh> liste(Object? v) => [
          if (v is List)
            for (final o in v)
              if (o is Map) DemandeRh.fromJson(Map<String, dynamic>.from(o)),
        ]..removeWhere((d) => d.id.isEmpty);
    final enCours = liste(b['enCours']), traitees = liste(b['traitees']);
    final types = [
      if (b['types'] is List)
        for (final t in b['types'] as List)
          if (_s(t).isNotEmpty) _s(t).toUpperCase(),
    ];
    surLecture(enCours.length);
    return IssueDemandes(IssueDemandesType.ok, enCours: enCours, traitees: traitees, types: types);
  }

  /// Envoie une nouvelle demande avec la clé [cle] (la même pour un nouvel essai après une coupure).
  Future<IssueDemande> demander(NouvelleDemande d, String cle) async {
    final err = d.erreur;
    if (err != null) return IssueDemande(false, err);
    final x = await _appel('POST', 'moi/demandes', corps: d.toJson(), clientRef: cle);
    if (x.horsReseau != null) {
      return IssueDemande(
          false, '${x.horsReseau} La demande n\'est peut-être pas partie : touchez « Envoyer » de nouveau, elle ne sera enregistrée qu\'une fois.',
          horsReseau: true);
    }
    return _issue(x.r!, 'Demande enregistrée : elle attend d\'être validée.');
  }

  /// Retire une de mes demandes encore en attente.
  Future<IssueDemande> retirer(String id) async {
    final x = await _appel('DELETE', 'moi/demandes/${Uri.encodeComponent(id)}');
    if (x.horsReseau != null) return IssueDemande(false, x.horsReseau!, horsReseau: true);
    return _issue(x.r!, 'Demande retirée.');
  }

  IssueDemande _issue(ReponseHttp r, String defaut) {
    if (r.status == 404 || r.status == 405) return const IssueDemande(false, IssueDemandes.routeAbsente, routeAbsente: true);
    if (r.status == 401) return const IssueDemande(false, 'Session expirée : reconnectez-vous.');
    final b = r.body;
    if (b == null) return IssueDemande(false, 'Réponse illisible du serveur (${r.status}).');
    if (b['success'] != true) return IssueDemande(false, _message(b, 'Demande refusée par le serveur.'));
    return IssueDemande(true, _message(b, defaut));
  }
}
