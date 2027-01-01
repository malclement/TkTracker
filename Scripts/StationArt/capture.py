"""Capture the Workshops gallery and optional GPU workloads from demo data.

    swift build
    python3 Scripts/StationArt/capture.py /tmp/workshops --bench
    python3 Scripts/StationArt/capture.py /tmp/before --original --binary /path/to/2.4.0/.build/debug/TkTracker

Use an empty output directory. Original mode skips features added in 2.5.
"""

import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile


def capture(binary, out, env, original, bench):
    def shot(name, *args, width=860, height=620):
        image = out / (name + ".png")
        subprocess.run([binary, "--workshops-snapshot", image, "--width", str(width), "--height", str(height),
                        "--no-labels", *args], env=env, check=True, timeout=90)
        if not image.is_file() or image.stat().st_size < 1024:
            raise RuntimeError(f"Missing capture {image}")

    def measure(name, *args):
        data = subprocess.check_output([binary, "--workshops-benchmark", *args], env=env, timeout=240)
        report = json.loads(data)
        for scene in report["results"]:
            if scene["frameWallMs"]["count"] != report["samples"]:
                raise RuntimeError(f"Incomplete measurement {name}")
            print(name, scene["scene"], scene["effectiveQuality"], "mean ms", round(scene["frameWallMs"]["mean"], 2))
        (out / (name + ".json")).write_bytes(data)

    solo = ("--live-count", "1", "--live", "--angle", "-1")
    visit = ("--teamwork", "--live", "--moment", "5")
    # Keep these views identical between releases. The debug default is Standard.
    shot("live", "--live")
    shot("team", *visit)
    shot("solo", *solo)
    for index, name in enumerate(("ClockHall", "Archive", "Glasshouse")):
        shot(name, "--follow", "--island", str(index))
    shot("ui", "--chrome", "--live", width=1350, height=825)
    if original:
        return

    rooms = ("Nook", "Loft", "Harbor", "Lodge", "Studio", "Reef", "Orbit", "Bakery", "Atelier", "Machiya", "Tower")
    for room in rooms:
        shot(room, *solo, "--room", room)
        shot(room + "-wide", *visit, "--room", room, "--size", "spacious", width=1140, height=660)
    for room in ("Loft", "Nook"):
        shot(room + "-small", *solo, "--room", room, "--size", "automatic", "--moment", "3.2")
    for mood in ("daylight", "golden", "overcast", "night"):
        shot(mood, *solo, "--room", "Nook", "--lighting", mood)
    for name, panel, room in (("rooms", "rooms", "Loft"), ("explore", "rooms", "Reef"),
                              ("work", "rooms", "Observatory"), ("hours", "hours", "Loft"),
                              ("lighting", "lighting", "Loft")):
        shot(name, "--panel", panel, "--room", room, "--follow", "--island", "0",
             "--size", "automatic", width=1320, height=816)
    if bench:
        measure("high", "--quality", "high")
        for quality in ("performance", "ultra", "cinematic"):
            measure(quality, "--quality", quality, "--scene", "live")
        measure("auto", "--quality", "automatic", "--scene", "live", "--size", "automatic")
        measure("compact", "--quality", "high", "--room", "Loft", "--size", "compact")
        for room in rooms:
            measure(room + "-wide", "--room", room, "--scene", "team", "--size", "spacious")
        measure("stress", "--quality", "cinematic", "--scene", "pan", "--size", "spacious",
                "--room", "Studio", "--frames", "60", "--width", "2400", "--height", "1800")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--binary", type=Path, default=Path(".build/debug/TkTracker"))
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--original", action="store_true")
    mode.add_argument("--bench", action="store_true")
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    if any(args.out.iterdir()):
        parser.error("Choose an empty directory for this capture.")
    with tempfile.TemporaryDirectory(prefix="workshops-home-") as home:
        capture(args.binary.resolve(), args.out.resolve(), dict(os.environ, CFFIXED_USER_HOME=home),
                args.original, args.bench)


if __name__ == "__main__":
    main()
