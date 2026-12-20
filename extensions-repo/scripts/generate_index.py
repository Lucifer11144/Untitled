#!/usr/bin/env python3
"""Generate index.json and index.min.json for the signed extension APKs.

The emitted index matches what com.jigyasa.app's repository importer reads
(android/app/src/main/kotlin/com/jigyasa/app/extensions/
ExtensionRepositoryManager.kt):

  * root ``extensions`` array
  * per-entry ``name``, ``pkg``, ``id``, ``version``, ``versionCode``,
    ``apkUrl``, ``sha256``, ``signerSha256`` and ``factoryClass``

Extra descriptive fields are ignored by the parser and are safe for humans
and future app versions. ``apkUrl`` is absolute when a base URL is supplied
(the default), and relative to ``index.json`` when ``--base-url ""`` is used.

Usage:
    python scripts/generate_index.py
    python scripts/generate_index.py --base-url https://example.github.io/repo
    EXTENSIONS_REPO_BASE_URL=https://example.github.io/repo python scripts/generate_index.py
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_DIST = ROOT / "dist"
DEFAULT_BASE_URL = "https://lucifer11144.github.io/Untitled"
EXTENSION_API_VERSION = 1
MIN_SDK = 24
MAX_APK_BYTES = 80 * 1024 * 1024
MAX_INDEX_BYTES = 2 * 1024 * 1024

REQUIRED_FIELDS = (
    "id",
    "name",
    "package",
    "version",
    "versionCode",
    "factoryClass",
)
HEX64 = re.compile(r"^[0-9a-fA-F]{64}$")
SAFE_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]*$")


class GeneratorError(RuntimeError):
    """A user-facing metadata or packaging failure."""


def parse_properties(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw_line in path.read_text(encoding="utf-8-sig").splitlines():
        line = raw_line.strip()
        if not line or line.startswith(("#", "!")):
            continue
        eq = line.find("=")
        colon = line.find(":")
        if eq >= 0 and (colon < 0 or eq < colon):
            sep = eq
        elif colon >= 0:
            sep = colon
        else:
            sep = -1
        if sep >= 0:
            key, value = line[:sep].strip(), line[sep + 1 :].strip()
        else:
            key, value = line, ""
        values[key] = value
    return values


def load_extensions() -> list[dict[str, str]]:
    modules: list[dict[str, str]] = []
    for prop_file in sorted((ROOT / "extensions").glob("*/extension.properties")):
        values = parse_properties(prop_file)
        for key in REQUIRED_FIELDS:
            if not values.get(key, "").strip():
                raise GeneratorError(f"{prop_file} is missing required field '{key}'")
        values = {key: value.strip() for key, value in values.items()}
        if not SAFE_ID.match(values["id"]):
            raise GeneratorError(f"Unsafe extension id in {prop_file}: {values['id']!r}")
        if not values["versionCode"].isdigit() or int(values["versionCode"]) <= 0:
            raise GeneratorError(f"versionCode must be a positive integer in {prop_file}")
        if not values["factoryClass"].strip():
            raise GeneratorError(f"factoryClass is empty in {prop_file}")
        values["_module"] = prop_file.parent.name
        modules.append(values)
    if not modules:
        raise GeneratorError("No extensions/<module>/extension.properties files found.")
    return modules


def normalize_base_url(raw: str) -> str:
    value = raw.strip().rstrip("/")
    if not value:
        return ""
    if value.endswith("/index.json"):
        value = value[: -len("/index.json")].rstrip("/")
    if not value.startswith("https://"):
        raise GeneratorError(
            "--base-url must be an https:// URL (or empty for relative apkUrl values)."
        )
    return value


def sha256_hex(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def generated_at() -> str:
    epoch = os.environ.get("SOURCE_DATE_EPOCH", "").strip()
    if epoch:
        try:
            moment = datetime.fromtimestamp(int(epoch), tz=timezone.utc)
        except ValueError as error:
            raise GeneratorError(f"Invalid SOURCE_DATE_EPOCH: {epoch!r}") from error
    else:
        moment = datetime.now(timezone.utc)
    return moment.strftime("%Y-%m-%dT%H:%M:%SZ")


def build_index(dist: Path, base_url: str, repository_name: str) -> dict[str, object]:
    signer_file = dist / "signer-sha256.txt"
    if not signer_file.is_file():
        raise GeneratorError(
            f"Missing {signer_file}. Run scripts/build_and_sign.py first."
        )
    signer = signer_file.read_text(encoding="utf-8").strip().upper()
    if not HEX64.match(signer):
        raise GeneratorError(f"Invalid signer SHA-256 in {signer_file}: {signer!r}")

    entries: list[dict[str, object]] = []
    for module in load_extensions():
        extension_id = module["id"]
        version = module["version"]
        filename = f"{extension_id}-{version}.apk"
        apk_path = dist / "apks" / filename
        if not apk_path.is_file():
            raise GeneratorError(
                f"Missing signed APK for '{extension_id}': {apk_path}. "
                "Run scripts/build_and_sign.py first."
            )
        apk_size = apk_path.stat().st_size
        if apk_size <= 0 or apk_size > MAX_APK_BYTES:
            raise GeneratorError(
                f"{apk_path.name} is {apk_size} bytes; the app accepts 1..{MAX_APK_BYTES} bytes."
            )
        apk_url = f"{base_url}/apks/{filename}" if base_url else f"apks/{filename}"

        entry: dict[str, object] = {
            "id": extension_id,
            "name": module["name"],
            "pkg": module["package"],
            "version": version,
            "versionCode": int(module["versionCode"]),
            "factoryClass": module["factoryClass"],
            "apkUrl": apk_url,
            "sha256": sha256_hex(apk_path),
            "signerSha256": signer,
            "sizeBytes": apk_size,
            "minSdk": MIN_SDK,
            "extensionApi": EXTENSION_API_VERSION,
        }
        for optional_key, json_key in (
            ("homepage", "homepage"),
            ("baseUrl", "apiBaseUrl"),
            ("provider", "provider"),
            ("description", "description"),
        ):
            value = module.get(optional_key, "").strip()
            if value:
                entry[json_key] = value
        entries.append(entry)

    # Validate the exact invariants enforced by the app's repository parser.
    if not entries:
        raise GeneratorError("No extension entries were generated.")
    seen_packages: set[str] = set()
    for entry in entries:
        for key in ("id", "name", "pkg", "version", "factoryClass", "apkUrl"):
            if not str(entry.get(key, "")).strip():
                raise GeneratorError(f"Generated entry has an empty '{key}': {entry}")
        if not HEX64.match(str(entry["sha256"])) or not HEX64.match(
            str(entry["signerSha256"])
        ):
            raise GeneratorError(f"Generated SHA-256 digest is invalid: {entry['id']}")
        if int(entry["versionCode"]) <= 0:
            raise GeneratorError(f"versionCode must be positive: {entry['id']}")
        pkg = str(entry["pkg"])
        if pkg in seen_packages:
            raise GeneratorError(f"Duplicate package id in index: {pkg}")
        seen_packages.add(pkg)

    return {
        "schemaVersion": 1,
        "name": repository_name,
        "generatedAt": generated_at(),
        "extensionApiVersion": EXTENSION_API_VERSION,
        "repositoryUrl": base_url,
        "extensions": entries,
    }


def write_indexes(dist: Path, index: dict[str, object]) -> tuple[Path, Path]:
    pretty_path = dist / "index.json"
    minified_path = dist / "index.min.json"
    pretty = json.dumps(index, ensure_ascii=False, indent=2) + "\n"
    minified = json.dumps(index, ensure_ascii=False, separators=(",", ":")) + "\n"
    pretty_path.write_text(pretty, encoding="utf-8", newline="\n")
    minified_path.write_text(minified, encoding="utf-8", newline="\n")
    for output in (pretty_path, minified_path):
        size = output.stat().st_size
        if size > MAX_INDEX_BYTES:
            raise GeneratorError(
                f"{output.name} is {size} bytes; the app accepts at most {MAX_INDEX_BYTES} bytes."
            )
    return pretty_path, minified_path


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--dist",
        type=Path,
        default=DEFAULT_DIST,
        help=f"directory containing apks/ and signer-sha256.txt (default: {DEFAULT_DIST})",
    )
    parser.add_argument(
        "--base-url",
        default=None,
        help=(
            "Public HTTPS base URL of the static repository, without /index.json "
            f"(default: $EXTENSIONS_REPO_BASE_URL or {DEFAULT_BASE_URL}). "
            "Pass an empty string to emit relative apkUrl values."
        ),
    )
    parser.add_argument(
        "--name",
        default="Voyager Extension Repository",
        help="Human-readable repository name written to index.json.",
    )
    args = parser.parse_args(argv)

    try:
        dist = args.dist if args.dist.is_absolute() else (ROOT / args.dist)
        dist = dist.resolve()
        raw_base = (
            args.base_url
            if args.base_url is not None
            else os.environ.get("EXTENSIONS_REPO_BASE_URL", DEFAULT_BASE_URL)
        )
        base_url = normalize_base_url(raw_base)
        index = build_index(dist, base_url, args.name)
        pretty_path, minified_path = write_indexes(dist, index)
    except GeneratorError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1

    print(f"Wrote {pretty_path}")
    print(f"Wrote {minified_path}")
    for entry in index["extensions"]:
        print(
            f"  {entry['id']} {entry['version']} (code {entry['versionCode']}) "
            f"-> {entry['apkUrl']}"
        )
    print(f"Signer SHA-256: {index['extensions'][0]['signerSha256']}")
    if base_url:
        print(f"Repository URL for Extensions > Repositories: {base_url}")
    else:
        print("Repository URL: serve this dist/ directory over HTTPS (relative apkUrl values).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
