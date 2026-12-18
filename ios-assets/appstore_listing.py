"""Fills Mus'haf's App Store listing through the App Store Connect API, from appstore-metadata/listing.json and
the screenshots in appstore-assets/: names, subtitles, descriptions, keywords and URLs in Arabic, English and
French, categories, age rating, price (free), the version and its build, screenshots for every device, and the
App Review notes. With --submit it also submits the version for review.

Run by .github/workflows/appstore-listing.yml, with the API key in the environment:
APPSTORE_KEY_ID, APPSTORE_ISSUER_ID, APPSTORE_KEY (the .p8 contents). Never prints the key.

Every part is attempted even when another fails; Apple's error for each failure is printed, and the exit code
is non-zero if anything failed.
"""
import argparse
import hashlib
import json
import os
import re
import sys
import time
from pathlib import Path

import jwt
import requests

API = 'https://api.appstoreconnect.apple.com'
HERE = Path(__file__).resolve().parent
failures = []
# IOS (iPhone and iPad), MAC_OS, TV_OS or VISION_OS: set by --platform.
PLATFORM = 'IOS'
# --withdraw: take a version waiting for review back, to change it.
WITHDRAW = False


def token():
    now = int(time.time())
    return jwt.encode(
        {'iss': os.environ['APPSTORE_ISSUER_ID'], 'iat': now, 'exp': now + 15 * 60, 'aud': 'appstoreconnect-v1'},
        os.environ['APPSTORE_KEY'], algorithm='ES256', headers={'kid': os.environ['APPSTORE_KEY_ID'], 'typ': 'JWT'})


class Api:
    def __init__(self):
        self.s = requests.Session()
        self.t, self.made = None, 0

    def call(self, method, path, body=None, params=None):
        if time.time() - self.made > 600:
            self.t, self.made = token(), time.time()
        r = self.s.request(method, API + path, json=body, params=params,
                           headers={'Authorization': f'Bearer {self.t}'}, timeout=120)
        if r.status_code >= 400:
            raise ApiError(method, path, r)
        return r.json() if r.content else {}

    def get(self, path, **params):
        return self.call('GET', path, params=params or None)

    def post(self, path, body):
        return self.call('POST', path, body)

    def patch(self, path, body):
        return self.call('PATCH', path, body)

    def delete(self, path):
        return self.call('DELETE', path)


class ApiError(Exception):
    def __init__(self, method, path, r):
        try:
            errs = r.json().get('errors', [])
            detail = '; '.join(f"{e.get('title')}: {e.get('detail')}" for e in errs) or r.text[:500]
            # Apple puts the reasons a submission is refused in meta.associatedErrors.
            assoc = [f"{x.get('code')}: {x.get('detail') or x.get('title')}"
                     for e in errs for v in ((e.get('meta') or {}).get('associatedErrors') or {}).values() for x in v]
            if assoc:
                detail += ' | ' + ' | '.join(assoc)
        except ValueError:
            detail = r.text[:500]
        super().__init__(f'{method} {path} -> {r.status_code}: {detail}')


def step(name):
    def wrap(fn):
        def run(*a, **k):
            print(f'\n== {name}', flush=True)
            try:
                return fn(*a, **k)
            except Exception as e:  # keep going: report everything in one run
                print(f'   FAILED: {e}', flush=True)
                failures.append(f'{name}: {e}')
        return run
    return wrap


def rel(type_, id_):
    return {'data': {'type': type_, 'id': id_}}


# ---------------------------------------------------------------------------------------------------------------


@step('App')
def find_app(api, bundle):
    apps = api.get('/v1/apps', **{'filter[bundleId]': bundle})['data']
    if not apps:
        raise RuntimeError(f'no app with bundle ID {bundle} in App Store Connect (create it first)')
    app = apps[0]
    print(f"   {app['attributes']['name']} ({app['id']}), primary language {app['attributes'].get('primaryLocale')}")
    return app


