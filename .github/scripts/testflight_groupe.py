#!/usr/bin/env python3
# TestFlight : ajout du build envoyé à un groupe de testeurs puis, si le groupe est EXTERNE (lien public), soumission
# du build à la vérification bêta d'Apple (Beta App Review). Utilisé par .github/workflows/testflight-pointage.yml et
# testflight-mobile.yml, après « asc builds upload --wait ». Mode d'emploi : docs/prestigepointage/IOS_TESTFLIGHT.md
# et docs/IOS_TESTFLIGHT_MOBILE.md, section « Testeurs externes et lien public ».
#
# Groupe (nom exact du groupe dans App Store Connect › TestFlight), par priorité :
#   1. GROUPE_SAISI    : champ « groupe » du bouton Run workflow ;
#   2. ligne « groupe: <nom> » du fichier de demande (FICHIER_DEMANDE), facultative ;
#   3. GROUPE_VARIABLE : variable de dépôt TESTFLIGHT_GROUP.
# Nom accepté : lettres, chiffres, espaces et tirets, 1 à 64 caractères (jamais interpolé dans une commande : il est
# lu ici, depuis l'environnement ou le fichier, et n'est envoyé qu'à l'API d'Apple dans un paramètre encodé).
# Sans groupe : simple notice (build disponible pour les testeurs internes seulement), code de sortie 0.
#
# Appels directs à l'API App Store Connect (https://api.appstoreconnect.apple.com/v1) avec un jeton ES256 signé
# ici depuis la clé .p8 (ASC_PRIVATE_KEY_PATH, ASC_KEY_ID, ASC_ISSUER_ID). Ni la clé ni le jeton ne sont affichés.
# Paquets : PyJWT et cryptography, versions épinglées par le workflow.
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = 'https://api.appstoreconnect.apple.com/v1'
# Tests locaux seulement (faux serveur) : jamais défini dans les workflows.
if os.environ.get('ASC_API_TEST'):
    API = os.environ['ASC_API_TEST']

NOM_GROUPE = re.compile(r'(?:[^\W_]|[ -]){1,64}')
ETATS = {
    'WAITING_FOR_REVIEW': 'soumis, en attente de vérification par Apple',
    'IN_REVIEW': 'en cours de vérification par Apple',
    'APPROVED': 'approuvé par Apple : visible par les testeurs externes et le lien public',
    'REJECTED': 'refusé par Apple (motif dans App Store Connect › TestFlight)',
}
INFOS_TEST = ("App Store Connect › votre app › TestFlight › Informations de test (Test Information) : "
              "description bêta (Beta App Description), adresse e-mail de commentaires (Feedback Email), "
              "coordonnées pour la vérification (prénom, nom, téléphone, e-mail) et, si l'application exige une "
              "connexion, un compte de démonstration (identifiant et mot de passe) ; enregistrez, puis relancez "
              "l'envoi (nouvelle ligne dans le fichier de demande ou Run workflow).")


def annotation(niveau, titre, texte):
    print('::%s title=%s::%s' % (niveau, titre, texte.replace('\n', ' ')), flush=True)


def resume(texte):
    f = os.environ.get('GITHUB_STEP_SUMMARY')
    if f:
        with open(f, 'a', encoding='utf-8') as s:
            s.write(texte + '\n')


def groupe_demande():
    """(nom, origine) du groupe choisi, ou (None, None). Lève ValueError si le nom est invalide."""
    candidats = [(os.environ.get('GROUPE_SAISI', ''), 'champ « groupe » de Run workflow')]
    fichier = os.environ.get('FICHIER_DEMANDE', '')
    if fichier and os.path.isfile(fichier):
        with open(fichier, encoding='utf-8') as f:
            for ligne in f:
                m = re.match(r'^\s*groupe\s*:(.*)$', ligne, re.IGNORECASE)
                if m:
                    candidats.append((m.group(1), 'ligne « groupe: » de ' + fichier))
                    break
    candidats.append((os.environ.get('GROUPE_VARIABLE', ''), 'variable de dépôt TESTFLIGHT_GROUP'))
    for valeur, origine in candidats:
        nom = valeur.strip()
        if not nom:
            continue
        if not NOM_GROUPE.fullmatch(nom) or not nom.strip(' -'):
            raise ValueError(origine)
        return nom, origine
    return None, None


