#!/usr/bin/env python3
"""Build the bundled, offline-first Tamil Nadu place dataset for untitled.

Sources
-------
1. GeoNames India dump  ->  https://download.geonames.org/export/dump/IN.zip
   Licensed CC BY 4.0. Rows are filtered to Tamil Nadu (admin1 code 25) and
   the P (populated place), S (spot) and L (area/landmark) feature classes.
2. Overpass API (OpenStreetMap) -> https://overpass-api.de/
   Licensed ODbL 1.0. Only essential, named categories are pulled:
   bus stations, railway stations, hospitals, colleges, universities,
   tourist attractions and places of worship.

Output
------
assets/data/tn_places.json - minified, self-describing array-of-arrays:

    {
      "meta": {"generated": "...", "count": 12345, "fields": [...],
               "categories": ["City", "Village", ...],
               "districts": ["", "Chennai", ...],
               "sources": ["geonames", "overpass"], ...},
      "places": [
        ["Chennai", 13.0827, 80.2707, 0, 1, 8653524,
         ["சென்னை", "Madras"], 0],
        ...
      ]
    }

Category, district and source are integer indexes into the `meta` tables;
that dictionary encoding cuts the file by roughly a third compared with
repeating those strings on every row. `lib/core/services/tn_places_store.dart`
resolves them (and still accepts plain strings for legacy fixtures).

Rows are sorted by importance (population, then source) so the biggest
places rank first, and de-duplicated when a normalized name matches within
150 m (Overpass beats GeoNames; a higher-population GeoNames row beats a
lower one).

Usage
-----
    python scripts/build_tn_places.py                  # full build
    python scripts/build_tn_places.py --skip-overpass  # GeoNames only
    python scripts/build_tn_places.py --skip-geonames  # Overpass only
    python scripts/build_tn_places.py --zip path/to/IN.zip --limit 500

Standard library only - no pip installs required.
"""

from __future__ import annotations

import argparse
import json
import math
import re
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path

# --------------------------------------------------------------------------
# Configuration
# --------------------------------------------------------------------------

GEONAMES_URL = "https://download.geonames.org/export/dump/IN.zip"

#: Maps GeoNames admin2 codes (IN.25.xx) to district names for subtitles.
ADMIN2_URL = "https://download.geonames.org/export/dump/admin2Codes.txt"

OVERPASS_ENDPOINTS = (
    "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
)

#: GeoNames admin1 code for Tamil Nadu (verified against Chennai's row).
TN_ADMIN1 = "25"

#: Tamil Nadu bounds as (west, south, east, north) - the same bbox the app
#: sends to Photon.
TN_BBOX = (76.23, 8.07, 80.35, 13.56)

#: The same box in Overpass order: (south, west, north, east).
TN_OVERPASS_BBOX = "(8.07,76.23,13.56,80.35)"

#: Two records with the same normalized name this close together are merged.
DEDUPE_METERS = 150.0

#: Spatial-hash cell size in degrees (~165 m of latitude).
CELL_DEG = 0.0015

SOURCE_RANK = {"overpass": 0, "geonames": 1}

#: Categories that carry no information; a specific one always wins.
GENERIC_CATEGORIES = {"Place", "Landmark", "Locality", "Village", "Town"}

FEATURE_CLASSES = {"P", "S", "L"}

#: GeoNames populated-place codes -> friendly category. PPL is population
#: dependent and handled separately.
PPL_CATEGORY = {
    "PPLC": "City",
    "PPLA": "City",
    "PPLA2": "City",
    "PPLA3": "Town",
    "PPLA4": "Town",
    "PPLA5": "Town",
    "PPLS": "Locality",
    "PPLL": "Locality",
}