@step('App information: names, subtitles, privacy policy, categories')
def app_info(api, app, cfg, meta):
    infos = api.get(f"/v1/apps/{app['id']}/appInfos")['data']
    # The editable one (the other, if any, is the live version's).
    info = next((i for i in infos if i['attributes'].get('appStoreState') != 'READY_FOR_SALE'
                 and i['attributes'].get('state') != 'READY_FOR_DISTRIBUTION'), infos[0])
    existing = {l['attributes']['locale']: l for l in
                api.get(f"/v1/appInfos/{info['id']}/appInfoLocalizations")['data']}
    for lang, locale in cfg['locales'].items():
        attrs = {'name': meta[lang]['name'], 'subtitle': meta[lang]['subtitle'],
                 'privacyPolicyUrl': cfg['privacyPolicyUrl'],
                 # Apple TV shows the policy itself (it can't open the link).
                 'privacyPolicyText': meta[lang]['privacyPolicyText']}
        try:
            if locale in existing:
                api.patch(f"/v1/appInfoLocalizations/{existing[locale]['id']}",
                          {'data': {'type': 'appInfoLocalizations', 'id': existing[locale]['id'], 'attributes': attrs}})
            else:
                api.post('/v1/appInfoLocalizations',
                         {'data': {'type': 'appInfoLocalizations', 'attributes': {'locale': locale, **attrs},
                                   'relationships': {'appInfo': rel('appInfos', info['id'])}}})
            print(f'   {locale}: {attrs["name"]} — {attrs["subtitle"]}')
        except ApiError as e:
            print(f'   {locale} FAILED: {e}')
            failures.append(f'app info {locale}: {e}')
    # Only when they differ: Apple refuses even an unchanged value once a version of the app is live (409).
    current = tuple((api.get(f"/v1/appInfos/{info['id']}/relationships/{k}").get('data') or {}).get('id')
                    for k in ('primaryCategory', 'secondaryCategory'))
    if current == (cfg['primaryCategory'], cfg['secondaryCategory']):
        print(f"   categories: {cfg['primaryCategory']}, {cfg['secondaryCategory']} (already set)")
        return info
    api.patch(f"/v1/appInfos/{info['id']}", {'data': {'type': 'appInfos', 'id': info['id'], 'relationships': {
        'primaryCategory': rel('appCategories', cfg['primaryCategory']),
        'secondaryCategory': rel('appCategories', cfg['secondaryCategory'])}}})
    print(f"   categories: {cfg['primaryCategory']}, {cfg['secondaryCategory']}")
    return info


@step('Content rights: uses third-party content (with the rights to it)')
def content_rights(api, app):
    # The Madinah Mushaf pages, the reciters' recordings, the tafsir and the translations are third-party
    # content, all shared freely for this use.
    api.patch(f"/v1/apps/{app['id']}", {'data': {'type': 'apps', 'id': app['id'], 'attributes': {
        'contentRightsDeclaration': 'USES_THIRD_PARTY_CONTENT'}}})
    print('   set')


@step('Age rating (4+: none of the content)')
def age_rating(api, info):
    decl = api.get(f"/v1/appInfos/{info['id']}/ageRatingDeclaration")['data']
    have = decl['attributes']
    attrs = {k: 'NONE' for k in AGE_LEVELS if k in have}
    attrs.update({k: False for k in AGE_NO})
    for _ in range(10):
        try:
            api.patch(f"/v1/ageRatingDeclarations/{decl['id']}",
                      {'data': {'type': 'ageRatingDeclarations', 'id': decl['id'], 'attributes': attrs}})
            break
        except ApiError as e:
            # A question added since: Apple names it ("provide a value for the attribute 'x'"); answer no.
            m = re.search(r"value for the attribute '(\w+)'", str(e))
            if not m or m.group(1) in attrs:
                raise
            attrs[m.group(1)] = False
            print(f'   also answering {m.group(1)}: no')
    print(f'   {len(attrs)} answers set to none/no')