def jeton():
    import jwt  # PyJWT (épinglé par le workflow)
    with open(os.environ['ASC_PRIVATE_KEY_PATH'], encoding='utf-8') as f:
        cle = f.read()
    maintenant = int(time.time())
    return jwt.encode({'iss': os.environ['ASC_ISSUER_ID'], 'iat': maintenant, 'exp': maintenant + 900,
                       'aud': 'appstoreconnect-v1'}, cle, algorithm='ES256',
                      headers={'kid': os.environ['ASC_KEY_ID'], 'typ': 'JWT'})


class ErreurApi(Exception):
    def __init__(self, code, erreurs):
        super().__init__(code)
        self.code = code
        self.erreurs = erreurs  # [(code, titre, détail)]

    def texte(self):
        return ' | '.join(' — '.join(x for x in e if x) for e in self.erreurs) or 'HTTP %s' % self.code


class Api:
    def __init__(self):
        self.jeton = jeton()

    def appel(self, methode, chemin, corps=None, params=None):
        url = API + chemin
        if params:
            url += '?' + urllib.parse.urlencode(params)
        donnees = json.dumps(corps).encode() if corps is not None else None
        for essai in range(4):
            req = urllib.request.Request(url, data=donnees, method=methode, headers={
                'Authorization': 'Bearer ' + self.jeton, 'Content-Type': 'application/json'})
            try:
                with urllib.request.urlopen(req, timeout=60) as r:
                    brut = r.read()
                    return r.status, (json.loads(brut) if brut else {})
            except urllib.error.HTTPError as e:
                brut = e.read()
                try:
                    j = json.loads(brut) if brut else {}
                except ValueError:
                    j = {}
                if e.code >= 500 and essai < 3:
                    time.sleep(5 * (essai + 1))
                    continue
                raise ErreurApi(e.code, [(x.get('code', ''), x.get('title', ''), x.get('detail', ''))
                                         for x in j.get('errors', [])])
            except urllib.error.URLError:
                if essai < 3:
                    time.sleep(5 * (essai + 1))
                    continue
                raise
        raise ErreurApi(0, [])


def trouver_app(api, bundle):
    _, j = api.appel('GET', '/apps', params={'filter[bundleId]': bundle, 'limit': '5'})
    for a in j.get('data', []):
        if a['attributes'].get('bundleId') == bundle:
            return a['id']
    return None


def trouver_build(api, app, version, numero, attente):
    """Build (id, attributs) une fois traité (processingState VALID) ; attend jusqu'à `attente` secondes."""
    fin = time.time() + attente
    while True:
        _, j = api.appel('GET', '/builds', params={'filter[app]': app, 'filter[version]': numero,
                                                   'filter[preReleaseVersion.version]': version, 'limit': '5'})
        builds = j.get('data', [])
        if builds:
            b = builds[0]
            etat = b['attributes'].get('processingState')
            if etat == 'VALID':
                return b['id'], b['attributes']
            if etat in ('FAILED', 'INVALID'):
                return b['id'], b['attributes']
        if time.time() > fin:
            return (builds[0]['id'], builds[0]['attributes']) if builds else (None, None)
        time.sleep(30)


def groupes(api, app):
    _, j = api.appel('GET', '/betaGroups', params={
        'filter[app]': app, 'limit': '200',
        'fields[betaGroups]': 'name,isInternalGroup,publicLinkEnabled'})
    return j.get('data', [])


def soumission_existante(api, build):
    try:
        _, j = api.appel('GET', '/builds/%s/betaAppReviewSubmission' % build)
    except ErreurApi as e:
        if e.code == 404:
            return None
        raise
    d = j.get('data')
    return d['attributes'].get('betaReviewState') if d else None


