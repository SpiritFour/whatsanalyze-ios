#!/usr/bin/env python3
"""Checks the App Store Connect API key before a TestFlight build.

Signs a JWT with the .p8 key (via the openssl CLI, no pip packages) and asks
App Store Connect for the app with the given bundle id, so a wrong key, issuer,
role or a missing app record fails here with a clear message instead of deep in
xcodebuild.

usage: asc-preflight.py <key.p8> <key id> <issuer id> <bundle id> [team id]
"""
import base64
import json
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


def b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """ECDSA DER signature (SEQUENCE of r, s) to the 64-byte r||s JWT wants."""
    assert der[0] == 0x30
    index = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        assert der[index] == 0x02
        length = der[index + 1]
        value = der[index + 2 : index + 2 + length]
        parts.append(value.lstrip(b"\x00").rjust(32, b"\x00"))
        index += 2 + length
    return b"".join(parts)


def token(key_path: str, key_id: str, issuer: str) -> str:
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    now = int(time.time())
    payload = b64url(json.dumps({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{header}.{payload}".encode()
    der = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", key_path],
        input=signing_input, capture_output=True, check=True,
    ).stdout
    return f"{header}.{payload}.{b64url(der_to_raw(der))}"


def get(path: str, jwt: str) -> dict:
    request = urllib.request.Request(
        f"https://api.appstoreconnect.apple.com{path}",
        headers={"Authorization": f"Bearer {jwt}"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return json.load(response)


def main() -> int:
    key_path, key_id, issuer, bundle_id = sys.argv[1:5]
    team_id = sys.argv[5] if len(sys.argv) > 5 else None
    try:
        jwt = token(key_path, key_id, issuer)
    except subprocess.CalledProcessError as error:
        print(f"::error::The .p8 key could not be read: {error.stderr.decode().strip()}")
        return 1
    try:
        apps = get(f"/v1/apps?filter[bundleId]={urllib.parse.quote(bundle_id)}&fields[apps]=name,bundleId", jwt)
    except urllib.error.HTTPError as error:
        body = error.read().decode(errors="replace")
        hint = {
            401: "Key ID, issuer ID or .p8 do not belong together (or the key was revoked).",
            403: "The key's role is too low. Use an Admin key (App Manager cannot create distribution certificates).",
        }.get(error.code, "")
        print(f"::error::App Store Connect API answered {error.code}. {hint} {body[:300]}")
        return 1
    if not apps.get("data"):
        print(f"::error::No app with bundle id {bundle_id} in this App Store Connect team. "
              "Check the bundle id of the app record, or set the APP_BUNDLE_ID variable to it.")
        return 1
    app = apps["data"][0]["attributes"]
    print(f"App Store Connect key OK; app '{app['name']}' ({app['bundleId']}) found.")

    # The App ID prefix (seedId) of the bundle id is the team it belongs to.
    # xcodebuild reports "No Account for Team" when DEVELOPMENT_TEAM differs.
    try:
        ids = get(f"/v1/bundleIds?filter[identifier]={urllib.parse.quote(bundle_id)}&fields[bundleIds]=identifier,seedId", jwt)
        exact = [item for item in ids.get("data", []) if item["attributes"]["identifier"] == bundle_id]
        if not exact:
            print(f"::error::Bundle id {bundle_id} is not registered under Certificates, Identifiers & Profiles.")
            return 1
        seed = exact[0]["attributes"].get("seedId")
        if team_id and seed and seed != team_id.strip():
            print(f"::error::APPLE_TEAM_ID does not match this key's team. The bundle id {bundle_id} "
                  f"belongs to team {seed}; set the APPLE_TEAM_ID secret to {seed}.")
            return 1
        print(f"Bundle id registered; team ID matches APPLE_TEAM_ID." if team_id else f"Bundle id registered (team {seed}).")
    except urllib.error.HTTPError as error:
        print(f"::warning::Could not read bundle ids ({error.code}).")

    # The share extension and the app share an App Group. API keys cannot
    # create or assign App Groups, so that is a one-time step in the portal;
    # without it the export fails with "Authentication failed".
    problems = []
    for identifier in (bundle_id, f"{bundle_id}.share"):
        try:
            found = get(f"/v1/bundleIds?filter[identifier]={urllib.parse.quote(identifier)}&include=bundleIdCapabilities&limit=5", jwt)
        except urllib.error.HTTPError as error:
            print(f"::warning::Could not read {identifier} ({error.code}).")
            continue
        match = [item for item in found.get("data", []) if item["attributes"]["identifier"] == identifier]
        if not match:
            problems.append(f"register the identifier {identifier}")
            continue
        capability_ids = {ref["id"] for ref in match[0].get("relationships", {}).get("bundleIdCapabilities", {}).get("data", [])}
        types = {item["attributes"].get("capabilityType") for item in found.get("included", []) if item["id"] in capability_ids}
        # Private Cloud Compute shows here once Apple granted it and it is enabled.
        print(f"Capabilities on {identifier}: {', '.join(sorted(filter(None, types)))}")
        if "APP_GROUPS" not in types:
            problems.append(f"enable App Groups on {identifier} and select group.{bundle_id}")
    if problems:
        print("::error::One-time setup missing at developer.apple.com → Certificates, Identifiers & Profiles: "
              f"create the App Group group.{bundle_id} (Identifiers → App Groups), then " + "; ".join(problems) + ".")
        return 1
    print(f"App Group capability enabled on {bundle_id} and {bundle_id}.share.")

    # The products the app sells (ProductID in App/Core/Store/Store.swift)
    # must exist with exactly these ids; a missing one leaves the paywall
    # empty. A warning only: TestFlight builds are useful without them.
    try:
        import os
        import re
        here = os.path.dirname(os.path.abspath(__file__))
        with open(os.path.join(here, "..", "App", "Core", "Store", "Store.swift"), encoding="utf-8") as source:
            wanted = set(re.findall(r'static let \w+ = "(com\.[\w.]+)"', source.read()))
        app_id = apps["data"][0]["id"]
        found = {}
        groups = get(f"/v1/apps/{app_id}/subscriptionGroups?include=subscriptions&limit=50", jwt)
        for item in groups.get("included", []):
            if item.get("type") == "subscriptions":
                found[item["attributes"]["productId"]] = item["attributes"].get("state")
        purchases = get(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=200", jwt)
        for item in purchases.get("data", []):
            found[item["attributes"]["productId"]] = item["attributes"].get("state")
        for product in sorted(wanted):
            state = found.get(product)
            if state is None:
                print(f"::warning::Product {product} does not exist in App Store Connect yet.")
            else:
                print(f"Product {product}: {state}")
    except (OSError, urllib.error.HTTPError, KeyError) as error:
        print(f"::warning::Could not check the products ({error}).")

    # Only Admin keys may read the team's users; cloud signing at export needs
    # an Admin key too ("No Accounts with App Store Connect Access" otherwise).
    try:
        get("/v1/users?limit=1", jwt)
        print("Key has the Admin role.")
    except urllib.error.HTTPError as error:
        if error.code == 403:
            print("::warning::This API key does not look like an Admin key (it may not read the team's users). "
                  "xcodebuild's cloud signing needs Admin: create a Team key with the Admin role in "
                  "App Store Connect → Users and Access → Integrations, and replace the three APP_STORE_CONNECT_* secrets.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
