"""Independent standard-library consumer of a local World Forge bundle.

Checks file set/hash and neutral placement calculations. A manifest is NOT a
signature or source proof; use validate-bundle with original source/report
for exact deterministic replay. This does not load an engine or prove doors,
elevation, roads, terrain, resources, or operational access.
"""
from pathlib import Path
import argparse
import csv
import hashlib
import io
import json
import math
import re
import sys

MAX_FILE = 4 * 1024 * 1024
MAX_TOTAL = 16 * 1024 * 1024
CSV_COLUMNS = ("site_id,building_id,kit_id,variant,turns,placement_status,"
               "local_anchor_x_m,local_anchor_z_m,local_door_x_m,local_door_z_m,"
               "derived_world_anchor_x_m,derived_world_anchor_z_m,"
               "derived_world_door_x_m,derived_world_door_z_m,world_elevation_m").split(",")
ID = re.compile(r"[A-Za-z_][A-Za-z0-9_]{0,31}\Z")
NAME = re.compile(r"(?:world\.json|placements\.csv|site_[A-Za-z_][A-Za-z0-9_]{0,31}\.json)\Z")
HEX = re.compile(r"[a-f0-9]{64}\Z")
DIRS = {"N": (0, -1), "E": (1, 0), "S": (0, 1), "W": (-1, 0)}


def require(cond, message):
    if not cond:
        raise ValueError(message)


def rotate(p, turns):
    x, z = p
    return ((x, z), (-z, x), (-x, -z), (z, -x))[turns]


def close(v, expected):
    # Independent float reader arithmetic only. Source replay is byte-exact.
    return math.isfinite(float(v)) and math.isclose(float(v), float(expected), abs_tol=1e-8, rel_tol=0.0)


def point(v):
    require(isinstance(v, list) and len(v) == 2 and all(isinstance(a, (int, float)) and not isinstance(a, bool) and a == int(a) for a in v), "Invalid grid point.")
    return int(v[0]), int(v[1])


def extent_overlap(a, b):
    return min(a[2], b[2]) > max(a[0], b[0]) and min(a[3], b[3]) > max(a[1], b[1])


