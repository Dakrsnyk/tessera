"""Submits a [testflight] build to App Review once App Store Connect has processed it ([soumettre], PDG 2026-12-12).

    python3 scripts/signing/submit_for_review.py KEY.p8 KEY_ID ISSUER_ID BUNDLE_ID BUILD_NUMBER VERSION

With the CI's App Store Connect key (the one of check_internal_build.py), it:
1. waits until the build BUILD_NUMBER is processed (VALID), at most 45 minutes;
2. takes the App Store version VERSION (« 1.0.3 »): the one being prepared, or a new one, released automatically
   after approval like the earlier ones. It stops without touching anything when another version is waiting for
   review or in review (only one version can be under review: remove it by hand first);
3. writes « What's New » in each language of the store page (French in the French ones, English elsewhere);
4. attaches the build and submits the version to App Review.

Standard library only (+ openssl for the ES256 signature). Exit codes: 0 submitted, 1 an API error or a version
in the way (the message says which), 2 the build was not processed in time (submit by hand in App Store Connect).
"""
import re
import sys
import time
import urllib.error
import urllib.parse

from check_internal_build import call, token

WHATS_NEW = {
    "fr": "Nouveautés de la 1.2 :\n"
          "• Packs d'icônes : 40 packs de 40 icônes originales pour habiller tes apps (clairs, sombres, métal, nature, matières, couleurs vives). 10 packs sont gratuits.\n"
          "• Un guide pas à pas pour poser tes icônes avec Raccourcis, et des icônes assorties à chaque écran d'accueil.\n"
          "• Store et Studio aux nouveaux styles : 50 écrans d'accueil sur des fonds photo, des styles rangés par familles, et les fonds d'écran d'Ardane directement dans le Studio.\n"
          "• Store plus rapide à parcourir : des raccourcis en haut mènent directement aux widgets, écrans d'accueil, icônes, fonds d'écran, styles et packs.\n"
          "• Améliorations et corrections.",
    "en": "What's new in 1.2:\n"
          "• Icon packs: 40 packs of 40 original icons to dress up your apps (light, dark, metal, nature, textures, bright colors). 10 packs are free.\n"
          "• A step-by-step guide to add your icons with Shortcuts, and icons that match every Home Screen.\n"
          "• Store and Studio in the new styles: 50 Home Screens on photo wallpapers, styles sorted into families, and Ardane's wallpapers right in the Studio.\n"
          "• A faster Store: shortcuts at the top take you straight to widgets, Home Screens, icons, wallpapers, styles and packs.\n"
          "• Improvements and fixes.",
}
# States of a version that can still take a build and be submitted.
EDITABLE = {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
# States of a version under review or approved but not yet live: a new submission has to wait for it.
IN_THE_WAY = {"WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_DEVELOPER_RELEASE", "PENDING_APPLE_RELEASE", "ACCEPTED",
              "PROCESSING_FOR_APP_STORE", "PROCESSING_FOR_DISTRIBUTION", "WAITING_FOR_EXPORT_COMPLIANCE"}


def state_of(item):
    """`appStoreState` (older) or `appVersionState` (newer name of the same field)."""
    attributes = item["attributes"]
    return attributes.get("appStoreState") or attributes.get("appVersionState") or ""


class Session:
    """A JWT renewed before its 15 minutes run out."""

    def __init__(self, key_path, key_id, issuer):
        self.args = (key_path, key_id, issuer)
        self.made = 0

    def __call__(self, method, path, body=None):
        if time.time() - self.made > 10 * 60:
            self.jwt = token(*self.args)
            self.made = time.time()
        for attempt in range(5):
            try:
                return call(method, path, self.jwt, body)
            except urllib.error.HTTPError as error:
                # Only GET and PATCH are tried again: a POST that Apple ran anyway would be doubled.
                if (error.code >= 500 or error.code == 429) and attempt < 4 and method != "POST":
                    time.sleep(20 * (attempt + 1))  # a passing outage of App Store Connect: try again
                    continue
                detail = error.read().decode(errors="replace")[:1500]
                raise SystemExit(f"submit: {method} {path.split('?')[0]} failed ({error.code}): {detail}") from None
            except (urllib.error.URLError, TimeoutError) as error:
                if attempt < 4 and method != "POST":
                    time.sleep(20 * (attempt + 1))
                    continue
                raise SystemExit(f"submit: {method} {path.split('?')[0]} unreachable: {error}") from None


def wait_for_build(api, app_id, build_number):
    query = urllib.parse.urlencode({"filter[app]": app_id, "filter[version]": build_number,
                                    "fields[builds]": "version,processingState,expired,buildAudienceType"})
    deadline = time.time() + 45 * 60
    while time.time() < deadline:
        builds = api("GET", "/builds?" + query)["data"]
        if builds:
            state = builds[0]["attributes"].get("processingState")
            if state == "VALID":
                audience = builds[0]["attributes"].get("buildAudienceType")
                if audience and audience != "APP_STORE_ELIGIBLE":
                    raise SystemExit(f"submit: build {build_number} is {audience}, never submitted to the App Store")
                return builds[0]["id"]
            if state in ("FAILED", "INVALID"):
                raise SystemExit(f"submit: build {build_number} is {state} in App Store Connect")
        time.sleep(30)
    return None


def version_to_submit(api, app_id, version):
    versions = api("GET", f"/apps/{app_id}/appStoreVersions?" + urllib.parse.urlencode(
        {"filter[platform]": "IOS", "limit": "20"}))["data"]
    for item in versions:
        state, string = state_of(item), item["attributes"]["versionString"]
        if state in IN_THE_WAY:
            raise SystemExit(f"submit: version {string} is {state}; nothing submitted (only one version under review)")
    for item in versions:
        state, string = state_of(item), item["attributes"]["versionString"]
        if state in EDITABLE:
            if string != version:
                # A version prepared by hand with another number: left alone, to settle in App Store Connect.
                raise SystemExit(f"submit: version {string} is being prepared ({state}), not {version}; nothing submitted")
            print(f"submit: version {version} found ({state})")
            return item["id"]
    created = api("POST", "/appStoreVersions", {"data": {
        "type": "appStoreVersions",
        "attributes": {"platform": "IOS", "versionString": version, "releaseType": "AFTER_APPROVAL"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    print(f"submit: version {version} created")
    return created["id"]


def write_whats_new(api, version_id):
    localizations = api("GET", f"/appStoreVersions/{version_id}/appStoreVersionLocalizations?limit=50")["data"]
    if not localizations:
        raise SystemExit("submit: the version has no store language to write What's New in")
    for item in localizations:
        locale = item["attributes"]["locale"]
        text = WHATS_NEW["fr" if locale.lower().startswith("fr") else "en"]
        api("PATCH", f"/appStoreVersionLocalizations/{item['id']}", {"data": {
            "type": "appStoreVersionLocalizations", "id": item["id"], "attributes": {"whatsNew": text}}})
    print(f"submit: What's New written in {', '.join(i['attributes']['locale'] for i in localizations) or 'no language'}")


def submit(api, app_id, version_id):
    # A submission left open (created but not sent) is reused rather than doubled.
    submissions = api("GET", "/reviewSubmissions?" + urllib.parse.urlencode(
        {"filter[app]": app_id, "filter[platform]": "IOS", "limit": "50"}))["data"]
    open_ones = [i for i in submissions if i["attributes"].get("state") in ("READY_FOR_REVIEW", "UNRESOLVED_ISSUES")]
    if open_ones:
        submission_id = open_ones[0]["id"]
        print(f"submit: open submission reused ({open_ones[0]['attributes'].get('state')})")
    else:
        submission_id = api("POST", "/reviewSubmissions", {"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]["id"]
    items = api("GET", f"/reviewSubmissions/{submission_id}/items?limit=50&include=appStoreVersion")["data"]
    linked = [(i.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") for i in items]
    if any(other != version_id for other in linked):
        # Something else waits in that submission (another version, an in-app purchase…): never sent along unseen.
        raise SystemExit("submit: the open submission in App Store Connect holds other items; nothing submitted")
    if version_id not in linked:
        api("POST", "/reviewSubmissionItems", {"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission_id}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version_id}}}}})
    result = api("PATCH", f"/reviewSubmissions/{submission_id}", {"data": {
        "type": "reviewSubmissions", "id": submission_id, "attributes": {"submitted": True}}})["data"]
    return result["attributes"].get("state")


def main():
    key_path, key_id, issuer, bundle_id, build_number, version = sys.argv[1:7]
    if not re.fullmatch(r"\d+(\.\d+){1,2}", version):
        print(f"submit: version '{version}' is not a version number")
        return 1
    api = Session(key_path, key_id, issuer)
    apps = api("GET", "/apps?" + urllib.parse.urlencode({"filter[bundleId]": bundle_id}))["data"]
    if not apps:
        print(f"submit: app {bundle_id} not found")
        return 1
    app_id = apps[0]["id"]
    build_id = wait_for_build(api, app_id, build_number)
    if not build_id:
        print(f"submit: build {build_number} not processed after 45 min, submit it by hand in App Store Connect")
        return 2
    print(f"submit: build {build_number} processed")
    version_id = version_to_submit(api, app_id, version)
    write_whats_new(api, version_id)
    api("PATCH", f"/appStoreVersions/{version_id}/relationships/build",
        {"data": {"type": "builds", "id": build_id}})
    print(f"submit: build {build_number} attached to version {version}")
    state = submit(api, app_id, version_id)
    if state not in ("WAITING_FOR_REVIEW", "IN_REVIEW", "COMPLETING", "COMPLETE"):
        print(f"submit: version {version} (build {build_number}) NOT submitted, state {state}; finish in App Store Connect")
        return 1
    print(f"submit: version {version} (build {build_number}) sent to App Review, state {state}")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit as stop:
        if isinstance(stop.code, str):  # an API error or a version in the way: in the CI report too (stdout)
            print(stop.code, flush=True)
            sys.exit(1)
        raise
    except Exception as error:  # anything else, also in the report rather than only in the job log
        print(f"submit: {type(error).__name__}: {error}", flush=True)
        sys.exit(1)
