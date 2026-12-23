// lib/messagerie/messagerie_modeles.dart
// 5.16.0 — Messagerie entre collègues (cahier docs/serveur/CAHIER_MESSAGERIE_MOBILE_2026-12-21.md, lot M1).
// Modèles lus dans les réponses de v1/messages-internes, telles que le serveur les écrit
// (rest/service/impl/messages/MessageInterneService.java, branche recette du 16/12, fusion 14295e191) :
//  - profil : {success, moi, nom, voitTout, tachesDroit, duree} (+ `version` à venir, lot serveur S1) ;
//  - destinataires : data[] {cle « u:<id> » | « g:<id> », nom (« Groupe … » pour un groupe), type collegue | groupe,
//    membres (groupe : membres actifs, soi compris), destinataires (groupe, demande 87 : membres actifs sans soi, 0
//    possible ; absent sur un serveur plus ancien)} ;
//  - conversations : data[] {avec, nom, dernier « yyyy-MM-dd HH:mm:ss », total, nonLus} (+ `extrait`, demande 87 : 80
//    premiers points de code du dernier message, envoyé ou reçu, « … » si plus long ; vide : rien d'affiché) ;
//  - fil : data[] {id, expediteur, destinataire, de, a, groupe (nom du groupe à l'envoi, sans « Groupe »), texte,
//    creeLe, luLe, lu, sens envoye | recu}, du plus ancien au plus récent, 500 derniers ;
//  - envoyer : {success, id, destinataires (nombre), groupe} ; refus {success:false, message}.
// Les dates sont celles du SERVEUR (heure de l'officine, sans fuseau) : affichées telles quelles, jamais converties.
//
// Le texte d'un message n'est jamais journalisé : aucune méthode d'ici ne l'écrit ailleurs que dans sa valeur, et
// [toString] ne le montre jamais.
import 'package:flutter/foundation.dart';

/// Longueur maximale d'un message (MessagesInternes.LONGUEUR_MAX du serveur), en points de code.
const int longueurMaxMessage = 1000;

/// `String.trim()` de Java : retire les caractères ≤ U+0020 aux deux bords (et rien d'autre).
String trimJava(String s) {
  var debut = 0;
  var fin = s.length;
  while (debut < fin && s.codeUnitAt(debut) <= 0x20) {
    debut++;
  }
  while (fin > debut && s.codeUnitAt(fin - 1) <= 0x20) {
    fin--;
  }
  return s.substring(debut, fin);
}

/// Texte tel que le serveur l'enregistre (MessagesInternes.texte) : CRLF → LF, bords retirés ; null s'il est vide.
String? texteEnregistre(String? brut) {
  if (brut == null) return null;
  final t = trimJava(brut.replaceAll('\r\n', '\n'));
  return t.isEmpty ? null : t;
}

/// Nombre de caractères comptés comme le serveur : points de code (un emoji = 1), après retrait des bords.
int longueurMessage(String brut) => (texteEnregistre(brut) ?? '').runes.length;

/// Refus local, mot pour mot celui du serveur (MessagesInternes.refusTexte) ; null si le texte convient.
String? refusTexteLocal(String brut) {
  final t = texteEnregistre(brut);
  if (t == null) return 'Le message est vide : rien n\'est envoyé.';
  if (t.runes.length > longueurMaxMessage) return 'Le message dépasse $longueurMaxMessage caractères : rien n\'est envoyé.';
  return null;
}

String _s(Object? v) => v == null ? '' : '$v';

int _n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;

/// Profil de messagerie du compte de la session.
@immutable
class ProfilMessagerie {
  final String moi;
  final String nom;
  final bool voitTout;

  /// Durée des bandeaux en secondes (KEY_NOTIFICATION_DUREE_TOAST, 0 à 600 ; 0 = jusqu'à la fermeture).
  final int duree;

  /// Version des évolutions du cahier (§ 6.2) présentes sur le serveur ; 0 = serveur actuel (mode compatible).
  final int version;

  const ProfilMessagerie({required this.moi, required this.nom, this.voitTout = false, this.duree = 45, this.version = 0});

  static ProfilMessagerie depuis(Map j) {
    final d = _n(j['duree']);
    return ProfilMessagerie(
      moi: _s(j['moi']),
      nom: _s(j['nom']),
      voitTout: j['voitTout'] == true,
      // Bornes du serveur (MessagesInternes.duree) : hors bornes → 45.
      duree: j['duree'] == null || d < 0 || d > 600 ? 45 : d,
      version: _n(j['version']),
    );
  }
}

/// Une conversation (un collègue).
@immutable
class ConversationMsg {
  final String avec;
  final String nom;

  /// Date du dernier échange (heure du serveur, « yyyy-MM-dd HH:mm:ss »).
  final String dernier;
  final int total;
  final int nonLus;

  /// Extrait du dernier message (champ à venir, § 12 question 7) ; null si le serveur ne l'envoie pas.
  final String? extrait;

  const ConversationMsg({required this.avec, required this.nom, this.dernier = '', this.total = 0, this.nonLus = 0, this.extrait});