AGE_LEVELS = ('alcoholTobaccoOrDrugUseOrReferences', 'contests', 'gamblingSimulated', 'gunsOrOtherWeapons',
              'horrorOrFearThemes', 'matureOrSuggestiveThemes', 'medicalOrTreatmentInformation',
              'profanityOrCrudeHumor', 'sexualContentGraphicAndNudity', 'sexualContentOrNudity',
              'violenceCartoonOrFantasy', 'violenceRealistic', 'violenceRealisticProlongedGraphicOrSadistic')
AGE_NO = ('gambling', 'unrestrictedWebAccess', 'lootBox', 'messagingAndChat', 'parentalControls', 'ageAssurance',
          'userGeneratedContent', 'advertising', 'healthOrWellnessTopics', 'socialMedia')


# China mainland requires a publishing licence for book content (the Quran): the app is offered everywhere else.
EXCLUDED_TERRITORIES = {'CHN'}


@step('Availability: every territory except China mainland')
def availability(api, app):
    try:
        current = api.get(f"/v1/apps/{app['id']}/appAvailabilityV2")['data']
    except ApiError:
        current = None
    if current:
        changed = 0
        url = f"/v2/appAvailabilities/{current['id']}/territoryAvailabilities"
        params = {'limit': 200, 'include': 'territory'}
        while url:
            page = api.call('GET', url, params=params)
            for ta in page['data']:
                territory = ta['relationships']['territory']['data']['id']
                want = territory not in EXCLUDED_TERRITORIES
                if ta['attributes'].get('available') != want:
                    api.patch(f"/v1/territoryAvailabilities/{ta['id']}",
                              {'data': {'type': 'territoryAvailabilities', 'id': ta['id'],
                                        'attributes': {'available': want}}})
                    changed += 1
            nxt = page.get('links', {}).get('next')
            url, params = (nxt.replace(API, ''), None) if nxt else (None, None)
        print(f'   {changed} territories changed')
        return
    territories = [t['id'] for t in api.get('/v1/territories', limit=200)['data']]
    included = [{'type': 'territoryAvailabilities', 'id': f'${{{t}}}',
                 'attributes': {'available': t not in EXCLUDED_TERRITORIES},
                 'relationships': {'territory': rel('territories', t)}} for t in territories]
    api.call('POST', '/v2/appAvailabilities', {
        'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True},
                 'relationships': {'app': rel('apps', app['id']),
                                   'territoryAvailabilities': {'data': [{'type': i['type'], 'id': i['id']}
                                                                        for i in included]}}},
        'included': included})
    print(f'   {len(territories) - len(EXCLUDED_TERRITORIES)} territories')


@step('Price: free')
def price(api, app):
    points = api.get(f"/v1/apps/{app['id']}/appPricePoints",
                     **{'filter[territory]': 'USA', 'limit': 200})['data']
    free = next(p for p in points if float(p['attributes']['customerPrice']) == 0)
    api.post('/v1/appPriceSchedules', {
        'data': {'type': 'appPriceSchedules', 'relationships': {
            'app': rel('apps', app['id']),
            'baseTerritory': rel('territories', 'USA'),
            'manualPrices': {'data': [{'type': 'appPrices', 'id': '${free}'}]}}},
        'included': [{'type': 'appPrices', 'id': '${free}', 'attributes': {'startDate': None},
                      'relationships': {'appPricePoint': rel('appPricePoints', free['id'])}}]})
    print('   free, in every territory (base: United States)')


