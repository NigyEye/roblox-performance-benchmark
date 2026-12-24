"""Run production benchmark code with deterministic signals and test the A/B reader."""
import argparse
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MOCK = """
local function signal()
    local callbacks = {}
    local event = {}
    function event:Connect(fn)
        local entry = {active = true, fn = fn}
        table.insert(callbacks, entry)
        return {Disconnect = function() entry.active = false end}
    end
    function event:Once(fn)
        local connection
        connection = self:Connect(function(...)
            connection:Disconnect()
            fn(...)
        end)
        return connection
    end
    function event:Fire(...)
        for _, entry in callbacks do
            if entry.active then entry.fn(...) end
        end
    end
    function event:Count()
        local count = 0
        for _, entry in callbacks do
            if entry.active then count += 1 end
        end
        return count
    end
    return event
end
local heartbeat, preRender, loadedSignal = signal(), signal(), signal()
local elapsed, memory = 0, 480
local loaded = false
local queue = {}
local os = {clock = function() return elapsed end}
local task = {defer = function(fn, ...)
    local args = table.pack(...)
    table.insert(queue, function() fn(table.unpack(args, 1, args.n)) end)
end}
local function flush()
    for _, fn in queue do fn() end
    table.clear(queue)
end
local services = {
    RunService = {Heartbeat = heartbeat, PreRender = preRender, IsClient = function() return true end},
    Stats = {GetTotalMemoryUsageMb = function() return memory end},
}
local game = {Loaded = loadedSignal, IsLoaded = function() return loaded end,
    GetService = function(_, name) return assert(services[name]) end}
"""


def compare_checks(folder):
    spec = importlib.util.spec_from_file_location("compare", ROOT / "tools" / "compare.py")
    compare = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(compare)
    base = dict(schemaVersion=1, status="complete", fps=60, p95FrameMs=20,
                meanFrameMs=16.67, peakMemoryMb=512, loadSeconds=0, loadMode="marked_ready",
                warmupSeconds=3, requestedSampleSeconds=15, alreadyLoadedAtStart=True)
    after = {**base, "fps": 75, "p95FrameMs": 15, "peakMemoryMb": None}
    path = folder / "after.log"
    path.write_text("10:10 [Client] ROBLOX_PERF_REPORT " + json.dumps(after) + "  -  Client\n", encoding="utf-8")
    table = compare.render(base, compare.load_report(path))
    assert "+15.0 FPS" in table and "-5.00 ms" in table and "unavailable" in table
    try:
        compare.render(base, {**after, "requestedSampleSeconds": 10})
    except ValueError:
        pass
    else:
        raise AssertionError("Mismatched windows were accepted")
    path.write_text("ROBLOX_PERF_REPORT " + json.dumps({**after, "status": "cancelled"}), encoding="utf-8")
    try:
        compare.load_report(path)
    except ValueError:
        pass
    else:
        raise AssertionError("Cancelled capture was accepted")
    print("PASS: raw log, improvement directions, missing metrics and incompatible capture settings")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--luau", default="luau", help="Path to the Luau command-line executable")
    args = parser.parse_args()
    module = (ROOT / "src" / "PerformanceBenchmark.luau").read_text(encoding="utf-8")
    scenarios = (ROOT / "tests" / "session.luau").read_text(encoding="utf-8")
    with tempfile.TemporaryDirectory() as temp:
        folder = Path(temp)
        entry = folder / "benchmark_test.luau"
        entry.write_text(MOCK + "\nlocal Benchmark = (function()\n" + module + "\nend)()\n" + scenarios,
                         encoding="utf-8")
        subprocess.run([args.luau, str(entry)], check=True)
        compare_checks(folder)


if __name__ == "__main__":
    main()