def infos_test_manquantes(api, app):
    """Champs des Informations de test vides (contrôle préalable, indicatif ; Apple tranche à la soumission)."""
    manque = []
    try:
        _, j = api.appel('GET', '/apps/%s/betaAppReviewDetail' % app)
        a = (j.get('data') or {}).get('attributes', {})
        for cle, nom in [('contactFirstName', 'prénom du contact'), ('contactLastName', 'nom du contact'),
                         ('contactPhone', 'téléphone du contact'), ('contactEmail', 'e-mail du contact')]:
            if not (a.get(cle) or '').strip():
                manque.append(nom)
        if a.get('demoAccountRequired') and not ((a.get('demoAccountName') or '').strip()
                                                  and (a.get('demoAccountPassword') or '').strip()):
            manque.append('compte de démonstration (identifiant et mot de passe)')
        _, j = api.appel('GET', '/apps/%s/betaAppLocalizations' % app, params={'limit': '50'})
        locs = [x['attributes'] for x in j.get('data', [])]
        if not any((x.get('description') or '').strip() for x in locs):
            manque.append('description bêta')
        if not any((x.get('feedbackEmail') or '').strip() for x in locs):
            manque.append('e-mail de commentaires')
    except ErreurApi as e:
        print('Contrôle des Informations de test impossible (HTTP %s) : poursuite.' % e.code)
    return manque