@step('Version')
def version(api, app, cfg):
    versions = api.get(f"/v1/apps/{app['id']}/appStoreVersions", **{'filter[platform]': PLATFORM, 'limit': 20})['data']
    if WITHDRAW and not any(v['attributes']['appStoreState'] in ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED',
                                                                  'METADATA_REJECTED', 'INVALID_BINARY') for v in versions):
        # A version waiting for review can't change: take it back from App Review first (--withdraw).
        subs = api.get('/v1/reviewSubmissions', **{'filter[app]': app['id'], 'filter[platform]': PLATFORM,
                                                    'filter[state]': 'WAITING_FOR_REVIEW,IN_REVIEW'})['data']
        for sub in subs:
            api.patch(f"/v1/reviewSubmissions/{sub['id']}", {'data': {'type': 'reviewSubmissions', 'id': sub['id'],
                                                                       'attributes': {'canceled': True}}})
            print(f"   withdrew the submission from App Review ({sub['attributes'].get('state')})")
        for _ in range(30):
            time.sleep(6)
            versions = api.get(f"/v1/apps/{app['id']}/appStoreVersions",
                               **{'filter[platform]': PLATFORM, 'limit': 20})['data']
            if any(v['attributes']['appStoreState'] == 'DEVELOPER_REJECTED' for v in versions):
                break
    editable = [v for v in versions if v['attributes']['appStoreState'] in
                ('PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED',
                 'INVALID_BINARY')]
    if editable:
        v = editable[0]
    else:
        v = api.post('/v1/appStoreVersions', {'data': {'type': 'appStoreVersions', 'attributes': {
            'platform': PLATFORM, 'versionString': cfg['version']}, 'relationships': {'app': rel('apps', app['id'])}}})['data']
    attrs = {'versionString': cfg['version'], 'releaseType': 'AFTER_APPROVAL'}
    if cfg.get('copyright'):
        attrs['copyright'] = cfg['copyright']
    api.patch(f"/v1/appStoreVersions/{v['id']}", {'data': {'type': 'appStoreVersions', 'id': v['id'], 'attributes': attrs}})
    print(f"   {cfg['version']} ({v['attributes']['appStoreState']}), released when approved")
    return v


