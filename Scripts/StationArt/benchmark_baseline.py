"""Run today's Workshops benchmark workload on a disposable TkTracker 2.4.0 tree.

    git archive 3a0632b | tar -xf - -C /path/to/empty/directory
    python3 Scripts/StationArt/benchmark_baseline.py /path/to/empty/directory --frames 195

RealityRenderer's completion supplies no command buffer. The second trial
brackets its render with GPU events and two small blits on a separate Metal
queue. This measures a synchronized GPU interval, including marker overhead
and inter-queue waits. Use the first trial for CPU and wall-clock costs.
"""

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


MARKERS = """
private final class RenderMarkers {
    let queue: MTLCommandQueue, ready: MTLEvent, done: MTLEvent, scratch: MTLBuffer
    var value: UInt64 = 0

    init?() {
        guard ProcessInfo.processInfo.environment["TK_BENCH_FENCED"] == "1",
              let device = MTLCreateSystemDefaultDevice(), let q = device.makeCommandQueue(),
              let a = device.makeEvent(), let b = device.makeEvent(),
              let c = device.makeBuffer(length: 256, options: .storageModePrivate) else { return nil }
        queue = q
        ready = a
        done = b
        scratch = c
    }

    func make() -> MTLCommandBuffer {
        value += 1
        let buffer = queue.makeCommandBuffer()!
        func mark() {
            let blit = buffer.makeBlitCommandEncoder()!
            blit.fill(buffer: scratch, range: 0..<256, value: 1)
            blit.endEncoding()
        }
        mark()
        buffer.encodeSignalEvent(ready, value: value)
        buffer.encodeWaitForEvent(done, value: value)
        mark()
        return buffer
    }
}
"""

RENDER = """
        if let markers {
            let buffer = markers.make()
            let finished = DispatchGroup()
            finished.enter()
            try renderer.updateAndRender(deltaTime: delta, cameraOutput: output,
                onComplete: { _ in finished.leave() },
                actionsBeforeRender: [.wait(for: markers.ready, value: markers.value)],
                actionsAfterRender: [.signal(markers.done, value: markers.value)])
            buffer.addCompletedHandler { result in
                if result.status == .completed {
                    timing?((result.gpuEndTime - result.gpuStartTime) * 1000)
                }
                finished.notify(queue: .global(), execute: completion)
            }
            buffer.commit()
        } else {
            try renderer.updateAndRender(deltaTime: delta, cameraOutput: output, onComplete: { _ in completion() })
        }
"""

MAIN = """
import Foundation
@main enum Main {
    @MainActor static func main() {
        exit(StationBenchmark.run(arguments: Array(CommandLine.arguments.dropFirst())))
    }
}
"""


def replace(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"Expected exactly one occurrence of {old!r}. Check the 2.4.0 sources.")
    return text.replace(old, new)


def prepare(original, temp):
    source = temp / "Sources/TkTracker"
    shutil.copyfile(original / "Package.swift", temp / "Package.swift")
    shutil.copytree(original / "Sources", temp / "Sources")
    shutil.copytree(original / "Tests", temp / "Tests")
    (source / "Main.swift").write_text(MAIN)

    # Keep the old scene graph, materials, lights, draw calls and animation.
    path = source / "UI/StationWorld.swift"
    world = replace(path.read_text(), "final class StationWorld {",
                    "final class StationWorld {\n    private let markers = RenderMarkers()")
    world = replace(world, "following id: String? = nil, completion:",
                    "following id: String? = nil, timing: (@Sendable (Double) -> Void)? = nil, completion:")
    world = replace(world, "        try renderer.updateAndRender(deltaTime: delta, cameraOutput: output, "
                    "onComplete: { _ in completion() })", RENDER)
    path.write_text(world + MARKERS)

    # Only the new renderer exposes a quality setting and its own GPU times.
    bench = (Path(__file__).resolve().parents[2] / "Sources/TkTracker/CLI/StationBenchmark.swift").read_text()
    bench = replace(bench, "StationKit.live.value", "StationKit.shared.value")
    bench = replace(bench, '"Metal command buffer"', 'ProcessInfo.processInfo.environment["TK_BENCH_FENCED"] == "1" '
                    '? "RealityRenderer GPU event bracket" : "No GPU markers"')
    bench = replace(bench, '["high", "automatic", "performance", "ultra", "cinematic"]', '["2.4.0"]')
    # 2.4.0 always assigns the scene's original room. Disable the override
    # rather than changing the old layout or accepting a misleading --room.
    bench = replace(bench, "let rooms = StationAsset.rooms", "let rooms = [StationAsset]()")
    bench = replace(bench, r"let sizes = StationRoomSize.allCases.map(\.rawValue)", 'let sizes = ["standard"]')
    bench = replace(bench, "var layout = scene(name,", "let layout = scene(name,")
    bench = replace(bench, "            if let size = StationRoomSize(rawValue: options.size) { layout.resize(size) }\n", "")
    bench = replace(bench, "size: layout.roomSize.rawValue", 'size: "standard"')
    bench = replace(bench, "var layout = StationLayout(", "let layout = StationLayout(")
    bench = replace(bench, "        if let room { layout.theme = room }\n", "")
    bench = replace(bench, 'world.effectiveQuality?.rawValue ?? "RealityKit"', '"2.4.0"')
    bench = replace(bench, "            try configure(world, quality: options.quality)\n", "")
    bench = bench[:bench.index("    private static func configure(")] + bench[bench.index("    private static func scene("):]
    (source / "CLI/StationBenchmark.swift").write_text(bench)


def main():
    if len(sys.argv) < 2 or sys.argv[1] == "--help":
        print(__doc__)
        return
    original = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory(prefix="workshops-baseline-") as root:
        temp = Path(root)
        prepare(original, temp)
        subprocess.run(["swift", "build"], cwd=temp, stdout=sys.stderr, check=True)
        args = [temp / ".build/debug/TkTracker", *sys.argv[2:]]
        trials = {}
        for mode, value in [("unfenced", "0"), ("fenced", "1")]:
            env = dict(os.environ, TK_BENCH_FENCED=value, CFFIXED_USER_HOME=root)
            trials[mode] = json.loads(subprocess.check_output(args, cwd=temp, env=env))
        for result in trials["fenced"]["results"]:
            if result.get("gpuMs", {}).get("count") != trials["fenced"]["samples"]:
                raise RuntimeError("The GPU markers did not produce all timestamps.")
        print(json.dumps(trials, indent=2))


if __name__ == "__main__":
    main()
