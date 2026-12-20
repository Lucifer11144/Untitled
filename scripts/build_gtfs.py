#!/usr/bin/env python3
"""Build a sample GTFS dataset for the Voyager app.

Produces assets/data/gtfs_chennai.json - a minimal GTFS feed for Chennai
city transit (MTC buses). This is sample/demonstration data; in production
you'd load a real GTFS feed from the local transit agency.

The output is a single JSON file with agencies, routes, stops, trips,
stop_times, shapes, and calendar - enough for the TransitService to render
route shapes, find nearby stops, and announce next departures.

Usage:
    python scripts/build_gtfs.py
"""

from __future__ import annotations

import json
from datetime import datetime, timezone
from pathlib import Path


def main() -> int:
    started = datetime.now(tz=timezone.utc)

    data = {
        "agency": [
            {
                "agency_id": "MTC",
                "agency_name": "Metropolitan Transport Corporation",
                "agency_url": "https://mtc Chennai",
                "agency_timezone": "Asia/Kolkata",
                "agency_lang": "en",
                "agency_phone": "044-25202000",
            }
        ],
        "routes": [
            {
                "route_id": "mtc_21c",
                "agency_id": "MTC",
                "route_short_name": "21C",
                "route_long_name": "T. Nagar to Tambaram",
                "route_type": 3,
                "route_color": "00E5FF",
                "route_text_color": "FFFFFF",
            },
            {
                "route_id": "mtc_41",
                "agency_id": "MTC",
                "route_short_name": "41",
                "route_long_name": "Chennai Central to Guindy",
                "route_type": 3,
                "route_color": "FF6B00",
                "route_text_color": "FFFFFF",
            },
            {
                "route_id": "mtc_54b",
                "agency_id": "MTC",
                "route_short_name": "54B",
                "route_long_name": "Tambaram to Broadway",
                "route_type": 3,
                "route_color": "4CAF50",
                "route_text_color": "FFFFFF",
            },
            {
                "route_id": "mtc_101",
                "agency_id": "MTC",
                "route_short_name": "101",
                "route_long_name": "Chennai Central to Avadi",
                "route_type": 3,
                "route_color": "9C27B0",
                "route_text_color": "FFFFFF",
            },
        ],
        "stops": [
            {"stop_id": "stop_tnagar", "stop_name": "T. Nagar", "stop_lat": 13.0407, "stop_lon": 80.2336, "location_type": 0},
            {"stop_id": "stop_tambaram", "stop_name": "Tambaram", "stop_lat": 12.9196, "stop_lon": 80.1165, "location_type": 0},
            {"stop_id": "stop_chennai_central", "stop_name": "Chennai Central", "stop_lat": 13.0782, "stop_lon": 80.2785, "location_type": 1},
            {"stop_id": "stop_guindy", "stop_name": "Guindy", "stop_lat": 13.0067, "stop_lon": 80.2206, "location_type": 0},
            {"stop_id": "stop_broadway", "stop_name": "Broadway", "stop_lat": 13.0939, "stop_lon": 80.2876, "location_type": 0},
            {"stop_id": "stop_avadi", "stop_name": "Avadi", "stop_lat": 13.1096, "stop_lon": 80.1028, "location_type": 0},
            {"stop_id": "stop_saidapet", "stop_name": "Saidapet", "stop_lat": 13.0215, "stop_lon": 80.2316, "location_type": 0},
            {"stop_id": "stop_egmore", "stop_name": "Egmore", "stop_lat": 13.0736, "stop_lon": 80.2650, "location_type": 0},
        ],
        "trips": [
            {"route_id": "mtc_21c", "trip_id": "trip_21c_01", "trip_headsign": "Tambaram", "direction_id": 0, "service_id": "weekday", "shape_id": "shape_21c"},
            {"route_id": "mtc_21c", "trip_id": "trip_21c_02", "trip_headsign": "T. Nagar", "direction_id": 1, "service_id": "weekday", "shape_id": "shape_21c"},
            {"route_id": "mtc_41", "trip_id": "trip_41_01", "trip_headsign": "Guindy", "direction_id": 0, "service_id": "weekday", "shape_id": "shape_41"},
            {"route_id": "mtc_41", "trip_id": "trip_41_02", "trip_headsign": "Chennai Central", "direction_id": 1, "service_id": "weekday", "shape_id": "shape_41"},
            {"route_id": "mtc_54b", "trip_id": "trip_54b_01", "trip_headsign": "Broadway", "direction_id": 0, "service_id": "weekday", "shape_id": "shape_54b"},
            {"route_id": "mtc_101", "trip_id": "trip_101_01", "trip_headsign": "Avadi", "direction_id": 0, "service_id": "weekday", "shape_id": "shape_101"},
        ],
        "stop_times": [
            {"trip_id": "trip_21c_01", "stop_id": "stop_tnagar", "stop_sequence": 1, "arrival_time": "06:30:00", "departure_time": "06:30:00"},
            {"trip_id": "trip_21c_01", "stop_id": "stop_saidapet", "stop_sequence": 2, "arrival_time": "06:45:00", "departure_time": "06:46:00"},
            {"trip_id": "trip_21c_01", "stop_id": "stop_tambaram", "stop_sequence": 3, "arrival_time": "07:15:00", "departure_time": "07:15:00"},
            {"trip_id": "trip_21c_02", "stop_id": "stop_tambaram", "stop_sequence": 1, "arrival_time": "07:30:00", "departure_time": "07:30:00"},
            {"trip_id": "trip_21c_02", "stop_id": "stop_saidapet", "stop_sequence": 2, "arrival_time": "08:00:00", "departure_time": "08:01:00"},
            {"trip_id": "trip_21c_02", "stop_id": "stop_tnagar", "stop_sequence": 3, "arrival_time": "08:15:00", "departure_time": "08:15:00"},
            {"trip_id": "trip_41_01", "stop_id": "stop_chennai_central", "stop_sequence": 1, "arrival_time": "07:00:00", "departure_time": "07:00:00"},
            {"trip_id": "trip_41_01", "stop_id": "stop_egmore", "stop_sequence": 2, "arrival_time": "07:10:00", "departure_time": "07:11:00"},
            {"trip_id": "trip_41_01", "stop_id": "stop_guindy", "stop_sequence": 3, "arrival_time": "07:25:00", "departure_time": "07:25:00"},
            {"trip_id": "trip_41_02", "stop_id": "stop_guindy", "stop_sequence": 1, "arrival_time": "07:45:00", "departure_time": "07:45:00"},
            {"trip_id": "trip_41_02", "stop_id": "stop_egmore", "stop_sequence": 2, "arrival_time": "08:00:00", "departure_time": "08:01:00"},
            {"trip_id": "trip_41_02", "stop_id": "stop_chennai_central", "stop_sequence": 3, "arrival_time": "08:10:00", "departure_time": "08:10:00"},
            {"trip_id": "trip_54b_01", "stop_id": "stop_tambaram", "stop_sequence": 1, "arrival_time": "08:00:00", "departure_time": "08:00:00"},
            {"trip_id": "trip_54b_01", "stop_id": "stop_broadway", "stop_sequence": 2, "arrival_time": "08:45:00", "departure_time": "08:45:00"},
            {"trip_id": "trip_101_01", "stop_id": "stop_chennai_central", "stop_sequence": 1, "arrival_time": "07:30:00", "departure_time": "07:30:00"},
            {"trip_id": "trip_101_01", "stop_id": "stop_avadi", "stop_sequence": 2, "arrival_time": "08:15:00", "departure_time": "08:15:00"},
        ],
        "shapes": [
            {"shape_id": "shape_21c", "shape_pt_lat": 13.0407, "shape_pt_lon": 80.2336, "shape_pt_sequence": 0, "shape_dist_traveled": 0.0},
            {"shape_id": "shape_21c", "shape_pt_lat": 13.0215, "shape_pt_lon": 80.2316, "shape_pt_sequence": 1, "shape_dist_traveled": 2150.0},
            {"shape_id": "shape_21c", "shape_pt_lat": 12.9196, "shape_pt_lon": 80.1165, "shape_pt_sequence": 2, "shape_dist_traveled": 15400.0},
            {"shape_id": "shape_41", "shape_pt_lat": 13.0782, "shape_pt_lon": 80.2785, "shape_pt_sequence": 0, "shape_dist_traveled": 0.0},
            {"shape_id": "shape_41", "shape_pt_lat": 13.0736, "shape_pt_lon": 80.2650, "shape_pt_sequence": 1, "shape_dist_traveled": 1450.0},
            {"shape_id": "shape_41", "shape_pt_lat": 13.0067, "shape_pt_lon": 80.2206, "shape_pt_sequence": 2, "shape_dist_traveled": 7800.0},
            {"shape_id": "shape_54b", "shape_pt_lat": 12.9196, "shape_pt_lon": 80.1165, "shape_pt_sequence": 0, "shape_dist_traveled": 0.0},
            {"shape_id": "shape_54b", "shape_pt_lat": 13.0939, "shape_pt_lon": 80.2876, "shape_pt_sequence": 1, "shape_dist_traveled": 24300.0},
            {"shape_id": "shape_101", "shape_pt_lat": 13.0782, "shape_pt_lon": 80.2785, "shape_pt_sequence": 0, "shape_dist_traveled": 0.0},
            {"shape_id": "shape_101", "shape_pt_lat": 13.1096, "shape_pt_lon": 80.1028, "shape_pt_sequence": 1, "shape_dist_traveled": 21200.0},
        ],
        "calendar": [
            {
                "service_id": "weekday",
                "monday": 1,
                "tuesday": 1,
                "wednesday": 1,
                "thursday": 1,
                "friday": 1,
                "saturday": 0,
                "sunday": 0,
                "start_date": "20260101",
                "end_date": "20261231",
            }
        ],
    }

    out = Path(__file__).resolve().parent.parent / "assets" / "data" / "gtfs_chennai.json"
    out.parent.mkdir(parents=True, exist_ok=True)

    payload = {
        "generated": started.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "source": "sample - built by scripts/build_gtfs.py",
        **data,
    }

    encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    out.write_bytes(encoded)

    print(f"total   {len(data['routes'])} routes, {len(data['stops'])} stops, {len(data['trips'])} trips")
    print(f"file    {out}  ({len(encoded) / 1024:.1f} KB)")
    print(f"time    {(datetime.now(tz=timezone.utc) - started).total_seconds():.1f}s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