@step('Version texts: description, keywords, promotional text, URLs')
def version_texts(api, ver, cfg, meta, first_version):
    existing = {l['attributes']['locale']: l for l in
                api.get(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")['data']}
    out = {}
    for lang, locale in cfg['locales'].items():
        description = meta[lang][{'MAC_OS': 'descriptionMac', 'TV_OS': 'descriptionTV', 'VISION_OS': 'descriptionVision'}.get(PLATFORM, 'description')]
        attrs = {'description': description, 'keywords': meta[lang]['keywords'],
                 'promotionalText': meta[lang]['promotionalText'],
                 'supportUrl': cfg['supportUrl'], 'marketingUrl': cfg['marketingUrl']}
        if not first_version:
            attrs['whatsNew'] = meta[lang]['whatsNew']
        try:
            if locale in existing:
                loc = api.patch(f"/v1/appStoreVersionLocalizations/{existing[locale]['id']}",
                                {'data': {'type': 'appStoreVersionLocalizations', 'id': existing[locale]['id'],
                                          'attributes': attrs}})['data']
            else:
                loc = api.post('/v1/appStoreVersionLocalizations',
                               {'data': {'type': 'appStoreVersionLocalizations', 'attributes': {'locale': locale, **attrs},
                                         'relationships': {'appStoreVersion': rel('appStoreVersions', ver['id'])}}})['data']
            out[lang] = loc
            print(f'   {locale}: done')
        except ApiError as e:
            print(f'   {locale} FAILED: {e}')
            failures.append(f'version texts {locale}: {e}')
    return out


@step('Build')
def attach_build(api, app, ver, cfg):
    if PLATFORM in ('MAC_OS', 'TV_OS', 'VISION_OS'):
        # The Mac and Apple TV builds are numbered by their workflow's runs: the latest one of this version.
        builds = api.get('/v1/builds', **{'filter[app]': app['id'], 'filter[preReleaseVersion.version]': cfg['version'],
                                           'filter[preReleaseVersion.platform]': PLATFORM, 'sort': '-uploadedDate',
                                           'limit': 5})['data']
    else:
        # The build number alone can match an older version's build with the same number: ask for this version's.
        builds = api.get('/v1/builds', **{'filter[app]': app['id'], 'filter[version]': cfg['build'],
                                           'filter[preReleaseVersion.version]': cfg['version'],
                                           'filter[preReleaseVersion.platform]': PLATFORM, 'limit': 5})['data']
    if not builds:
        recent = api.get('/v1/builds', **{'filter[app]': app['id'], 'filter[preReleaseVersion.platform]': PLATFORM,
                                           'sort': '-uploadedDate', 'include': 'preReleaseVersion', 'limit': 5})
        versions = {i['id']: i['attributes'].get('version') for i in recent.get('included', [])}
        for r in recent['data']:
            pre = (r.get('relationships', {}).get('preReleaseVersion', {}).get('data') or {}).get('id')
            a = r['attributes']
            print(f"   recent: {versions.get(pre)} ({a['version']}) {a.get('processingState')} "
                  f"uploaded {a.get('uploadedDate', '')[:16]} expired={a.get('expired')}")
        raise RuntimeError("the build isn't in App Store Connect yet (still processing?)")
    b = builds[0]
    number = b['attributes']['version']
    state = b['attributes'].get('processingState')
    if state != 'VALID':
        raise RuntimeError(f"build {number} is {state} (wait for Apple to finish processing it)")
    api.patch(f"/v1/appStoreVersions/{ver['id']}/relationships/build", rel('builds', b['id']))
    print(f"   build {number} attached")


# Screenshot folders, and the display type App Store Connect files them under (tried in order).
# iPhone Duo has one display type for both screens: the unfolded shots first, then the folded ones (10 at most).
SHOTS = [
    (['iphone-6.9'], ['APP_IPHONE_67']),
    (['ipad-13'], ['APP_IPAD_PRO_3GEN_129']),
    (['iphone-duo-inner', 'iphone-duo-outer'], ['APP_IPHONE_DUO']),
]
SHOTS_MAC = [(['mac'], ['APP_DESKTOP'])]
SHOTS_TV = [(['tv'], ['APP_APPLE_TV'])]
SHOTS_VISION = [(['vision'], ['APP_APPLE_VISION_PRO'])]


def upload_shot(api, set_id, path):
    data = path.read_bytes()
    shot = api.post('/v1/appScreenshots', {'data': {'type': 'appScreenshots', 'attributes': {
        'fileName': path.name, 'fileSize': len(data)},
        'relationships': {'appScreenshotSet': rel('appScreenshotSets', set_id)}}})['data']
    for op in shot['attributes']['uploadOperations']:
        part = data[op['offset']:op['offset'] + op['length']]
        headers = {h['name']: h['value'] for h in op.get('requestHeaders', [])}
        r = requests.request(op['method'], op['url'], data=part, headers=headers, timeout=300)
        r.raise_for_status()
    api.patch(f"/v1/appScreenshots/{shot['id']}", {'data': {'type': 'appScreenshots', 'id': shot['id'], 'attributes': {
        'uploaded': True, 'sourceFileChecksum': hashlib.md5(data).hexdigest()}}})
    return shot['id']


@step('Screenshots')
def screenshots(api, locs, cfg):
    root = HERE / 'appstore-assets'
    uploaded = []
    for lang, loc in locs.items():
        sets = {s['attributes']['screenshotDisplayType']: s for s in
                api.get(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets", limit=50)['data']}
        for folders, types in {'MAC_OS': SHOTS_MAC, 'TV_OS': SHOTS_TV, 'VISION_OS': SHOTS_VISION}.get(PLATFORM, SHOTS):
            folder = ' + '.join(folders)
            files = [f for d in folders for f in sorted((root / d / lang).glob('*.png'))][:10]
            if not files:
                continue
            done = False
            for display in types:
                try:
                    if display in sets:
                        s = sets[display]
                        for old in api.get(f"/v1/appScreenshotSets/{s['id']}/appScreenshots", limit=50)['data']:
                            api.delete(f"/v1/appScreenshots/{old['id']}")
                    else:
                        s = api.post('/v1/appScreenshotSets', {'data': {'type': 'appScreenshotSets', 'attributes': {
                            'screenshotDisplayType': display}, 'relationships': {
                            'appStoreVersionLocalization': rel('appStoreVersionLocalizations', loc['id'])}}})['data']
                    for f in files:
                        uploaded.append((f'{cfg["locales"][lang]} {f.parent.parent.name}/{f.name}',
                                         upload_shot(api, s['id'], f)))
                    print(f"   {cfg['locales'][lang]} {folder}: {len(files)} uploaded ({display})")
                    done = True
                    break
                except ApiError as e:
                    print(f"   {cfg['locales'][lang]} {folder} as {display}: {e}")
            if not done:
                failures.append(f"screenshots {cfg['locales'][lang]} {folder}: no display type accepted")
    # Apple checks each image after the upload (its size above all); wait for the verdicts.
    pending = dict(uploaded)
    for _ in range(40):
        for name, sid in list(pending.items()):
            st = api.get(f'/v1/appScreenshots/{sid}')['data']['attributes'].get('assetDeliveryState') or {}
            if st.get('state') == 'COMPLETE':
                del pending[name]
            elif st.get('state') == 'FAILED':
                errs = '; '.join(e.get('description') or e.get('code', '') for e in st.get('errors') or [])
                print(f'   {name} REJECTED: {errs}')
                failures.append(f'screenshot {name}: {errs}')
                del pending[name]
        if not pending:
            break
        time.sleep(6)
    print(f'   {len(uploaded) - len(pending)} of {len(uploaded)} checked by Apple'
          + (f', {len(pending)} still processing' if pending else ''))


@step('App Review information')
def review(api, ver, cfg):
    video = os.environ.get('REVIEW_VIDEO', '').strip()
    notes = cfg[{'MAC_OS': 'reviewNotesMac', 'TV_OS': 'reviewNotesTV', 'VISION_OS': 'reviewNotesVision'}.get(PLATFORM, 'reviewNotes')].replace('{video}', video or '(link to follow)')
    attrs = {'notes': notes, 'demoAccountRequired': False}
    # The App Review contact, from the run's inputs (masked in the logs; never stored in this public repo).
    for k, env in (('contactFirstName', 'REVIEW_FIRST_NAME'), ('contactLastName', 'REVIEW_LAST_NAME'),
                   ('contactEmail', 'REVIEW_EMAIL'), ('contactPhone', 'REVIEW_PHONE')):
        if os.environ.get(env):
            attrs[k] = os.environ[env].strip()
    try:
        d = api.get(f"/v1/appStoreVersions/{ver['id']}/appStoreReviewDetail")['data']
    except ApiError:
        d = None
    if d:
        api.patch(f"/v1/appStoreReviewDetails/{d['id']}",
                  {'data': {'type': 'appStoreReviewDetails', 'id': d['id'], 'attributes': attrs}})
    else:
        api.post('/v1/appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': attrs,
                                                         'relationships': {'appStoreVersion': rel('appStoreVersions', ver['id'])}}})
    print('   notes and contact set')


@step('App motion (Apple Vision Pro): no high motion')
def vision_motion(api, app, ver):
    # A required visionOS property. Mushaf is a still window: the view never moves on its own.
    # Apple names the field hasHighMotionLabel; try the resources it may live on.
    tried = []
    infos = api.get(f"/v1/apps/{app['id']}/appInfos")['data']
    targets = [('appStoreVersions', ver['id'])] + [('appInfos', i['id']) for i in infos]
    for i in infos:
        try:
            d = api.get(f"/v1/appInfos/{i['id']}/ageRatingDeclaration")['data']
            targets.append(('ageRatingDeclarations', d['id']))
        except ApiError:
            pass
    for type_, id_ in targets:
        try:
            api.patch(f'/v1/{type_}/{id_}', {'data': {'type': type_, 'id': id_,
                                                      'attributes': {'hasHighMotionLabel': False}}})
            print(f'   set on {type_}')
            return
        except ApiError as e:
            tried.append(str(e))
    # Not in the public API yet: set it once in App Store Connect (App Information, App motion).
    print('   not settable through the API: set it in App Store Connect, App Information, App motion')


@step('Submit for review')
def submit(api, app, ver):
    def new_submission():
        sub = api.post('/v1/reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': PLATFORM},
                                                           'relationships': {'app': rel('apps', app['id'])}}})['data']
        api.post('/v1/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
            'reviewSubmission': rel('reviewSubmissions', sub['id']),
            'appStoreVersion': rel('appStoreVersions', ver['id'])}}})
        return sub

    def send(sub):
        api.patch(f"/v1/reviewSubmissions/{sub['id']}", {'data': {'type': 'reviewSubmissions', 'id': sub['id'],
                                                                   'attributes': {'submitted': True}}})

    subs = api.get('/v1/reviewSubmissions', **{'filter[app]': app['id'], 'filter[platform]': PLATFORM,
                                                'filter[state]': 'READY_FOR_REVIEW,UNRESOLVED_ISSUES'})['data']
    if not subs:
        send(new_submission())
        print('   submitted to App Review')
        return
    old = subs[0]
    print(f"   open submission in state {old['attributes'].get('state')}")
    items = api.get(f"/v1/reviewSubmissions/{old['id']}/items")['data']
    for it in items:
        print(f"   item: {it['attributes'].get('state')}")
    if not items:
        # Left empty by an earlier attempt that failed: put the version in it.
        api.post('/v1/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
            'reviewSubmission': rel('reviewSubmissions', old['id']),
            'appStoreVersion': rel('appStoreVersions', ver['id'])}}})
        print('   version added to it')
    try:
        send(old)
        print('   resubmitted to App Review')
        return
    except ApiError as e:
        print(f'   resubmitting it: {e}')
    # Otherwise: cancel it and submit the version in a new one.
    api.patch(f"/v1/reviewSubmissions/{old['id']}", {'data': {'type': 'reviewSubmissions', 'id': old['id'],
                                                               'attributes': {'canceled': True}}})
    print('   canceled it; submitting anew')
    for _ in range(10):
        st = api.get(f"/v1/reviewSubmissions/{old['id']}")['data']['attributes'].get('state')
        if st not in ('CANCELING',):
            break
        time.sleep(5)
    send(new_submission())
    print('   submitted to App Review')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--submit', action='store_true', help='also submit the version for review')
    ap.add_argument('--copyright', default='')
    ap.add_argument('--withdraw', action='store_true', help='take a version waiting for review back first')
    ap.add_argument('--platform', default='IOS', choices=['IOS', 'MAC_OS', 'TV_OS', 'VISION_OS'])
    ap.add_argument('--submit-only', action='store_true', help='only (re)submit: change nothing else')
    args = ap.parse_args()
    listing = json.loads((HERE / 'appstore-metadata' / 'listing.json').read_text())
    cfg, meta = listing['common'], listing['locales']
    if args.copyright:
        cfg['copyright'] = args.copyright
    global PLATFORM, WITHDRAW
    PLATFORM = args.platform
    WITHDRAW = args.withdraw
    print(f'Platform: {PLATFORM}')
    api = Api()
    app = find_app(api, cfg['bundleId'])
    if not app:
        sys.exit(1)
    if args.submit_only:
        ver = version(api, app, cfg)
        if ver:
            if PLATFORM == 'VISION_OS':
                vision_motion(api, app, ver)
            submit(api, app, ver)
        sys.exit(1 if failures else 0)
    info = app_info(api, app, cfg, meta)
    content_rights(api, app)
    if info:
        age_rating(api, info)
    availability(api, app)
    price(api, app)
    ver = version(api, app, cfg)
    if not ver:
        sys.exit(1)
    first = len(api.get(f"/v1/apps/{app['id']}/appStoreVersions", **{'filter[platform]': PLATFORM})['data']) <= 1
    locs = version_texts(api, ver, cfg, meta, first) or {}
    attach_build(api, app, ver, cfg)
    screenshots(api, locs, cfg)
    review(api, ver, cfg)
    if PLATFORM == 'VISION_OS':
        vision_motion(api, app, ver)
    if args.submit:
        if failures:
            print('\nNot submitting: fix the failures above first.')
        else:
            submit(api, app, ver)
    print('\n' + ('All done.' if not failures else 'Failures:\n  ' + '\n  '.join(failures)))
    sys.exit(1 if failures else 0)


if __name__ == '__main__':
    main()