#: GeoNames spot/area codes -> friendly category. Anything unknown falls back
#: to "Landmark" (spots) or "Park" (areas).
SPOT_CATEGORY = {
    "STN": "Railway Station",
    "RSTN": "Railway Station",
    "RY": "Railway Station",
    "HSP": "Hospital",
    "UNIV": "University",
    "SCH": "School",
    "COL": "College",
    "PRK": "Park",
    "GDN": "Park",
    "TMPL": "Place of Worship",
    "CH": "Place of Worship",
    "MUS": "Museum",
    "AMUS": "Attraction",
    "ZOO": "Attraction",
    "AIRS": "Airport",
    "AIRP": "Airport",
    "BLDG": "Landmark",
    "MT": "Landmark",
    "HLL": "Landmark",
    "LK": "Lake",
    "RSV": "Reservoir",
    "BCH": "Beach",
    "FLLS": "Waterfall",
    "DAM": "Dam",
    "FRM": "Landmark",
    "CMP": "Landmark",
    "FT": "Fort",
    "PAL": "Palace",
    "RUIN": "Landmark",
    "MNMT": "Landmark",
}

#: Overpass tag -> category label, evaluated in order.
OVERPASS_CATEGORY = (
    (("amenity", "bus_station"), "Bus Station"),
    (("railway", "station"), "Railway Station"),
    (("amenity", "hospital"), "Hospital"),
    (("amenity", "college"), "College"),
    (("amenity", "university"), "University"),
    (("tourism", "attraction"), "Attraction"),
    (("amenity", "place_of_worship"), "Place of Worship"),
)

#: Tags kept as alternate search names.
ALT_NAME_TAGS = ("name:ta", "alt_name", "official_name", "old_name", "name:en")

_TAMIL = re.compile(r"[\u0B80-\u0BFF]")
_LATIN = re.compile(r"^[A-Za-z0-9 .'()\-]+$")
_SPACES = re.compile(r"\s+")

USER_AGENT = (
    "untitled-dataset-builder/1.0 "
    "(https://github.com/Lucifer11144/Untitled; offline TN place index)"
)


# --------------------------------------------------------------------------
# Small helpers
# --------------------------------------------------------------------------


def log(message: str) -> None:
    print(message, flush=True)