  static ConversationMsg depuis(Map j) => ConversationMsg(
        avec: _s(j['avec']),
        nom: _s(j['nom']),
        dernier: _s(j['dernier']),
        total: _n(j['total']),
        nonLus: _n(j['nonLus']) < 0 ? 0 : _n(j['nonLus']),
        extrait: j['extrait'] is String && (j['extrait'] as String).isNotEmpty ? j['extrait'] as String : null,
      );

  @override
  String toString() => 'ConversationMsg($avec, nonLus: $nonLus)';
}

/// Un message d'un fil.
@immutable
class MessageFil {
  final String id;
  final String expediteur;
  final String destinataire;

  /// Nom de l'expéditeur et du destinataire.
  final String de;
  final String a;

  /// Nom du groupe à l'envoi (vide : message à une personne).
  final String groupe;
  final String texte;
  final String creeLe;
  final String luLe;
  final bool lu;

  /// Message envoyé par moi (`sens` = envoye).
  final bool envoye;

  const MessageFil({
    required this.id,
    this.expediteur = '',
    this.destinataire = '',
    this.de = '',
    this.a = '',
    this.groupe = '',
    required this.texte,
    this.creeLe = '',
    this.luLe = '',
    this.lu = false,
    this.envoye = false,
  });

  static MessageFil depuis(Map j) => MessageFil(
        id: _s(j['id']),
        expediteur: _s(j['expediteur']),
        destinataire: _s(j['destinataire']),
        de: _s(j['de']),
        a: _s(j['a']),
        groupe: _s(j['groupe']),
        texte: _s(j['texte']),
        creeLe: _s(j['creeLe']),
        luLe: _s(j['luLe']),
        lu: j['lu'] == true,
        envoye: j['sens'] == 'envoye',
      );

  /// Venu d'un groupe (ou envoyé à un groupe).
  bool get deGroupe => groupe.isNotEmpty;

  /// « Lu » s'affiche seulement sous MES messages à UNE personne, lus par elle (§ 12 question 8).
  bool get afficherLu => envoye && !deGroupe && lu;

  @override
  String toString() => 'MessageFil($id)'; // jamais le texte
}

/// Un destinataire possible (collègue ou groupe).
@immutable
class DestinataireMsg {
  final String cle;
  final String nom;
  final bool groupe;

  /// Membres actifs du groupe (le serveur compte l'utilisateur de la session s'il en est membre).
  final int membres;

  /// Personnes qui recevront le message (membres actifs sans soi) : champ demandé au serveur (demande 87.2) ; null
  /// tant qu'il ne l'envoie pas.
  final int? personnes;

  const DestinataireMsg({required this.cle, required this.nom, this.groupe = false, this.membres = 0, this.personnes});

  static DestinataireMsg depuis(Map j) => DestinataireMsg(
        cle: _s(j['cle']),
        nom: _s(j['nom']),
        groupe: j['type'] == 'groupe' || _s(j['cle']).startsWith('g:'),
        membres: _n(j['membres']),
        personnes: j['destinataires'] is num ? (j['destinataires'] as num).toInt() : null,
      );

  /// « 3 membres », ou « part à 2 personnes » quand le serveur l'indique (5.22.0 : « aucun destinataire » pour
  /// 0 : le serveur refuserait l'envoi).
  String get detailGroupe {
    final p = personnes;
    if (p == 0) return 'aucun destinataire';
    if (p != null) return 'part à $p personne${p > 1 ? 's' : ''}';
    return '$membres membre${membres > 1 ? 's' : ''}';
  }

  /// Identifiant sans le préfixe « u: » / « g: ».
  String get id => cle.length > 2 ? cle.substring(2) : '';
}

/// Message signalé par `a-signaler?canal=mobile` (serveur version ≥ 1) : extrait de 200 caractères.
@immutable
class SignalMsg {
  final String id;
  final String de;
  final String deNom;
  final String groupe;
  final String extrait;

  const SignalMsg({required this.id, required this.de, required this.deNom, this.groupe = '', this.extrait = ''});

  static SignalMsg depuis(Map j) =>
      SignalMsg(id: _s(j['id']), de: _s(j['de']), deNom: _s(j['deNom']), groupe: _s(j['groupe']), extrait: _s(j['texte']));
}

/// 5.22.0 : horloge de l'appareil lue par [heureAffichee] (« le jour même ») ; les tests la fixent pour ne plus
/// dépendre de l'heure à laquelle ils tournent.
DateTime Function() horlogeMessagerie = DateTime.now;

/// Heure affichée d'une date du serveur (« yyyy-MM-dd HH:mm:ss ») : « HH:mm » le jour même (date de l'appareil),
/// sinon « jj/mm HH:mm ». Jamais convertie de fuseau (heure du serveur, § 12 question 11).
String heureAffichee(String date, {DateTime? maintenant}) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})').firstMatch(date);
  if (m == null) return '';
  final n = maintenant ?? horlogeMessagerie();
  final memeJour = int.parse(m[1]!) == n.year && int.parse(m[2]!) == n.month && int.parse(m[3]!) == n.day;
  final hm = '${m[4]}:${m[5]}';
  return memeJour ? hm : '${m[3]}/${m[2]} $hm';
}
