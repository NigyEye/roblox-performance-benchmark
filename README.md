# Roblox Performance Benchmark

A small Luau ModuleScript and an optional green glass HUD for comparing a Roblox client's performance before and after a change. The repository includes an importable model and a ready-to-play Roblox Studio place.

## Try it in Studio

1. Download [BenchmarkDemo.rbxlx](https://github.com/NigyEye/roblox-performance-benchmark/releases/latest/download/BenchmarkDemo.rbxlx) and open it in Roblox Studio.
2. Select **Play**. The green HUD appears at the upper left below Roblox's top bar.
3. Wait for the capture to finish. Open **Details** for the measured values. In **Output**, the client prints one line starting with `ROBLOX_PERF_REPORT`, followed by the JSON report.

## Add it to your project

1. Download [PerformanceBenchmark.rbxmx](https://github.com/NigyEye/roblox-performance-benchmark/releases/latest/download/PerformanceBenchmark.rbxmx).
2. In Roblox Studio, right-click **ReplicatedFirst** in Explorer and choose **Insert from File**. Select the model. The resulting `PerformanceBenchmarkKit` folder contains the benchmark, optional HUD, and a client runner.
3. Open the `RunBenchmark` LocalScript's attributes. To rename or adjust the run, add the attributes below.

| Attribute | Type | Default |
| --- | --- | --- |
| `RunLabel` | String | `baseline` |
| `WarmupSeconds` | Number | `3` |
| `SampleSeconds` | Number | `15` |
| `BaselineJSON` | String | Empty. Paste the previous report here for an on-screen comparison |

Use the test runner in a Studio test copy. Disable or remove `RunBenchmark` when you no longer want a capture to run when a player joins.

## Compare before and after

1. Record a baseline with the camera, route, graphics settings, resolution, device, and FPS cap you want to test.
2. Apply one change. In a fresh Play session, repeat the same route with the same warmup and capture windows. Use the same cache and graphics conditions. For noisy scenes, repeat each variant a few times.
3. For an in-game comparison, copy the baseline JSON from Output into `RunBenchmark.BaselineJSON` in Edit mode before starting the next run. Open **Details** after the capture.
4. To save and share a comparison table, paste the two reports into `before.json` and `after.json`. The comparison script also accepts a Studio Output excerpt with exactly one report.

```powershell
python tools/compare.py before.json after.json
```

Higher FPS and lower frame time are better for the same workload. Lower memory is useful when it preserves the assets and behaviors the scene needs. The module checks matching capture settings. You control the device and scene conditions.

## What the HUD measures

| Metric | Measurement |
| --- | --- |
| FPS | Rendered frame intervals divided into the elapsed render time. The live value covers the last update window. The final value covers the capture. |
| Frame time | The graph shows the recent per-window means. The guide marks 16.7 ms, roughly 60 FPS. The final p95 is the nearest-rank 95th percentile of the captured intervals. |
| Memory | Roblox reports total game-session memory in MB. The final value is the highest observed sample during the capture. Samples are taken roughly once per second and at the start and end. |
| Load | Time from starting the benchmark to initial client replication by default. Call `MarkReady()` in manual mode to measure your own readiness milestone. |

Load timing starts when the client script begins. Startup before the script, sign-in, and loading after the selected milestone are outside the measurement. The engine can still stream content after initial replication. A run that starts after replication reports 0 seconds in this mode. The report includes `alreadyLoadedAtStart` to identify that case.

The HUD has no blur effect, no background animation, and no render-step connection of its own. It updates roughly once per second while capturing. The core disconnects its sampling events when the capture completes, times out, or is cancelled. Measurements can still be affected by Studio overhead, focus, other apps, or the renderer's FPS cap. The HUD does not read GPU utilization or VRAM.

## Use the module without the HUD

Place [PerformanceBenchmark.luau](src/PerformanceBenchmark.luau) in a ModuleScript named `PerformanceBenchmark` in `ReplicatedFirst`. Require it from a client script. Stop the example runner if your own script starts the capture.

```luau
local Benchmark = require(script.Parent.PerformanceBenchmark)
local HttpService = game:GetService("HttpService")

local capture = Benchmark.start({
    label = "mine-before",
    manualReady = true,
    warmupSeconds = 3,
    sampleSeconds = 15,
    readyTimeoutSeconds = 60,
}, nil, function(report)
    print("ROBLOX_PERF_REPORT " .. HttpService:JSONEncode(report))
end)

-- Call this where your loader would dismiss the loading screen.
-- capture.MarkReady()
-- Call capture.Cancel() if the scenario is abandoned.
-- capture.GetReport() returns the finished report, or nil while running.
```

The optional second callback argument to `start` receives a snapshot during phase changes and at most about once a second during capture. [BenchmarkHud.luau](src/BenchmarkHud.luau) uses that callback. All measurements stay local. The module makes no network requests and sends no analytics.

## Develop and test

```powershell
python tools/build_example.py
python tests/run.py --luau /path/to/luau
```

The first command regenerates both Studio files from the Luau sources. The second runs the production collector with deterministic test signals, then checks the report reader and comparison. For an engine test, run the generated demonstration place in Studio.

[MIT license](LICENSE).
