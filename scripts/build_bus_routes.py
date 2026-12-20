#!/usr/bin/env python3
"""Build the bundled, offline-first bus schedule dataset for untitled.

Source
------
Kaggle: rohitgds/pan-india-bus-routes-35k-schedules-1000-cities (CC BY 4.0)
File: Pan-India_Bus_Routes.csv  (35,667 rows; 1056 From / 1027 To cities;
10,344 routes; 940 operators)
Columns: From, To, Operator, Distance, Duration, Bus Type, Departure, Arrival

This is intercity schedule data (city → city). It is NOT stop-level / GTFS:
no stop coordinates, no live GPS, no per-stop timings. The UI labels it as
schedule data so expectations stay honest.

Output
------
assets/extensions/reclaim-buses/legacy/bus_routes_in.json - dictionary-encoded array-of-arrays:

    {
      "meta": {"generated": "...", "count": 35667, "fields": [...],
               "cities": ["Chennai", "Coimbatore", ...],
               "operators": ["TNSTC", "KSRTC", ...],
               "busTypes": ["AC", "Sleeper", "Non-AC", ...],
               "attribution": ["... (CC BY 4.0)", ...]},
      "rows": [
        [0, 12, 3, 420.5, 480, 0, 390, 750],
        # fromIdx, toIdx, operatorIdx, distanceKm, durationMin,
        # typeIdx, depMin, arrMin
        ...
      ]
    }

Category, city, operator and bus-type strings are dictionary-encoded into
integer indexes into the `meta` tables (cuts the file by ~60% vs repeating
strings on every row). `lib/extensions/reclaim-buses/legacy/bus_schedule_store.dart` resolves
them.

Usage
-----
    # From a local CSV download (recommended - no Kaggle login needed):
    python scripts/build_bus_routes.py --csv /path/to/Pan-India_Bus_Routes.csv

    # Via kagglehub (requires a Kaggle API token):
    python scripts/build_bus_routes.py --kaggle

    # Debug: cap rows
    python scripts/build_bus_routes.py --csv ... --limit 500

Standard library only when --csv is used; --kaggle needs `kagglehub`.
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import sys
import time
import unicodedata
from datetime import datetime, timezone
from pathlib import Path

# --------------------------------------------------------------------------
# Configuration
# --------------------------------------------------------------------------

KAGGLE_DATASET = "rohitgds/pan-india-bus-routes-35k-schedules-1000-cities"
KAGGLE_FILE = "Pan-India_Bus_Routes.csv"

#: Columns expected in the CSV (exact names from the Kaggle dataset).
EXPECTED_COLUMNS = [
    "From", "To", "Operator", "Distance", "Duration", "Bus Type",
    "Departure", "Arrival",
]

#: Tamil Nadu cities used for "TN-first" ranking in the UI.
TN_CITIES = {
    "chennai", "coimbatore", "madurai", "tiruchirappalli", "salem",
    "tirunelveli", "erode", "vellore", "thoothukudi", "dindigul",
    "thanjavur", "karur", "nagercoil", "hosur", "krishnagiri",
    "tiruvannamalai", "villupuram", "cuddalore", "ramanathapuram",
    "sivaganga", "namakkal", "dharmapuri", "tiruppur", "kanchipuram",
    "tiruvallur", "tambaram", "avadi",
}

#: Known city name aliases -> canonical key (for matching "Madras" → Chennai).
CITY_ALIASES = {
    "bangalore": "bengaluru",
    "bengaluru": "bengaluru",
    "madras": "chennai",
    "chennai": "chennai",
    "trichy": "tiruchirappalli",
    "tiruchirapalli": "tiruchirappalli",
    "tiruchirappalli": "tiruchirappalli",
    "cochin": "kochi",
    "kochi": "kochi",
    "trivandrum": "thiruvananthapuram",
    "thiruvananthapuram": "thiruvananthapuram",
    "baroda": "vadodara",
    "vadodara": "vadodara",
    "bombay": "mumbai",
    "mumbai": "mumbai",
    "calcutta": "kolkata",
    "kolkata": "kolkata",
    "hyderabad": "hyderabad",
    "pune": "pune",
    "ahmedabad": "ahmedabad",
    "delhi": "delhi",
}

_WS = re.compile(r"\s+")
_NONALNUM = re.compile(r"[^a-z0-9\s]")

USER_AGENT = (
    "untitled-dataset-builder/1.0 "
    "(offline India bus schedule index; CC BY 4.0 source)"
)


# --------------------------------------------------------------------------
# Small helpers
# --------------------------------------------------------------------------

def log(message: str) -> None:
    print(message, flush=True)


def city_key(name: str) -> str:
    """Normalize a city name to a matchable key (lowercase, alias applied)."""
    folded = unicodedata.normalize("NFKC", name).lower()
    cleaned = _NONALNUM.sub(" ", folded)
    key = _WS.sub(" ", cleaned).strip()
    return CITY_ALIASES.get(key, key)


def parse_hhmm(value: str) -> int:
    """`HH:MM` -> minutes since midnight, or -1 when unparseable."""
    if not value:
        return -1
    text = value.strip()
    match = re.fullmatch(r"(\d{1,2}):(\d{2})", text)
    if not match:
        return -1
    h = int(match.group(1))
    m = int(match.group(2))
    if h > 23 or m > 59:
        return -1
    return h * 60 + m


def hhmm(minutes_since_midnight: int) -> str:
    """Minutes since midnight -> `HH:MM`, or `--:--` when unparseable."""
    if minutes_since_midnight < 0 or minutes_since_midnight >= 24 * 60:
        return "--:--"
    h = minutes_since_midnight // 60
    m = minutes_since_midnight % 60
    return f"{h:02d}:{m:02d}"


def parse_duration_minutes(value: str) -> int:
    """Free-form duration (\"5h 30m\", \"330 min\", \"5.5\") -> minutes."""
    if not value:
        return 0
    text = value.strip().lower()
    total = 0.0
    has_unit = False
    hours = re.search(r"(\d+(?:\.\d+)?)\s*h(?:r(?:s)?)?", text)
    if hours:
        total += float(hours.group(1)) * 60
        has_unit = True
    minutes = re.search(r"(\d+(?:\.\d+)?)\s*m(?:in(?:s)?)?", text)
    if minutes:
        total += float(minutes.group(1))
        has_unit = True
    if not has_unit:
        digits = re.sub(r"[^0-9.]", "", text)
        total = float(digits) if digits else 0.0
    return int(round(total))


def parse_distance_km(value: str) -> float:
    """Free-form distance (\"120 km\", \"120\") -> kilometres."""
    if not value:
        return 0.0
    match = re.search(r"([0-9]+(?:[.,][0-9]+)?)", value.strip())
    if not match:
        return 0.0
    try:
        return float(match.group(1).replace(",", "."))
    except ValueError:
        return 0.0


def human_size(num_bytes: int) -> str:
    if num_bytes >= 1024 * 1024:
        return f"{num_bytes / (1024 * 1024):.2f} MB"
    return f"{num_bytes / 1024:.1f} KB"


# --------------------------------------------------------------------------
# Loading
# --------------------------------------------------------------------------

def load_from_csv(csv_path: Path, limit: int | None) -> list[dict]:
    """Read the Kaggle CSV into normalized schedule records."""
    records: list[dict] = []
    started = time.time()
    with csv_path.open("r", encoding="utf-8", errors="replace", newline="") as fh:
        reader = csv.DictReader(fh)
        missing = [c for c in EXPECTED_COLUMNS if c not in (reader.fieldnames or [])]
        if missing:
            raise SystemExit(
                f"CSV missing expected columns: {missing}; found {reader.fieldnames}"
            )
        for row in reader:
            origin = (row.get("From") or "").strip()
            destination = (row.get("To") or "").strip()
            if not origin or not destination:
                continue
            records.append({
                "from": origin,
                "to": destination,
                "operator": (row.get("Operator") or "").strip(),
                "distanceKm": parse_distance_km(row.get("Distance") or ""),
                "durationMin": parse_duration_minutes(row.get("Duration") or ""),
                "busType": (row.get("Bus Type") or "").strip(),
                "departureMin": parse_hhmm(row.get("Departure") or ""),
                "arrivalMin": parse_hhmm(row.get("Arrival") or ""),
            })
            if limit and len(records) >= limit:
                break
    elapsed = time.time() - started
    log(f"  kept    {len(records):,} rows in {elapsed:.1f}s")
    return records


def load_via_kagglehub(limit: int | None) -> list[dict]:
    """Download the dataset via kagglehub and load the CSV."""
    try:
        import kagglehub  # type: ignore
    except ImportError as exc:
        raise SystemExit(
            "kagglehub is not installed. Install it with `pip install kagglehub`, "
            "or pass --csv /path/to/Pan-India_Bus_Routes.csv instead."
        ) from exc
    log(f"  kagglehub.dataset_download({KAGGLE_DATASET!r})")
    try:
        folder = kagglehub.dataset_download(KAGGLE_DATASET)
    except Exception as exc:  # network / auth / rate-limit
        raise SystemExit(f"kagglehub download failed: {exc}") from exc
    folder_path = Path(folder)
    csv_path = next(
        (p for p in folder_path.rglob("*") if p.name == KAGGLE_FILE), None
    )
    if csv_path is None:
        raise SystemExit(
            f"{KAGGLE_FILE} not found inside {folder}; "
            f"contents: {[p.name for p in folder_path.iterdir()]}"
        )
    log(f"  found   {csv_path}  ({human_size(csv_path.stat().st_size)})")
    return load_from_csv(csv_path, limit)


# --------------------------------------------------------------------------
# Output
# --------------------------------------------------------------------------

def write_output(
    records: list[dict],
    destination: Path,
) -> int:
    """Dictionary-encode cities/operators/busTypes and write minified JSON."""
    cities = sorted({r["from"] for r in records} | {r["to"] for r in records})
    operators = sorted({r["operator"] for r in records if r["operator"]})
    bus_types = sorted({r["busType"] for r in records if r["busType"]})

    city_index = {name: i for i, name in enumerate(cities)}
    operator_index = {name: i for i, name in enumerate(operators)}
    type_index = {name: i for i, name in enumerate(bus_types)}

    rows = [
        [
            city_index[r["from"]],
            city_index[r["to"]],
            operator_index.get(r["operator"], 0),
            round(r["distanceKm"], 3),
            r["durationMin"],
            type_index.get(r["busType"], 0),
            r["departureMin"],
            r["arrivalMin"],
        ]
        for r in records
    ]

    payload = {
        "meta": {
            "generated": datetime.now(timezone.utc).strftime(
                "%Y-%m-%dT%H:%M:%SZ"
            ),
            "source": KAGGLE_DATASET,
            "sourceFile": KAGGLE_FILE,
            "count": len(rows),
            "fields": [
                "fromIdx", "toIdx", "operatorIdx", "distanceKm", "durationMin",
                "typeIdx", "depMin", "arrMin",
            ],
            "cities": cities,
            "operators": operators,
            "busTypes": bus_types,
            "tnCities": sorted(TN_CITIES),
            "attribution": [
                "rohitgds/pan-india-bus-routes-35k-schedules-1000-cities "
                "(CC BY 4.0) - Kaggle",
            ],
            "note": (
                "Intercity schedule data (city → city). Not stop-level GTFS: "
                "no stop coordinates, no live GPS, no per-stop timings."
            ),
        },
        "rows": rows,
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
        "--csv",
        type=Path,
        default=None,
        help="local path to Pan-India_Bus_Routes.csv (no Kaggle login needed)",
    )
    parser.add_argument(
        "--kaggle",
        action="store_true",
        help="download via kagglehub (requires a Kaggle API token)",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(__file__).resolve().parent.parent
        / "assets" / "extensions" / "reclaim-buses" / "legacy" / "bus_routes_in.json",
        help="output JSON path",
    )
    parser.add_argument(
        "--limit",
        type=int,
        default=None,
        help="debug: cap rows processed",
    )
    args = parser.parse_args(argv)

    if not args.csv and not args.kaggle:
        parser.error("specify --csv <path> or --kaggle")

    started = time.time()
    if args.csv:
        if not args.csv.exists():
            raise SystemExit(f"CSV not found: {args.csv}")
        log("[1/2] Reading local CSV")
        records = load_from_csv(args.csv, args.limit)
    else:
        log("[1/2] Downloading via kagglehub")
        records = load_via_kagglehub(args.limit)

    if not records:
        log("ERROR nothing collected - refusing to write an empty dataset")
        return 1

    log("[2/2] Dictionary-encode + write")
    size = write_output(records, args.out)

    log("")
    log(f"  total   {len(records):,} schedules")
    log(f"  file    {args.out}  ({human_size(size)})")
    log(f"  time    {time.time() - started:.1f}s")
    log("")
    log("  top 10 destination cities by schedule count:")
    from collections import Counter
    to_counts = Counter(r["to"] for r in records)
    for city, count in to_counts.most_common(10):
        log(f"    {count:>6,}  {city}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