def haversine_meters(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    radius = 6371000.0
    d_lat = math.radians(lat2 - lat1)
    d_lon = math.radians(lon2 - lon1)
    a = (
        math.sin(d_lat / 2) ** 2
        + math.cos(math.radians(lat1))
        * math.cos(math.radians(lat2))
        * math.sin(d_lon / 2) ** 2
    )
    return radius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def normalize_name(name: str) -> str:
    """Lowercase, accent-fold and strip punctuation for dedupe keys."""
    folded = unicodedata.normalize("NFKC", name).lower()
    cleaned = "".join(
        ch if (ch.isalnum() or ch.isspace()) else " " for ch in folded
    )
    return _SPACES.sub(" ", cleaned).strip()


def clean_text(value: str) -> str:
    return _SPACES.sub(" ", value.replace("\t", " ")).strip()


def keep_alt_name(candidate: str, canonical: str) -> str | None:
    """Keep Tamil and Latin-script aliases, drop the rest (and the canonical)."""
    name = clean_text(candidate)
    if not name or name.casefold() == canonical.casefold():
        return None
    if len(name) > 60:
        return None
    if _TAMIL.search(name) or _LATIN.match(name):
        return name
    return None


def in_bbox(lat: float, lon: float) -> bool:
    west, south, east, north = TN_BBOX
    return west <= lon <= east and south <= lat <= north


def human_size(num_bytes: int) -> str:
    if num_bytes >= 1024 * 1024:
        return f"{num_bytes / (1024 * 1024):.2f} MB"
    return f"{num_bytes / 1024:.1f} KB"


def make_record(
    *,
    name: str,
    lat: float,
    lon: float,
    category: str,
    district: str,
    population: int,
    alt_names: list[str],
    source: str,
) -> dict:
    canonical = clean_text(name)
    candidates: list[str] = []
    seen = {canonical.casefold()}
    for alt in alt_names:
        kept = keep_alt_name(alt, canonical)
        if kept is not None and kept.casefold() not in seen:
            seen.add(kept.casefold())
            candidates.append(kept)
    # Tamil aliases first, then shortest Latin aliases: GeoNames lists dozens
    # of obscure transliterations alphabetically, so shortest-first is a good
    # proxy for the common name ("Madras", "Trichy") while the cap keeps the
    # file compact.
    candidates.sort(key=lambda s: (0 if _TAMIL.search(s) else 1, len(s)))
    alts = candidates[:6]
    return {
        "name": canonical,
        "lat": round(lat, 5),
        "lon": round(lon, 5),
        "category": category,
        "district": clean_text(district),
        "population": int(population or 0),
        "alt_names": alts,
        "source": source,
    }


# --------------------------------------------------------------------------
# GeoNames
# --------------------------------------------------------------------------


def download(url: str, destination: Path, min_bytes: int = 1_000_000) -> Path:
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists() and destination.stat().st_size > min_bytes:
        log(f"  cached  {destination}  ({human_size(destination.stat().st_size)})")
        return destination

    log(f"  GET     {url}")
    request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(request, timeout=120) as response:
        total = int(response.headers.get("Content-Length") or 0)
        written = 0
        next_mark = 5 * 1024 * 1024
        with destination.open("wb") as handle:
            while True:
                chunk = response.read(256 * 1024)
                if not chunk:
                    break
                handle.write(chunk)
                written += len(chunk)
                if written >= next_mark:
                    pct = f" ({written * 100 // total}%)" if total else ""
                    log(f"    {human_size(written)}{pct}")
                    next_mark += 5 * 1024 * 1024
    log(f"  saved   {destination}  ({human_size(destination.stat().st_size)})")
    return destination


def load_admin2(path: Path) -> dict[str, str]:
    """Read admin2Codes.txt into {'IN.25.01': 'Chennai', ...}."""
    mapping: dict[str, str] = {}
    if not path.exists():
        return mapping
    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            columns = line.rstrip("\n").split("\t")
            if len(columns) >= 2 and columns[0].startswith("IN.25."):
                mapping[columns[0]] = columns[1]
    return mapping


def category_for_feature(feature_class: str, feature_code: str, population: int) -> str:
    if feature_class == "P":
        mapped = PPL_CATEGORY.get(feature_code)
        if mapped:
            return mapped
        if population >= 100_000:
            return "City"
        if population >= 10_000:
            return "Town"
        return "Village"
    if feature_class == "L":
        return SPOT_CATEGORY.get(feature_code, "Park")
    return SPOT_CATEGORY.get(feature_code, "Landmark")


def build_geonames(
    zip_path: Path,
    admin1: str,
    admin2: dict[str, str],
    limit: int | None,
) -> list[dict]:
    records: list[dict] = []
    seen_admin1: dict[str, int] = {}
    skipped_bbox = 0
    started = time.time()

    with zipfile.ZipFile(zip_path) as archive:
        member = next(
            (n for n in archive.namelist() if n.upper().endswith("IN.TXT")),
            None,
        )
        if member is None:
            raise SystemExit(f"{zip_path} does not contain IN.txt")

        with archive.open(member) as raw:
            for line in raw:
                try:
                    text = line.decode("utf-8")
                except UnicodeDecodeError:
                    continue
                columns = text.rstrip("\n").split("\t")
                if len(columns) < 19:
                    continue
                admin1_code = columns[10]
                if admin1_code:
                    seen_admin1[admin1_code] = seen_admin1.get(admin1_code, 0) + 1
                if admin1_code != admin1:
                    continue
                feature_class = columns[6]
                if feature_class not in FEATURE_CLASSES:
                    continue
                feature_code = columns[7]
                if feature_code == "PPLX":  # city sub-sections: noise
                    continue
                try:
                    lat = float(columns[4])
                    lon = float(columns[5])
                    population = int(columns[14] or 0)
                except ValueError:
                    continue
                if not in_bbox(lat, lon):
                    skipped_bbox += 1
                    continue

                name = columns[1]
                if not name or name == "-":
                    continue
                alt_names = columns[3].split(",") if columns[3] else []
                district = admin2.get(
                    f"IN.{admin1_code}.{columns[11]}", ""
                ) if columns[11] not in ("", "-") else ""
                record = make_record(
                    name=name,
                    lat=lat,
                    lon=lon,
                    category=category_for_feature(feature_class, feature_code, population),
                    district=district,
                    population=population,
                    alt_names=alt_names,
                    source="geonames",
                )
                records.append(record)
                if limit and len(records) >= limit:
                    break

    elapsed = time.time() - started
    log(f"  kept    {len(records):,} rows in {elapsed:.1f}s")
    if skipped_bbox:
        log(f"  dropped {skipped_bbox:,} rows outside the Tamil Nadu bbox")
    top_admin1 = sorted(seen_admin1.items(), key=lambda kv: -kv[1])[:5]
    log(f"  admin1 codes seen (top 5): {top_admin1}")
    return records


# --------------------------------------------------------------------------
# Overpass
# --------------------------------------------------------------------------


def build_overpass_query(
    tag: tuple[str, str] | None = None,
    use_bbox: bool = True,
) -> str:
    """Builds a bbox-scoped query (default) or an area-scoped fallback.

    Bbox filtering is far cheaper for Overpass than resolving the whole
    Tamil Nadu boundary, and the Python side re-checks every row against
    TN_BBOX anyway, so the small spill into neighbouring states is harmless.
    """
    clauses = []
    for key, value in [tag] if tag else [t for t, _ in OVERPASS_CATEGORY]:
        if use_bbox:
            clause = f'nwr{TN_OVERPASS_BBOX}["{key}"="{value}"]'
        else:
            clause = f'nwr(area.tn)["{key}"="{value}"]'
        if key == "amenity" and value == "place_of_worship":
            clause += '["name"]'
        clauses.append(f"  {clause};")
    body = "\n".join(clauses)
    area = ""
    if not use_bbox:
        area = 'area["name"="Tamil Nadu"]["admin_level"="4"]->.tn;\n'
    return (
        "[out:json][timeout:180];\n"
        + area
        + "(\n"
        + body
        + "\n);\n"
        "out center tags;\n"
    )


def fetch_overpass(query: str) -> dict | None:
    payload = ("data=" + urllib.parse.quote(query)).encode("utf-8")
    for endpoint in OVERPASS_ENDPOINTS:
        log(f"  POST    {endpoint}")
        request = urllib.request.Request(
            endpoint,
            data=payload,
            headers={
                "Content-Type": "application/x-www-form-urlencoded",
                "Accept": "application/json",
                "User-Agent": USER_AGENT,
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=240) as response:
                body = response.read()
            if not body:
                log("    empty response, trying next mirror")
                continue
            if body.lstrip()[:1] not in (b"{", b"["):
                log("    non-JSON response (HTML error page?), trying next mirror")
                continue
            return json.loads(body)
        except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, OSError) as exc:
            log(f"    failed: {exc}")
            continue
    return None


def overpass_category(tags: dict[str, str]) -> str | None:
    for (key, value), label in OVERPASS_CATEGORY:
        if tags.get(key) == value:
            return label
    return None


def fetch_overpass_cached(
    tag: tuple[str, str], cache_dir: Path, refresh: bool = False
) -> dict | None:
    """Caches raw Overpass payloads so re-runs only retry failed categories."""
    cache_dir.mkdir(parents=True, exist_ok=True)
    slug = f"{tag[0]}_{tag[1]}".replace(":", "_")
    path = cache_dir / f"overpass_{slug}.json"
    if path.exists() and not refresh:
        try:
            cached = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(cached, dict) and cached.get("elements"):
                log(f"  cached  {path.name} ({len(cached['elements']):,} elements)")
                return cached
        except (OSError, json.JSONDecodeError):
            pass
    payload = fetch_overpass(build_overpass_query(tag))
    if payload is not None:
        path.write_text(json.dumps(payload), encoding="utf-8")
    return payload


def parse_overpass(payload: dict, limit: int | None) -> list[dict]:
    elements = payload.get("elements") or []
    records: list[dict] = []
    for element in elements:
        tags = element.get("tags") or {}
        name = (
            tags.get("name")
            or tags.get("name:en")
            or tags.get("brand")
            or ""
        ).strip()
        if not name:
            continue
        category = overpass_category(tags)
        if category is None:
            continue
        lat = element.get("lat")
        lon = element.get("lon")
        if lat is None or lon is None:
            center = element.get("center") or {}
            lat = center.get("lat")
            lon = center.get("lon")
        if lat is None or lon is None:
            continue
        lat = float(lat)
        lon = float(lon)
        if not in_bbox(lat, lon):
            continue

        district = (
            tags.get("addr:district")
            or tags.get("is_in:district")
            or tags.get("addr:city")
            or tags.get("is_in:city")
            or ""
        )
        alt_names = [tags.get(tag, "") for tag in ALT_NAME_TAGS]
        records.append(
            make_record(
                name=name,
                lat=lat,
                lon=lon,
                category=category,
                district=district,
                population=0,
                alt_names=[a for a in alt_names if a],
                source="overpass",
            )
        )
        if limit and len(records) >= limit:
            break
    log(f"  kept    {len(records):,} rows")
    return records


# --------------------------------------------------------------------------
# Dedupe + output
# --------------------------------------------------------------------------


def merge_into(keep: dict, extra: dict) -> None:
    if SOURCE_RANK[extra["source"]] < SOURCE_RANK[keep["source"]]:
        keep["source"] = extra["source"]
    keep["population"] = max(keep["population"], extra["population"])
    if (
        keep["category"] in GENERIC_CATEGORIES
        and extra["category"] not in GENERIC_CATEGORIES
    ):
        keep["category"] = extra["category"]
    if not keep["district"] and extra["district"]:
        keep["district"] = extra["district"]
    existing = {name.casefold() for name in keep["alt_names"]}
    for alt in extra["alt_names"]:
        if alt.casefold() not in existing and len(keep["alt_names"]) < 8:
            keep["alt_names"].append(alt)
            existing.add(alt.casefold())


def dedupe(records: list[dict]) -> list[dict]:
    ordered = sorted(
        records,
        key=lambda r: (-r["population"], SOURCE_RANK[r["source"]], r["name"]),
    )
    grid: dict[tuple[int, int], list[dict]] = {}
    kept: list[dict] = []
    merged = 0

    for record in ordered:
        key = normalize_name(record["name"])
        if not key:
            continue
        cell = (
            math.floor(record["lat"] / CELL_DEG),
            math.floor(record["lon"] / CELL_DEG),
        )
        duplicate: dict | None = None
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for other in grid.get((cell[0] + dx, cell[1] + dy), ()):
                    if other["_key"] != key:
                        continue
                    if (
                        haversine_meters(
                            other["lat"], other["lon"], record["lat"], record["lon"]
                        )
                        <= DEDUPE_METERS
                    ):
                        duplicate = other
                        break
                if duplicate:
                    break
            if duplicate:
                break

        if duplicate is not None:
            merge_into(duplicate, record)
            merged += 1
            continue

        record["_key"] = key
        grid.setdefault(cell, []).append(record)
        kept.append(record)

    log(f"  merged  {merged:,} duplicates within {DEDUPE_METERS:.0f} m")
    for record in kept:
        record.pop("_key", None)
    return kept


def write_output(records: list[dict], destination: Path, sources: dict[str, int]) -> int:
    # Dictionary-encode the repeated strings (category, district, source) into
    # integer indexes into tables in `meta`; on 78k rows that saves ~30%.
    categories = sorted({r["category"] for r in records})
    districts = [""] + sorted({r["district"] for r in records if r["district"]})
    source_names = ["geonames", "overpass"]
    category_index = {name: index for index, name in enumerate(categories)}
    district_index = {name: index for index, name in enumerate(districts)}
    source_index = {name: index for index, name in enumerate(source_names)}

    rows = [
        [
            r["name"],
            r["lat"],
            r["lon"],
            category_index[r["category"]],
            district_index.get(r["district"], 0),
            r["population"],
            r["alt_names"],
            source_index.get(r["source"], 0),
        ]
        for r in records
    ]
    payload = {
        "meta": {
            "generated": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
            "region": "Tamil Nadu, India",
            "bbox": list(TN_BBOX),
            "count": len(rows),
            "fields": [
                "name",
                "lat",
                "lon",
                "category",
                "district",
                "population",
                "altNames",
                "source",
            ],
            "categories": categories,
            "districts": districts,
            "sources": source_names,
            "sourceCounts": sources,
            "attribution": [
                "GeoNames (CC BY 4.0) - https://www.geonames.org/",
                "OpenStreetMap contributors (ODbL 1.0) - "
                "https://www.openstreetmap.org/copyright",
            ],
        },
        "places": rows,
    }
    destination.parent.mkdir(parents=True, exist_ok=True)
    encoded = json.dumps(
        payload, ensure_ascii=False, separators=(",", ":")
    ).encode("utf-8")
    destination.write_bytes(encoded)
    return len(encoded)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--zip",
        type=Path,
        default=Path(__file__).resolve().parent / ".cache" / "IN.zip",
        help="cached GeoNames IN.zip (downloaded when missing)",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(__file__).resolve().parent.parent
        / "assets"
        / "data"
        / "tn_places.json",
        help="output JSON path",
    )
    parser.add_argument("--admin1", default=TN_ADMIN1, help="GeoNames admin1 code")
    parser.add_argument("--skip-geonames", action="store_true")
    parser.add_argument("--skip-overpass", action="store_true")
    parser.add_argument(
        "--refresh-overpass",
        action="store_true",
        help="ignore cached Overpass payloads and re-download",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="debug: cap rows per source",
    )
    args = parser.parse_args(argv)

    started = time.time()
    records: list[dict] = []
    sources = {"geonames": 0, "overpass": 0}

    if not args.skip_geonames:
        log("[1/3] GeoNames")
        try:
            zip_path = download(GEONAMES_URL, args.zip)
            admin2_path = download(
                ADMIN2_URL, args.zip.parent / "admin2Codes.txt", min_bytes=10_000
            )
            geo = build_geonames(
                zip_path, args.admin1, load_admin2(admin2_path), args.limit
            )
        except (urllib.error.URLError, OSError, zipfile.BadZipFile) as exc:
            log(f"  WARNING GeoNames failed: {exc}")
            geo = []
        if not geo:
            log("  WARNING no GeoNames rows matched - check --admin1")
        sources["geonames"] = len(geo)
        records.extend(geo)
    else:
        log("[1/3] GeoNames skipped")

    if not args.skip_overpass:
        log("[2/3] Overpass")
        osm: list[dict] = []
        for index, (tag, label) in enumerate(OVERPASS_CATEGORY):
            log(f"  {label}")
            payload = fetch_overpass_cached(
                tag, args.zip.parent, refresh=args.refresh_overpass
            )
            if payload is None:
                log("    no data from any mirror - skipping category")
                continue
            osm.extend(parse_overpass(payload, args.limit))
            if index < len(OVERPASS_CATEGORY) - 1:
                time.sleep(1)  # be polite to the public instance
        if not osm:
            log("  WARNING no Overpass rows; continuing without them")
        sources["overpass"] = len(osm)
        records.extend(osm)
    else:
        log("[2/3] Overpass skipped")

    if not records:
        log("ERROR nothing collected - refusing to write an empty dataset")
        return 1

    log("[3/3] Dedupe + write")
    merged = dedupe(records)
    size = write_output(merged, args.out, sources)

    log("")
    log(f"  total   {len(merged):,} places")
    log(f"  file    {args.out}  ({human_size(size)})")
    log(f"  time    {time.time() - started:.1f}s")
    log("")
    log("  top 10 by population:")
    for row in sorted(merged, key=lambda r: -r["population"])[:10]:
        log(
            f"    {row['population']:>9,}  {row['name']} "
            f"({row['category']}, {row['district'] or '-'})"
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
