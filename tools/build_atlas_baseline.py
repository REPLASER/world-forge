#!/usr/bin/env python3
"""CI-only replay of the *previous*, pinned 0.35 release on this Linux engine.

Never calculate the reference hashes from current World Forge source.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tarfile

BASE_COMMIT = "02b5f7be20c7cfd78e1ea10874e4cf71f11f02ac"
SOURCE_PIN = "97ae66b49602dd5d93608bab98c5c865466870d1d9319dbe2620e7294b3026fa"
WINDOWS_FIXTURE_PIN = "0da5bdb9a7b53bc3e1dbc0fc1a4a1fe2d381bb646d298b28af950bf8740e2abc"
ENGINE_VERSION = "4.8.stable.official.6b1d9928d"
ROOT = Path(__file__).resolve().parents[1]
WINDOWS = ROOT / "tests/atlas_legacy_hashes.json"
PINS = ROOT / "tests/atlas_baseline_source.json"
CASES = {
    "classic_continent": "world.continent.json",
    "organic_continent": "world.organic.continent.json",
    "classic_islands": "world.islands.json",
}
DIAGNOSTIC = re.compile(r"SCRIPT ERROR:|Parse Error:|^ERROR:|^WARNING:|^FAIL ", re.M)


def need(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def files(path):
    return {p.relative_to(path).as_posix(): p for p in path.rglob("*") if p.is_file()}


def execute(argv, cwd, timeout=60):
    process = subprocess.run(argv, cwd=cwd, timeout=timeout,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if process.returncode:
        print(process.stdout.decode("utf8", "replace"), end="")
        raise RuntimeError("baseline command rejected: "+str(process.returncode))
    return process.stdout


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--scratch", required=True, type=Path)
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    scratch = args.scratch.resolve()
    need(scratch.is_dir() and not list(scratch.iterdir()), "fresh empty scratch required")
    need(sha(PINS) == SOURCE_PIN and sha(WINDOWS) == WINDOWS_FIXTURE_PIN, "pinned fixtures changed")
    pin_doc = json.loads(PINS.read_bytes())
    need(pin_doc["base_commit"] == BASE_COMMIT and pin_doc["release_manifest_sha256"] ==
         "574601ee2e68553cf177197fbb92700fb6998b558abb0151221426e5eafbaf93", "source pin mismatch")
    expected = {r["path"]: r for r in pin_doc["files"]}
    need(len(expected) == len(pin_doc["files"]) == 129, "exact previous source cardinality")
    version = execute([args.godot, "--version"], ROOT, 15).decode().strip()
    need(version == ENGINE_VERSION, "wrong baseline Godot executable version")
    # Public immutable commit, no persisted authentication or current source as reference.
    fetch = execute(["git", "fetch", "--no-tags", "--depth=1",
                     "https://github.com/REPLASER/world-forge.git", BASE_COMMIT], ROOT, 60)
    (scratch / "fetch.log").write_bytes(fetch)
    fetched = execute(["git", "rev-parse", "FETCH_HEAD"], ROOT, 15).decode().strip()
    need(fetched == BASE_COMMIT, "unexpected fetched revision")
    archive = scratch / "previous.tar"
    archive.write_bytes(execute(["git", "archive", "--format=tar", BASE_COMMIT], ROOT, 30))
    old = scratch / "previous-source"
    old.mkdir()
    with tarfile.open(archive) as archive_file:
        seen = set()
        for member in archive_file:
            rel = Path(member.name)
            need(not rel.is_absolute() and ".." not in rel.parts and
                 (member.isdir() or member.isfile()), "unexpected baseline archive member")
            if member.isdir():
                continue
            name = rel.as_posix()
            need(name in expected and name not in seen and member.size == expected[name]["bytes"],
                 "unexpected baseline archive file "+name)
            seen.add(name)
            target = old / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            data = archive_file.extractfile(member).read()
            need(hashlib.sha256(data).hexdigest() == expected[name]["sha256"], "baseline bytes differ "+name)
            with target.open("xb") as out:
                out.write(data)
        need(seen == set(expected), "incomplete previous source tree")
    need(set(files(old)) == set(expected), "unexpected previous source member")
    for name in [*CASES.values(), "adoption.islands.json"]:
        need(sha(ROOT / "examples" / name) == sha(old / "examples" / name), "input changed "+name)
    result = scratch / "outputs"
    result.mkdir()
    logs = scratch / "logs"
    logs.mkdir()

    godot = args.godot
    def run(label, *cli_args):
        out = execute([godot, "--headless", "--path", str(old), "--script",
                       "res://cli.gd", "--", *map(str, cli_args)], old)
        (logs / (label+".log")).write_bytes(out)
        text = out.decode("utf8", "replace")
        print(text, end="")
        need(not DIAGNOSTIC.search(text), "baseline diagnostic "+label)
        good = False
        for line in text.splitlines():
            try:
                doc = json.loads(line)
            except json.JSONDecodeError:
                continue
            good = good or isinstance(doc, dict) and doc.get("ok") is True
        need(good, "baseline success marker missing "+label)

    for key, preset in CASES.items():
        run(key, "world-build", "res://examples/"+preset, result/key)
    carto = result / "organic_continent_cartographic"
    carto.mkdir()
    for stage in ("terrain", "corridors"):
        run("carto_"+stage, "world-map", "res://examples/"+CASES["organic_continent"],
            stage, "cartographic", carto/(stage+".svg"))
    run("accepted_islands", "world-adopt", "res://examples/"+CASES["classic_islands"],
        "res://examples/adoption.islands.json", result/"accepted_islands")
    windows = json.loads(WINDOWS.read_bytes())
    need(set(windows) == {*CASES, "organic_continent_cartographic", "accepted_islands"} and
         sum(map(len, windows.values())) == 45, "wrong frozen file set")
    baseline = {}
    diffs = []
    for key, want in windows.items():
        folder = result / key
        names = {n+".svg" if key == "organic_continent_cartographic" else n: n for n in want}
        actual = files(folder)
        need(set(actual) == set(names), "old output membership differs "+key)
        baseline[key] = {}
        for rel, logical in sorted(names.items()):
            file = actual[rel]
            need(0 < file.stat().st_size <= 2 * 1024 * 1024, "baseline output size cap "+key+"/"+rel)
            record = {"bytes": file.stat().st_size, "sha256": sha(file)}
            baseline[key][logical] = record
            if record != want[logical]:
                diffs.append((key, logical))
                print("ATLAS_PLATFORM_BASELINE_DIFF", json.dumps({
                    "case": key, "file": rel, "windows": want[logical], "linux_035": record
                }, sort_keys=True))
    # Never waive a prior data difference by taking another platform as oracle.
    # Only presentation SVG bytes, and their candidate manifest, may differ.
    for key, rel in diffs:
        permitted = (key == "organic_continent_cartographic" or
                     key in CASES and (rel.endswith(".svg") or rel == "manifest.json" and
                                       any(k == key and n.endswith(".svg") for k, n in diffs)))
        need(permitted, "non-presentation cross-platform differences require review: "+key+"/"+rel)
    need(all(sha(old/name) == row["sha256"] for name, row in expected.items()), "previous source mutated")
    document = {"schema": "wf.atlas.baseline.v1", "base_commit": BASE_COMMIT,
                "source_pin_sha256": SOURCE_PIN, "windows_fixture_sha256": WINDOWS_FIXTURE_PIN,
                "engine": ENGINE_VERSION, "platform": "Linux", "files": baseline}
    with (result/"baseline.json").open("x", encoding="utf8") as out:
        json.dump(document, out, indent=2, sort_keys=True)
        out.write("\n")
    print("ATLAS_BASELINE_READY 45 exact prior-platform files; prior-platform presentation differences:", len(diffs))


if __name__ == "__main__":
    main()
