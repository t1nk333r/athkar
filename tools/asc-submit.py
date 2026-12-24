#!/usr/bin/env python3
"""Submit an App Store version of the app for review, or release an approved one, through the App Store Connect API.

`.github/workflows/ios-store-submit.yml` runs it with the team API key from the repository secrets. It finds the
uploaded build for the version and build number, makes the App Store version (or takes the open one that has this
version number), attaches the build, sets the release to manual, or with --auto-release to right after
approval, writes What's New from `store/<locale>/whats_new.txt`
and submits the version for review. Without --submit it only reads: it prints what it would change and changes
nothing. With --release it releases the approved version named by --version that is waiting for its manual release
(PENDING_DEVELOPER_RELEASE); App Store Connect allows no new version while one waits there. --build is not needed
then.

Environment: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (the .p8 file's text) and ATHKAR_BUNDLE_ID.
Needs the `cryptography` package, for the ES256 token.
"""

import argparse
import base64
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

API = "https://api.appstoreconnect.apple.com"
ROOT = Path(__file__).resolve().parent.parent

# Version states in which the version and its metadata can still be edited.
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
# A version in one of these is already with App Review.
IN_REVIEW = {"WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_DEVELOPER_RELEASE", "PROCESSING_FOR_DISTRIBUTION",
             "ACCEPTED", "PENDING_APPLE_RELEASE"}


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


class Api:
    def __init__(self, key_id, issuer_id, key_text):
        self.key_id = key_id
        self.issuer_id = issuer_id
        self.key = serialization.load_pem_private_key(key_text.encode(), password=None)
        self.token = None
        self.expires = 0

    def bearer(self):
        now = int(time.time())
        if self.token is None or now > self.expires - 60:
            self.expires = now + 15 * 60
            header = {"alg": "ES256", "kid": self.key_id, "typ": "JWT"}
            claims = {"iss": self.issuer_id, "iat": now, "exp": self.expires, "aud": "appstoreconnect-v1"}
            signing_input = (b64url(json.dumps(header, separators=(",", ":")).encode()) + "."
                             + b64url(json.dumps(claims, separators=(",", ":")).encode()))
            r, s = decode_dss_signature(self.key.sign(signing_input.encode(), ec.ECDSA(hashes.SHA256())))
            self.token = signing_input + "." + b64url(r.to_bytes(32, "big") + s.to_bytes(32, "big"))
        return self.token

    def call(self, method, path, params=None, body=None):
        url = API + path
        if params:
            url += "?" + urllib.parse.urlencode(params)
        data = json.dumps(body).encode() if body is not None else None
        request = urllib.request.Request(url, data=data, method=method)
        request.add_header("Authorization", "Bearer " + self.bearer())
        if data is not None:
            request.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                text = response.read()
        except urllib.error.HTTPError as error:
            fail(f"{method} {path} returned {error.code}", error.read())
        return json.loads(text) if text else {}

    def get(self, path, **params):
        return self.call("GET", path, params=params)


def fail(message, payload=None):
    print(f"::error::{message}")
    if payload:
        try:
            for item in json.loads(payload).get("errors", []):
                detail = item.get("detail") or item.get("title")
                print(f"  {item.get('code')}: {detail}")
                for associated in (item.get("meta") or {}).get("associatedErrors", {}).values():
                    for nested in associated:
                        print(f"    {nested.get('code')}: {nested.get('detail') or nested.get('title')}")
        except ValueError:
            print(payload.decode(errors="replace")[:2000])
    sys.exit(1)


def state_of(version):
    attributes = version["attributes"]
    return attributes.get("appVersionState") or attributes.get("appStoreState")


def whats_new_texts():
    texts = {}
    for path in sorted((ROOT / "store").glob("*/whats_new.txt")):
        text = path.read_text(encoding="utf-8").removesuffix("\n")
        if not text.strip():
            fail(f"{path.relative_to(ROOT)} is empty")
        if len(text) > 4000:
            fail(f"{path.relative_to(ROOT)} has {len(text)} characters; What's New allows 4,000")
        texts[path.parent.name] = text
    if not texts:
        fail("no store/<locale>/whats_new.txt")
    return texts


