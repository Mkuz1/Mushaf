"""Creates (or reuses) an internal TestFlight group for Mus'haf with access to every build, and adds the team's
App Store Connect users to it (the account holder first), so they can install builds from the TestFlight app at
once, without Beta App Review. Never prints anyone's email (the run logs are public).

Run by .github/workflows/testflight-internal.yml with the App Store Connect API key in the environment.
"""
import json
import sys
from pathlib import Path

from appstore_listing import Api, ApiError, rel

HERE = Path(__file__).resolve().parent
GROUP = 'Internal'


def main():
    bundle = json.loads((HERE / 'appstore-metadata' / 'listing.json').read_text())['common']['bundleId']
    api = Api()
    app = api.get('/v1/apps', **{'filter[bundleId]': bundle})['data'][0]
    groups = api.get(f"/v1/apps/{app['id']}/betaGroups", limit=50)['data']
    group = next((g for g in groups if g['attributes'].get('isInternalGroup')), None)
    if group:
        print(f"Internal group: {group['attributes']['name']} (exists)")
        if not group['attributes'].get('hasAccessToAllBuilds'):
            api.patch(f"/v1/betaGroups/{group['id']}", {'data': {'type': 'betaGroups', 'id': group['id'],
                                                                 'attributes': {'hasAccessToAllBuilds': True}}})
    else:
        group = api.post('/v1/betaGroups', {'data': {'type': 'betaGroups', 'attributes': {
            'name': GROUP, 'isInternalGroup': True, 'hasAccessToAllBuilds': True},
            'relationships': {'app': rel('apps', app['id'])}}})['data']
        print(f'Internal group: {GROUP} (created, with every build)')

    users = api.get('/v1/users', limit=100)['data']
    users.sort(key=lambda u: 'ACCOUNT_HOLDER' not in u['attributes'].get('roles', []))
    added = 0
    for u in users:
        a = u['attributes']
        who = ('the account holder' if 'ACCOUNT_HOLDER' in a.get('roles', []) else 'a team member')
        try:
            api.post('/v1/betaTesters', {'data': {'type': 'betaTesters', 'attributes': {
                'email': a['username'], 'firstName': a.get('firstName') or '', 'lastName': a.get('lastName') or ''},
                'relationships': {'betaGroups': {'data': [{'type': 'betaGroups', 'id': group['id']}]}}}})
            print(f'Added {who} ({a.get("firstName", "")})')
            added += 1
        except ApiError as e:
            msg = str(e).replace(a['username'], '<email>')
            print(f'{who}: {msg}')
    print(f'{added} tester(s) added.')

    # The newest build of each platform, so a Mac or Apple TV upload doesn't hide the iPhone one.
    for platform in ('IOS', 'MAC_OS', 'TV_OS', 'VISION_OS'):
        found = api.get('/v1/builds', **{'filter[app]': app['id'], 'filter[preReleaseVersion.platform]': platform,
                                          'sort': '-uploadedDate', 'limit': 1,
                                          'include': 'buildBetaDetail,preReleaseVersion'})
        if not found['data']:
            print(f'{platform}: no build')
            continue
        b = found['data'][0]
        inc = found.get('included', [])
        d = next((x['attributes'] for x in inc if x['type'] == 'buildBetaDetails'), {})
        v = next((x['attributes'].get('version') for x in inc if x['type'] == 'preReleaseVersions'), '?')
        print(f"{platform} {v} build {b['attributes']['version']}: {b['attributes'].get('processingState')}, "
              f"expired={b['attributes'].get('expired')}, internal={d.get('internalBuildState')}, "
              f"encryption answered={b['attributes'].get('usesNonExemptEncryption')}")
        if not d:
            # No TestFlight record came with the build: ask for it directly, to see why.
            for path in (f"/v1/builds/{b['id']}/buildBetaDetail", f"/v1/builds/{b['id']}/app",
                         f"/v1/builds/{b['id']}/appStoreVersion"):
                try:
                    r = api.get(path).get('data') or {}
                    a = r.get('attributes', {})
                    print(f"   {path.rsplit('/', 1)[1]}: {r.get('type')} "
                          f"{ {k: a.get(k) for k in ('internalBuildState', 'externalBuildState', 'bundleId', 'versionString', 'appStoreState', 'platform')} }")
                except ApiError as e:
                    print(f"   {path.rsplit('/', 1)[1]}: {e}")
            print(f"   attributes: { {k: b['attributes'].get(k) for k in ('uploadedDate', 'minOsVersion', 'buildAudienceType', 'computedMinMacOsVersion')} }")
        try:
            api.post(f"/v1/betaGroups/{group['id']}/relationships/builds",
                     {'data': [{'type': 'builds', 'id': b['id']}]})
            print('   added to the internal group')
        except ApiError as e:
            print(f'   adding to the group: {e}')
        if b['attributes'].get('usesNonExemptEncryption') is None:
            try:
                api.patch(f"/v1/builds/{b['id']}", {'data': {'type': 'builds', 'id': b['id'],
                                                             'attributes': {'usesNonExemptEncryption': False}}})
                print('   encryption question answered: no')
            except ApiError as e:
                print(f'   encryption question: {e}')

    # The testers: their state, and a new invitation.
    for t in api.get(f"/v1/betaGroups/{group['id']}/betaTesters", limit=50)['data']:
        a = t['attributes']
        print(f"Tester {a.get('firstName', '')}: invite {a.get('inviteType')}, state {a.get('state')}")
        try:
            api.post('/v1/betaTesterInvitations', {'data': {'type': 'betaTesterInvitations', 'relationships': {
                'app': rel('apps', app['id']), 'betaTester': rel('betaTesters', t['id'])}}})
            print('   invitation sent again')
        except ApiError as e:
            print(f"   invitation: {str(e).replace(a.get('email') or '@@', '<email>')}")

    # A public link on the external group: opened on an iPhone, it installs the app in TestFlight without any
    # email (once Beta App Review has approved the build). Limited to 3 testers, as it shows in the public log.
    for g in api.get(f"/v1/apps/{app['id']}/betaGroups", limit=50)['data']:
        if g['attributes'].get('isInternalGroup'):
            continue
        g = api.patch(f"/v1/betaGroups/{g['id']}", {'data': {'type': 'betaGroups', 'id': g['id'], 'attributes': {
            'publicLinkEnabled': True, 'publicLinkLimitEnabled': True, 'publicLinkLimit': 3}}})['data']
        print(f"External group {g['attributes']['name']}: public link {g['attributes'].get('publicLink')}")
        # The newest build of each platform (iPhone/iPad, Mac, Apple TV): in this group, with test notes, and
        # sent to Beta App Review (needed once per build before external testers get it).
        for platform, label in (('IOS', 'iPhone/iPad'), ('MAC_OS', 'Mac'), ('TV_OS', 'Apple TV')):
            found = api.get('/v1/builds', **{'filter[app]': app['id'], 'filter[preReleaseVersion.platform]': platform,
                                              'filter[processingState]': 'VALID', 'sort': '-uploadedDate', 'limit': 1,
                                              'include': 'buildBetaDetail'})
            if not found['data']:
                print(f'   {label}: no processed build')
                continue
            b = found['data'][0]
            n = b['attributes']['version']
            try:
                api.post(f"/v1/betaGroups/{g['id']}/relationships/builds", {'data': [{'type': 'builds', 'id': b['id']}]})
            except ApiError as e:
                print(f'   {label} {n}: adding to the group: {e}')
            locs = api.get(f"/v1/builds/{b['id']}/betaBuildLocalizations")['data']
            if not any(l['attributes'].get('locale') == 'en-US' for l in locs):
                try:
                    api.post('/v1/betaBuildLocalizations', {'data': {'type': 'betaBuildLocalizations', 'attributes': {
                        'locale': 'en-US', 'whatsNew': f"Mus'haf for {label}: read the Madinah Mushaf, listen verse by "
                                                       "verse, and check the surah index, reciters and settings."},
                        'relationships': {'build': rel('builds', b['id'])}}})
                except ApiError as e:
                    print(f'   {label} {n}: test notes: {e}')
            try:
                api.post('/v1/betaAppReviewSubmissions', {'data': {'type': 'betaAppReviewSubmissions',
                                                                   'relationships': {'build': rel('builds', b['id'])}}})
                sent = 'sent to Beta App Review'
            except ApiError as e:
                sent = f'beta review: {e}'
            detail = next((d['attributes'] for d in found.get('included', []) if d['type'] == 'buildBetaDetails'), {})
            print(f"   {label} build {n}: in the group; external state {detail.get('externalBuildState')}; {sent}")
        b = api.get(f"/v1/betaGroups/{g['id']}/builds", limit=20)['data']
        print(f"   builds in it: {', '.join(x['attributes']['version'] for x in b) or 'none'}")
    sys.exit(0)


if __name__ == '__main__':
    main()
