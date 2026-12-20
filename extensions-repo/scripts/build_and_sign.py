#!/usr/bin/env python3
"""Build, zipalign and sign the standalone Voyager extension APKs.

Signing credentials are read from environment variables or an ignored local
``keystore.properties`` file (environment wins):

    EXTENSION_KEYSTORE            / storeFile
    EXTENSION_KEYSTORE_PASSWORD   / storePassword
    EXTENSION_KEY_ALIAS           / keyAlias
    EXTENSION_KEY_PASSWORD        / keyPassword (optional; defaults to storePassword)

The keystore itself and its passwords must never be committed. Outputs:

    dist/apks/<id>-<version>.apk
    dist/signer-sha256.txt

Run ``python scripts/build_and_sign.py --print-signer`` to print the saved
64-character uppercase SHA-256 signer fingerprint without needing the
keystore. Only the Python standard library plus JDK/Android SDK tools are
required.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
APK_DIR = DIST / "apks"
SIGNER_FILE = DIST / "signer-sha256.txt"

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


class PipelineError(RuntimeError):
    """A user-facing build/signing failure."""


def log(message: str) -> None:
    print(message, flush=True)


def parse_properties(path: Path) -> dict[str, str]:
    """Read a simple UTF-8 key=value properties file without third-party deps."""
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
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        values[key] = value
    return values


def unescape_property_path(value: str) -> str:
    """Handle Java-properties style escaped separators in local paths."""
    return value.replace("\\\\", "\\").replace("\\:", ":")


def load_extensions() -> list[dict[str, str]]:
    modules: list[dict[str, str]] = []
    for prop_file in sorted((ROOT / "extensions").glob("*/extension.properties")):
        values = parse_properties(prop_file)
        for key in REQUIRED_FIELDS:
            if not values.get(key, "").strip():
                raise PipelineError(f"{prop_file} is missing required field '{key}'")
        values = {key: value.strip() for key, value in values.items()}
        if not SAFE_ID.match(values["id"]):
            raise PipelineError(f"Unsafe extension id in {prop_file}: {values['id']!r}")
        if not values["versionCode"].isdigit() or int(values["versionCode"]) <= 0:
            raise PipelineError(f"versionCode must be a positive integer in {prop_file}")
        values["_module"] = prop_file.parent.name
        modules.append(values)
    if not modules:
        raise PipelineError("No extensions/<module>/extension.properties files found.")
    return modules


def load_signing_config() -> dict[str, object]:
    props_file = ROOT / "keystore.properties"
    props = parse_properties(props_file) if props_file.is_file() else {}

    def lookup(env_name: str, prop_name: str, *, required: bool = True) -> str:
        env_value = os.environ.get(env_name, "")
        if env_value != "":
            return env_value
        prop_value = props.get(prop_name, "")
        if prop_value != "":
            return prop_value
        if required:
            raise PipelineError(
                f"Missing signing value. Set {env_name} or '{prop_name}' in "
                f"{props_file.name} (see keystore.properties.example)."
            )
        return ""

    raw_store = lookup("EXTENSION_KEYSTORE", "storeFile")
    store_file = Path(unescape_property_path(raw_store)).expanduser()
    if not store_file.is_absolute():
        store_file = ROOT / store_file
    if not store_file.is_file():
        raise PipelineError(f"Release keystore not found: {store_file}")

    store_password = lookup("EXTENSION_KEYSTORE_PASSWORD", "storePassword")
    key_alias = lookup("EXTENSION_KEY_ALIAS", "keyAlias")
    key_password = lookup(
        "EXTENSION_KEY_PASSWORD", "keyPassword", required=False
    ) or store_password

    return {
        "store_file": store_file,
        "store_password": store_password,
        "key_alias": key_alias,
        "key_password": key_password,
    }


def find_android_sdk() -> Path:
    candidates: list[Path] = []
    for variable in ("ANDROID_HOME", "ANDROID_SDK_ROOT"):
        value = os.environ.get(variable, "").strip()
        if value:
            candidates.append(Path(value))

    for prop_file in (ROOT / "local.properties", ROOT.parent / "android" / "local.properties"):
        if prop_file.is_file():
            props = parse_properties(prop_file)
            value = props.get("sdk.dir", "")
            if value:
                candidates.append(Path(unescape_property_path(value)))

    for candidate in candidates:
        if candidate.is_dir():
            return candidate.resolve()
    raise PipelineError(
        "Android SDK not found. Set ANDROID_HOME/ANDROID_SDK_ROOT or add "
        "sdk.dir to extensions-repo/local.properties."
    )


def _version_key(name: str) -> tuple[int, ...]:
    return tuple(int(part) for part in re.findall(r"\d+", name))


def find_build_tools(sdk: Path) -> tuple[Path, Path]:
    tools_root = sdk / "build-tools"
    if not tools_root.is_dir():
        raise PipelineError(f"Android build-tools directory not found: {tools_root}")
    windows = os.name == "nt"
    apksigner_name = "apksigner.bat" if windows else "apksigner"
    zipalign_name = "zipalign.exe" if windows else "zipalign"

    for directory in sorted(tools_root.iterdir(), key=lambda p: _version_key(p.name), reverse=True):
        if not directory.is_dir():
            continue
        apksigner = directory / apksigner_name
        zipalign = directory / zipalign_name
        if apksigner.is_file() and zipalign.is_file():
            return apksigner, zipalign
    raise PipelineError(
        f"No build-tools with {apksigner_name} and {zipalign_name} found under {tools_root}."
    )


def tool_command(tool: Path, args: list[str]) -> list[str]:
    if os.name == "nt" and tool.suffix.lower() in (".bat", ".cmd"):
        return ["cmd", "/c", str(tool), *args]
    return [str(tool), *args]


def run(
    command: list[str],
    *,
    env: dict[str, str] | None = None,
    cwd: Path | None = None,
) -> None:
    result = subprocess.run(command, env=env, cwd=cwd)
    if result.returncode != 0:
        raise PipelineError(
            f"Command failed with exit code {result.returncode}: {' '.join(command)}"
        )


def find_unsigned_apk(module: str) -> Path:
    output_dir = ROOT / "build" / module / "outputs" / "apk" / "release"
    if not output_dir.is_dir():
        raise PipelineError(f"Release output directory was not created: {output_dir}")
    preferred = sorted(output_dir.glob("*-release-unsigned.apk"))
    if preferred:
        return preferred[0]
    candidates = sorted(p for p in output_dir.glob("*.apk") if "signed" not in p.name.lower())
    if len(candidates) == 1:
        return candidates[0]
    raise PipelineError(
        f"Expected one unsigned release APK in {output_dir}; found: "
        f"{[p.name for p in output_dir.glob('*.apk')]}"
    )


def verify_apk_signer(apksigner: Path, apk: Path) -> str:
    result = subprocess.run(
        tool_command(apksigner, ["verify", "--verbose", "--print-certs", str(apk)]),
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip()
        raise PipelineError(f"apksigner could not verify {apk.name}:\n{detail}")
    match = re.search(
        r"Signer #1 certificate SHA-256 digest[^:]*:\s*([0-9a-fA-F]{64})",
        result.stdout,
    ) or re.search(
        r"SHA-256 digest[^:]*:\s*([0-9a-fA-F]{64})",
        result.stdout,
    )
    if not match:
        raise PipelineError(
            f"Could not read signer fingerprint from {apk.name}.\n{result.stdout.strip()}"
        )
    return match.group(1).upper()


def build_and_sign() -> None:
    extensions = load_extensions()
    signing = load_signing_config()
    sdk = find_android_sdk()
    apksigner, zipalign = find_build_tools(sdk)

    if DIST.exists():
        shutil.rmtree(DIST)
    APK_DIR.mkdir(parents=True, exist_ok=True)

    wrapper = ROOT / ("gradlew.bat" if os.name == "nt" else "gradlew")
    if not wrapper.is_file():
        raise PipelineError(f"Gradle wrapper not found: {wrapper}")
    tasks = [f":extensions:{item['_module']}:assembleRelease" for item in extensions]
    gradle_env = os.environ.copy()
    gradle_env["ANDROID_HOME"] = str(sdk)
    gradle_env["ANDROID_SDK_ROOT"] = str(sdk)
    if os.name == "nt":
        gradle_command = ["cmd", "/c", str(wrapper), *tasks, "--no-daemon", "--console=plain"]
    else:
        gradle_command = ["bash", str(wrapper), *tasks, "--no-daemon", "--console=plain"]

    log("[1/3] Building release APKs with Gradle")
    run(gradle_command, env=gradle_env, cwd=ROOT)

    log("[2/3] Aligning and signing APKs")
    fingerprints: dict[str, str] = {}
    sign_env = os.environ.copy()
    sign_env["VOYAGER_KS_PASS"] = str(signing["store_password"])
    sign_env["VOYAGER_KEY_PASS"] = str(signing["key_password"])

    with tempfile.TemporaryDirectory(prefix="voyager-ext-") as temporary:
        temp_dir = Path(temporary)
        for item in extensions:
            raw_apk = find_unsigned_apk(item["_module"])
            aligned_apk = temp_dir / f"{item['id']}-aligned.apk"
            signed_apk = APK_DIR / f"{item['id']}-{item['version']}.apk"

            run(tool_command(zipalign, ["-p", "-f", "4", str(raw_apk), str(aligned_apk)]))

            run(
                tool_command(
                    apksigner,
                    [
                        "sign",
                        "--ks",
                        str(signing["store_file"]),
                        "--ks-key-alias",
                        str(signing["key_alias"]),
                        "--ks-pass",
                        "env:VOYAGER_KS_PASS",
                        "--key-pass",
                        "env:VOYAGER_KEY_PASS",
                        "--v1-signing-enabled",
                        "true",
                        "--v2-signing-enabled",
                        "true",
                        "--v3-signing-enabled",
                        "true",
                        "--v4-signing-enabled",
                        "false",
                        "--out",
                        str(signed_apk),
                        str(aligned_apk),
                    ],
                ),
                env=sign_env,
            )

            fingerprint = verify_apk_signer(apksigner, signed_apk)
            fingerprints[item["id"]] = fingerprint
            log(
                f"  {signed_apk.relative_to(ROOT)}  "
                f"({signed_apk.stat().st_size:,} bytes)  signer={fingerprint}"
            )

    unique_fingerprints = set(fingerprints.values())
    if len(unique_fingerprints) != 1:
        raise PipelineError(
            "All extension APKs in one repository must use the same signing key; "
            f"got {sorted(unique_fingerprints)}"
        )
    fingerprint = unique_fingerprints.pop()
    if not HEX64.match(fingerprint):
        raise PipelineError("Signer fingerprint was not a valid SHA-256 digest.")

    SIGNER_FILE.write_text(fingerprint + "\n", encoding="utf-8")
    log("[3/3] Done")
    log(f"  Trusted APK signer SHA-256: {fingerprint}")
    log(f"  Saved to: {SIGNER_FILE}")
    log("Next: python scripts/generate_index.py")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--print-signer",
        action="store_true",
        help="Print the saved signer fingerprint from dist/signer-sha256.txt and exit.",
    )
    args = parser.parse_args(argv)

    try:
        if args.print_signer:
            if not SIGNER_FILE.is_file():
                raise PipelineError(
                    "No built APK signer fingerprint yet. Run build_and_sign.py first."
                )
            print(SIGNER_FILE.read_text(encoding="utf-8").strip())
            return 0
        build_and_sign()
        return 0
    except PipelineError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