def text_for(locale, texts):
    """store/ar holds the Arabic copy, so it serves ar-SA; an exact folder name wins."""
    return texts.get(locale) or texts.get(locale.split("-")[0])


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--version", required=True, help="CFBundleShortVersionString, such as 1.24")
    parser.add_argument("--build", help="CFBundleVersion, such as 25")
    parser.add_argument("--submit", action="store_true", help="make the changes and submit; without it, only read")
    parser.add_argument("--release", action="store_true",
                        help="release the approved version named by --version (PENDING_DEVELOPER_RELEASE); "
                             "without --submit, only read")
    parser.add_argument("--auto-release", action="store_true",
                        help="have the App Store release the version as soon as App Review approves it")
    parser.add_argument("--replace-open-version", action="store_true",
                        help="give an open version that was never submitted this version number")
    args = parser.parse_args()
    if not re.fullmatch(r"\d+(\.\d+){1,2}", args.version):
        fail(f"version {args.version!r} is not like 1.24")
    if not args.release and not args.build:
        fail("--build is required unless --release is given")
    if args.release and args.auto_release:
        fail("--release releases an approved version; --auto-release goes with a submission")
    if args.build and not re.fullmatch(r"\d+", args.build):
        fail(f"build {args.build!r} is not a number")

    missing = [name for name in ("ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8", "ATHKAR_BUNDLE_ID")
               if not os.environ.get(name)]
    if missing:
        fail(f"not set: {' '.join(missing)}")
    api = Api(os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"], os.environ["ASC_KEY_P8"])
    texts = whats_new_texts()
    dry = not args.submit
    release_type = "AFTER_APPROVAL" if args.auto_release else "MANUAL"
    release_step = "set the release to automatic, after approval" if args.auto_release else "set the release to manual"
    plan = []

    apps = api.get("/v1/apps", **{"filter[bundleId]": os.environ["ATHKAR_BUNDLE_ID"]})["data"]
    if len(apps) != 1:
        fail(f"expected one app with the bundle ID, found {len(apps)}")
    app = apps[0]
    print(f"App: {app['attributes']['name']} ({app['id']})")

    if args.release:
        release(api, app, args.version, dry)
        return

    builds = api.get("/v1/builds", **{"filter[app]": app["id"], "filter[version]": args.build,
                                      "filter[preReleaseVersion.version]": args.version,
                                      "filter[preReleaseVersion.platform]": "IOS"})["data"]
    if len(builds) != 1:
        fail(f"no uploaded build {args.version} ({args.build}) in App Store Connect" if not builds
             else f"{len(builds)} builds match {args.version} ({args.build})")
    build = builds[0]
    build_state = build["attributes"].get("processingState")
    print(f"Build: {args.version} ({args.build}), {build_state}, uploaded {build['attributes'].get('uploadedDate')}")
    if build_state != "VALID":
        fail(f"build {args.build} is {build_state}, not VALID: wait until App Store Connect has processed it")
    if build["attributes"].get("expired"):
        fail(f"build {args.build} has expired")

    versions = api.get(f"/v1/apps/{app['id']}/appStoreVersions",
                       **{"filter[platform]": "IOS", "limit": "50"})["data"]
    for version in versions:
        print(f"  version {version['attributes']['versionString']}: {state_of(version)}")
    same = [v for v in versions if v["attributes"]["versionString"] == args.version]
    open_versions = [v for v in versions if state_of(v) in EDITABLE]

    version = None
    if same:
        version = same[0]
        state = state_of(version)
        if state in IN_REVIEW:
            print(f"::notice::Version {args.version} is already {state}; nothing to do.")
            return
        if state not in EDITABLE:
            fail(f"version {args.version} is {state} and can't take a new build: use a higher version number")
    elif open_versions:
        version = open_versions[0]
        other = version["attributes"]["versionString"]
        if state_of(version) != "PREPARE_FOR_SUBMISSION" or not args.replace_open_version:
            fail(f"version {other} is still open ({state_of(version)}), and App Store Connect allows one open "
                 f"version. Run again with replace_open_version to make it {args.version}, or finish it first.")
        plan.append(f"rename open version {other} to {args.version}")
    else:
        plan.append(f"create version {args.version}")

    if version is not None:
        attached = api.get(f"/v1/appStoreVersions/{version['id']}/relationships/build").get("data")
        if not attached or attached["id"] != build["id"]:
            plan.append(f"attach build {args.build}")
        if version["attributes"].get("releaseType") != release_type:
            plan.append(release_step)
    else:
        plan += [f"attach build {args.build}", release_step]
    plan += ["write What's New", "submit for review"]

    if dry:
        print("Dry run, nothing changed. A run with submit would:")
        for step in plan:
            print(f"  - {step}")
        if version is not None:
            check_localizations(api, version, texts, dry=True)
        return

    if version is None:
        version = api.call("POST", "/v1/appStoreVersions", body={"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": args.version, "releaseType": release_type},
            "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
        print(f"Created version {args.version} ({version['id']})")
    else:
        version = api.call("PATCH", f"/v1/appStoreVersions/{version['id']}", body={"data": {
            "type": "appStoreVersions", "id": version["id"],
            "attributes": {"versionString": args.version, "releaseType": release_type}}})["data"]
        print(f"Version {args.version} ({version['id']}): {release_step}")
    api.call("PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build",
             body={"data": {"type": "builds", "id": build["id"]}})
    print(f"Attached build {args.build}")
    check_localizations(api, version, texts, dry=False)
    submit(api, app, version, args.auto_release)


def check_localizations(api, version, texts, dry):
    localizations = api.get(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]
    if not localizations:
        fail(f"version {version['attributes']['versionString']} has no localizations")
    for localization in localizations:
        locale = localization["attributes"]["locale"]
        text = text_for(locale, texts)
        if text is None:
            fail(f"no store/<locale>/whats_new.txt for {locale}")
        if localization["attributes"].get("whatsNew") == text:
            print(f"What's New ({locale}): already the store copy")
            continue
        if dry:
            print(f"What's New ({locale}) would become:\n{text}")
            continue
        api.call("PATCH", f"/v1/appStoreVersionLocalizations/{localization['id']}", body={"data": {
            "type": "appStoreVersionLocalizations", "id": localization["id"],
            "attributes": {"whatsNew": text}}})
        print(f"What's New ({locale}): written")


def release(api, app, version_string, dry):
    versions = api.get(f"/v1/apps/{app['id']}/appStoreVersions",
                       **{"filter[platform]": "IOS", "limit": "50"})["data"]
    for version in versions:
        print(f"  version {version['attributes']['versionString']}: {state_of(version)}")
    same = [v for v in versions if v["attributes"]["versionString"] == version_string]
    if not same:
        fail(f"no App Store version {version_string}")
    version = same[0]
    state = state_of(version)
    if state == "READY_FOR_DISTRIBUTION":
        print(f"Version {version_string} is already live; nothing to do.")
        return
    if state != "PENDING_DEVELOPER_RELEASE":
        fail(f"version {version_string} is {state}, not PENDING_DEVELOPER_RELEASE")
    if dry:
        print(f"Dry run, nothing changed. A run with --submit would release version {version_string}.")
        return
    api.call("POST", "/v1/appStoreVersionReleaseRequests", body={"data": {
        "type": "appStoreVersionReleaseRequests",
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
    print(f"::notice::Released version {version_string}. It goes live once App Store Connect finishes processing it.")


def submit(api, app, version, auto_release):
    submissions = api.get("/v1/reviewSubmissions", **{"filter[app]": app["id"], "filter[platform]": "IOS",
                                                      "limit": "20"})["data"]
    busy = [s for s in submissions if s["attributes"].get("state") in {"WAITING_FOR_REVIEW", "IN_REVIEW"}]
    if busy:
        fail(f"review submission {busy[0]['id']} is already {busy[0]['attributes']['state']}")
    drafts = [s for s in submissions if s["attributes"].get("state") == "READY_FOR_REVIEW"]
    if drafts:
        submission = drafts[0]
        print(f"Using the unsent review submission {submission['id']}")
    else:
        submission = api.call("POST", "/v1/reviewSubmissions", body={"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app["id"]}}}}})["data"]
        print(f"Created review submission {submission['id']}")

    items = api.get(f"/v1/reviewSubmissions/{submission['id']}/items", include="appStoreVersion")["data"]
    listed = {(item.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") for item in items}
    if version["id"] not in listed:
        api.call("POST", "/v1/reviewSubmissionItems", body={"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission["id"]}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
        print("Added the version to the submission")

    result = api.call("PATCH", f"/v1/reviewSubmissions/{submission['id']}", body={"data": {
        "type": "reviewSubmissions", "id": submission["id"], "attributes": {"submitted": True}}})["data"]
    then = ("It releases by itself once App Review approves it." if auto_release
            else "It releases only when someone presses Release in App Store Connect.")
    print(f"::notice::Submitted version {version['attributes']['versionString']} for review: "
          f"{result['attributes'].get('state')}. {then}")


if __name__ == "__main__":
    main()