def inspect(folder):
    root = Path(folder)
    require(root.is_dir() and not root.is_symlink(), "Expected local bundle folder.")
    manifest_path = root / "manifest.json"
    require(manifest_path.is_file() and not manifest_path.is_symlink() and manifest_path.stat().st_size <= 65536, "Missing or oversized manifest.")
    manifest = json.loads(manifest_path.read_bytes())
    require(manifest["schema"] == "wf.world_bundle.v1" and manifest["algorithm"] == "portable-world-bundle-1", "Unsupported bundle.")
    require(manifest["unit"] == "m" and manifest["axis_order"] == "xz" and manifest["raw_source_embedded"] is False and manifest["derived_data_may_be_sensitive"] is True and manifest["physical_or_service_authority"] is False and manifest["world_elevation_status"] == "UNKNOWN_NOT_EXPORTED", "Incorrect source/units/physical metadata.")
    require(HEX.fullmatch(manifest["source_sha256"]) and HEX.fullmatch(manifest["atlas_replay_sha256"]), "Invalid source/replay hash.")
    records = manifest["files"]
    require(isinstance(records, list) and 2 <= len(records) <= 18, "File count outside contract.")
    names = {r["path"] for r in records}
    require(len(names) == len(records) and {"world.json", "placements.csv"} <= names, "Missing or duplicate content names.")
    require({p.name for p in root.iterdir()} == names | {"manifest.json"}, "Unexpected or missing bundle files.")
    contents = {}
    total = 0
    for record in records:
        name = record["path"]
        require(NAME.fullmatch(name) is not None and set(record) == {"path", "bytes", "sha256"}, "Unsafe content filename.")
        f = root / name
        require(f.is_file() and not f.is_symlink() and f.stat().st_size <= MAX_FILE and f.stat().st_size == record["bytes"], "Missing, linked or wrong-size content: " + name)
        total += f.stat().st_size
        require(total <= MAX_TOTAL, "Bundle content too large.")
        data = f.read_bytes()
        require(hashlib.sha256(data).hexdigest() == record["sha256"], "Content hash differs: " + name)
        contents[name] = data
    world = json.loads(contents["world.json"])
    require(world["schema"] == "wf.world_bundle.world.v1" and world["source_sha256"] == manifest["source_sha256"] and world["bundle_status"] == manifest["status"], "World metadata differs.")
    require(world["frame"]["unit"] == "m" and world["frame"]["axes"] == "xz" and world["frame"]["kind"] == "LOCAL_PROJECTED_XZ", "Wrong world source frame.")
    require(world["raw_source_embedded"] is False and world["derived_data_may_be_sensitive"] is True and world["physical_or_service_authority"] is False and world["world_elevation_status"] == "UNKNOWN_NOT_EXPORTED", "Unsafe world claims.")
    records = csv.DictReader(io.StringIO(contents["placements.csv"].decode("utf8"), newline=""))
    require(records.fieldnames == CSV_COLUMNS, "Wrong placement columns.")
    rows = list(records)
    by = {}
    for row in rows:
        key = row["site_id"], row["building_id"]
        require(key not in by and None not in row and all(v is not None for v in row.values()), "Duplicate/malformed placement row.")
        by[key] = row
    planned = 0
    seen = set()
    extents = {}
    bounds = world["frame"]["bounds"]
    require(len(world["sites"]) == manifest["site_count"] and world["placement_rows"] == manifest["placement_rows"] == len(rows), "World counts differ.")
    for site in world["sites"]:
        i = site["site_id"]
        require(ID.fullmatch(i) is not None and i not in seen, "Invalid/duplicate site ID.")
        seen.add(i)
        plan_name = site["local_plan_file"]
        if plan_name is None:
            require(site["placement_count"] == 0 and site["derived_extent_xz_m"] is None and site["placement_status"] == "HOLD_NO_LOCAL_PLAN", "Invalid absent plan.")
            continue
        planned += 1
        require(plan_name == f"site_{i}.json" and plan_name in contents, "Wrong plan reference.")
        plan = json.loads(contents[plan_name])
        require(plan["schema"] == "wf.plan.v3" and plan["catalog"]["schema"] == "wf.catalog.v1", "Unsupported local plan.")
        origin = site["author_origin_xz_m"]; m = site["cell_m"]
        require(math.isfinite(m) and .5 <= m <= 8 and len(origin) == 2 and all(math.isfinite(x) for x in origin), "Invalid local geometry scale/origin.")
        e = [origin[0], origin[1], origin[0]+plan["width"]*m, origin[1]+plan["height"]*m]
        require(isinstance(site["derived_extent_xz_m"], list) and len(site["derived_extent_xz_m"]) == 4 and all(close(a, b) for a, b in zip(e, site["derived_extent_xz_m"])), "Derived extent mismatch.")
        extents[i] = e
        kits = {k["id"]: k for k in plan["catalog"]["kits"]}
        roads = set(map(point, plan["roads"])); reserves = set(map(point, plan["reserved"]))
        require(len(roads) == len(plan["roads"]) and len(reserves) == len(plan["reserved"]) and not roads & reserves, "Invalid road/reserve cells.")
        occupied = roads | reserves
        require(len(plan["buildings"]) == site["placement_count"] == site["planned_building_total"], "Building counts differ.")
        for building in plan["buildings"]:
            key = i, building["id"]
            require(key in by and ID.fullmatch(building["id"]) and ID.fullmatch(building["kit"]) and building["kit"] in kits, "Unknown building placement.")
            row = by.pop(key); kit = kits[building["kit"]]; x, z = point(building["door"]); turn = int(building["turns"])
            require(0 <= turn < 4 and row["kit_id"] == building["kit"] and int(row["variant"]) == building["variant"] and int(row["turns"]) == turn and row["placement_status"] == site["placement_status"], "Placement metadata differs.")
            px, pz, direction = kit["port"]
            dx, dz = rotate(DIRS[direction], turn)
            require((x+dx, z+dz) in roads, "Design annotation has no road cell.")
            for cx, cz in map(point, kit["cells"]):
                qx, qz = rotate((cx-int(px), cz-int(pz)), turn); q = x+qx, z+qz
                require(q not in occupied and 0 <= q[0] < plan["width"] and 0 <= q[1] < plan["height"], "Overlapping or out-of-bounds module.")
                occupied.add(q)
            ax, az = (x+.5)*m, (z+.5)*m
            qx, qz = ax+dx*m*.5, az+dz*m*.5
            local_expected = [ax, az, qx, qz]
            require(all(close(row[k], v) for k,v in zip(CSV_COLUMNS[6:10],local_expected)), "Local annotation arithmetic differs.")
            global_values = [row[k] for k in CSV_COLUMNS[10:14]]
            if site["placement_status"] == "DERIVED_XZ_UNVERIFIED":
                require(all(close(a,b) for a,b in zip(global_values,[origin[0]+ax,origin[1]+az,origin[0]+qx,origin[1]+qz])), "Derived world XZ arithmetic differs.")
            else:
                require(all(x == "" for x in global_values), "HOLD must withhold world marker positions.")
            require(row["world_elevation_m"] == "", "Invented elevation.")
    require(not by and planned == manifest["planned_site_count"] == world["planned_site_count"], "Unmatched placement rows or plans.")
    for site in world["sites"]:
        i = site["site_id"]
        if i not in extents:
            continue
        e = extents[i]
        inside = bounds[0] <= e[0] and bounds[1] <= e[1] and bounds[2] >= e[2] and bounds[3] >= e[3]
        collisions = any(j != i and extent_overlap(e, f) for j,f in extents.items())
        expected = "HOLD_EXTENT_OUTSIDE_FRAME" if not inside else "HOLD_EXTENT_OVERLAP" if collisions else "DERIVED_XZ_UNVERIFIED"
        require(site["placement_status"] == expected, "Extent status differs.")
    require({n for n in names if n.startswith("site_")} == {s["local_plan_file"] for s in world["sites"] if s["local_plan_file"] is not None}, "Unreferenced plan file.")
    return {"ok": True, "content_check_only": True, "sites": len(world["sites"]), "planned_sites": planned,
            "placement_rows": len(rows), "raw_source_embedded": False,
            "world_positions_are_derived_not_physical": True,
            "warning": "Derived authored IDs, names and coordinates may still be sensitive. Source replay requires original source/report."}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", help="Local portable world bundle folder")
    args = parser.parse_args()
    try:
        print(json.dumps(inspect(args.directory), sort_keys=True))
    except (ValueError, TypeError, KeyError, IndexError, OverflowError, OSError, AttributeError, csv.Error) as err:
        print("Bundle content refused: " + str(err), file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
