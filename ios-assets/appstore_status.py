"""Prints where Mus'haf stands in App Store review on each platform (iPhone/iPad, Mac, Apple TV, Vision Pro): the
newest versions and their state, with the build attached, and the latest review submissions. Reads only; changes
nothing. Run by .github/workflows/store-status.yml with the App Store Connect API key in the environment.
"""
import json
from pathlib import Path

from appstore_listing import Api

HERE = Path(__file__).resolve().parent
PLATFORMS = (('IOS', 'iPhone/iPad'), ('MAC_OS', 'Mac'), ('TV_OS', 'Apple TV'), ('VISION_OS', 'Vision Pro'))
# What each state means for the person waiting.
MEANING = {
    'READY_FOR_SALE': 'live on the App Store',
    'READY_FOR_DISTRIBUTION': 'live on the App Store',
    'WAITING_FOR_REVIEW': 'waiting for Apple to start the review',
    'IN_REVIEW': 'Apple is reviewing it now',
    'PENDING_DEVELOPER_RELEASE': 'approved, waiting for you to release it',
    'PROCESSING_FOR_DISTRIBUTION': 'approved, going live',
    'PROCESSING_FOR_APP_STORE': 'approved, going live',
    'REJECTED': 'rejected: see App Store Connect for Apple\'s message',
    'METADATA_REJECTED': 'rejected (store listing): see App Store Connect',
    'DEVELOPER_REJECTED': 'withdrawn from review',
    'PREPARE_FOR_SUBMISSION': 'not submitted yet',
}


def main():
    bundle = json.loads((HERE / 'appstore-metadata' / 'listing.json').read_text())['common']['bundleId']
    api = Api()
    app = api.get('/v1/apps', **{'filter[bundleId]': bundle})['data'][0]
    for platform, label in PLATFORMS:
        versions = api.get(f"/v1/apps/{app['id']}/appStoreVersions",
                           **{'filter[platform]': platform, 'limit': 3, 'include': 'build'})
        builds = {b['id']: b['attributes'].get('version') for b in versions.get('included', []) if b['type'] == 'builds'}
        print(f'== {label}')
        for v in versions['data']:
            a = v['attributes']
            build = (v.get('relationships', {}).get('build', {}).get('data') or {}).get('id')
            state = a.get('appVersionState') or a.get('appStoreState')
            print(f"   {a['versionString']} (build {builds.get(build, '-')}): {state} - "
                  f"{MEANING.get(state, MEANING.get(a.get('appStoreState'), ''))}; created {a.get('createdDate', '')[:10]}")
    subs = api.get('/v1/reviewSubmissions', **{'filter[app]': app['id'], 'limit': 8})['data']
    print('== Review submissions (newest first)')
    for s in sorted(subs, key=lambda s: s['attributes'].get('submittedDate') or '', reverse=True):
        a = s['attributes']
        print(f"   {a.get('platform')}: {a.get('state')}, submitted {(a.get('submittedDate') or '-')[:16]}")


if __name__ == '__main__':
    main()