def main():
    try:
        nom, origine = groupe_demande()
    except ValueError as e:
        annotation('error', 'Groupe TestFlight', 'nom de groupe invalide (%s) : lettres, chiffres, espaces et tirets '
                   'seulement, 1 à 64 caractères.' % e)
        return 1
    version, numero = os.environ['NOM_VERSION'], os.environ['NUMERO_BUILD']
    if not nom:
        annotation('notice', 'Groupe TestFlight', 'build %s (%s) disponible pour les testeurs internes seulement ; '
                   'définissez la variable de dépôt TESTFLIGHT_GROUP (nom exact du groupe externe) pour le lien '
                   'public (ou ligne « groupe: <nom> » dans le fichier de demande).' % (version, numero))
        resume('TestFlight : %s (%s) — testeurs internes seulement (aucun groupe défini).' % (version, numero))
        return 0
    print('Groupe « %s » (%s).' % (nom, origine))
    api = Api()
    bundle = os.environ['BUNDLE_ID']
    app = trouver_app(api, bundle)
    if not app:
        annotation('error', 'Application introuvable', 'aucune application « %s » dans App Store Connect.' % bundle)
        return 1

    liste = groupes(api, app)
    g = [x for x in liste if x['attributes'].get('name') == nom] or \
        [x for x in liste if (x['attributes'].get('name') or '').casefold() == nom.casefold()]
    if not g:
        noms = ', '.join('« %s »' % x['attributes'].get('name') for x in liste) or 'aucun'
        annotation('error', 'Groupe introuvable', 'aucun groupe TestFlight « %s » pour %s. Groupes existants : %s. '
                   'Corrigez le nom (exactement comme dans App Store Connect › TestFlight) ou créez le groupe.'
                   % (nom, bundle, noms))
        return 1
    if len(g) > 1:
        print('%d groupes portent ce nom : %s.' % (len(g), ', '.join(
            '%s (%s)' % (x['attributes'].get('name'), 'interne' if x['attributes'].get('isInternalGroup') else 'externe')
            for x in g)))
    # Même nom pour un groupe interne et un groupe externe (cas réel du groupe « DICI ») : le groupe EXTERNE est
    # choisi, c'est lui qui porte le lien public.
    externes = [x for x in g if not x['attributes'].get('isInternalGroup')]
    groupe = (externes or g)[0]
    interne = bool(groupe['attributes'].get('isInternalGroup'))
    lien = bool(groupe['attributes'].get('publicLinkEnabled'))
    print('Groupe trouvé : %s, %s%s.' % (groupe['attributes'].get('name'), 'interne' if interne else 'EXTERNE',
                                        ', lien public actif' if lien else ''))

    build, attributs = trouver_build(api, app, version, numero, int(os.environ.get('ATTENTE_BUILD', '1200')))
    if not build:
        annotation('error', 'Build introuvable', 'build %s (%s) absent d\'App Store Connect.' % (version, numero))
        return 1
    if attributs.get('processingState') != 'VALID':
        annotation('error', 'Build non traité', 'build %s (%s) : traitement « %s » chez Apple ; ajout au groupe '
                   'impossible pour l\'instant (relancez plus tard).' % (version, numero,
                                                                         attributs.get('processingState')))
        return 1

    try:
        api.appel('POST', '/betaGroups/%s/relationships/builds' % groupe['id'],
                  {'data': [{'type': 'builds', 'id': build}]})
        print('Build %s (%s) ajouté au groupe « %s ».' % (version, numero, groupe['attributes'].get('name')))
    except ErreurApi as e:
        if e.code == 409 and 'already' in e.texte().lower():
            print('Build déjà dans le groupe.')
        elif interne and e.code == 422 and 'internal' in e.texte().lower():
            # Groupe interne à distribution automatique : il reçoit déjà tous les builds (Apple refuse l'ajout).
            annotation('notice', 'Groupe TestFlight', 'groupe INTERNE « %s » : il reçoit automatiquement chaque build '
                       '(Apple refuse l\'ajout manuel) ; aucun groupe externe de ce nom, donc pas de lien public.'
                       % groupe['attributes'].get('name'))
            resume('TestFlight : %s (%s) — groupe interne « %s » (distribution automatique).' % (version, numero, nom))
            return 0
        else:
            annotation('error', 'Ajout au groupe refusé', 'HTTP %s : %s' % (e.code, e.texte()))
            return 1

    if interne:
        annotation('notice', 'Groupe TestFlight', 'build %s (%s) ajouté au groupe INTERNE « %s » (aucune vérification '
                   'bêta nécessaire).' % (version, numero, nom))
        resume('TestFlight : %s (%s) — groupe interne « %s ».' % (version, numero, nom))
        return 0

    # Groupe externe : soumission à la vérification bêta d'Apple (une seule par build).
    etat = soumission_existante(api, build)
    if etat:
        annotation('notice', 'Vérification bêta', 'build %s (%s) déjà soumis : %s.'
                   % (version, numero, ETATS.get(etat, etat)))
        resume('TestFlight : %s (%s) — groupe externe « %s » — vérification bêta : %s (%s).'
               % (version, numero, nom, ETATS.get(etat, etat), etat))
        return 0
    manque = infos_test_manquantes(api, app)
    if manque:
        print('Informations de test apparemment incomplètes : %s.' % ', '.join(manque))
    try:
        _, j = api.appel('POST', '/betaAppReviewSubmissions', {'data': {
            'type': 'betaAppReviewSubmissions',
            'relationships': {'build': {'data': {'type': 'builds', 'id': build}}}}})
        etat = ((j.get('data') or {}).get('attributes') or {}).get('betaReviewState') or 'WAITING_FOR_REVIEW'
    except ErreurApi as e:
        texte = e.texte()
        bas = texte.lower()
        if e.code == 409 and ('already' in bas or 'submitted' in bas):
            etat = soumission_existante(api, build) or 'WAITING_FOR_REVIEW'
            annotation('notice', 'Vérification bêta', 'build %s (%s) déjà soumis : %s.'
                       % (version, numero, ETATS.get(etat, etat)))
            resume('TestFlight : %s (%s) — groupe externe « %s » — vérification bêta : %s (%s).'
                   % (version, numero, nom, ETATS.get(etat, etat), etat))
            return 0
        if manque or any(m in bas for m in ('description', 'feedback', 'contact', 'demo', 'review detail',
                                            'betaappreviewdetail', 'localization', 'required', 'missing')):
            annotation('error', 'Informations de test manquantes', 'Apple refuse la soumission du build %s (%s) à la '
                       'vérification bêta%s. À remplir : %s (Apple : HTTP %s, %s)'
                       % (version, numero, (' (champs vides : %s)' % ', '.join(manque)) if manque else '',
                          INFOS_TEST, e.code, texte))
        else:
            annotation('error', 'Vérification bêta', 'soumission du build %s (%s) refusée par Apple : HTTP %s, %s'
                       % (version, numero, e.code, texte))
        resume('TestFlight : %s (%s) — ajouté au groupe externe « %s » — soumission à la vérification bêta '
               'REFUSÉE (HTTP %s).' % (version, numero, nom, e.code))
        return 1
    annotation('notice', 'Vérification bêta', 'build %s (%s) ajouté au groupe externe « %s » et soumis à la '
               'vérification bêta : %s. Il apparaîtra dans le lien public dès l\'approbation d\'Apple.'
               % (version, numero, nom, ETATS.get(etat, etat)))
    resume('TestFlight : %s (%s) — groupe externe « %s » — vérification bêta : %s (%s).'
           % (version, numero, nom, ETATS.get(etat, etat), etat))
    return 0


if __name__ == '__main__':
    sys.exit(main())
