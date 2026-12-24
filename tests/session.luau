-- Appended after the production module by tests/run.py. The engine is simulated;
-- the measurement math and the lifecycle code are the actual production code.

local function advance(seconds)
	elapsed += seconds
	heartbeat:Fire()
	flush()
end

local function check(actual, expected)
	assert(actual == expected, ("expected %s, got %s"):format(tostring(expected), tostring(actual)))
end

local function near(actual, expected)
	assert(actual ~= nil and math.abs(actual - expected) < 0.00001)
end

local function expectedConnections()
	check(preRender:Count(), 0)
	check(heartbeat:Count(), 0)
	check(loadedSignal:Count(), 0)
end

-- Real code uses PreRender frame deltas and a wall-clock sampling window.
loaded = false
local updates = {}
local delivered
local session = Benchmark.start({label = "before", warmupSeconds = 2, sampleSeconds = 2},
	function(s) table.insert(updates, s) end, function(r) delivered = r end)
flush()
check(updates[1].phase, "loading")
advance(0.5)
loaded = true
loadedSignal:Fire()
flush()
check(updates[#updates].phase, "warmup")
advance(2)
check(updates[#updates].phase, "sampling")
check(preRender:Count(), 1)
preRender:Fire(0.5) -- the interval crossing the capture start is skipped
preRender:Fire(0)
preRender:Fire(-0.02)
preRender:Fire(math.huge)
preRender:Fire(0/0)
for _ = 1, 59 do preRender:Fire(1/60) end
preRender:Fire(1/20)
memory = 512
advance(1)
near(updates[#updates].fps, 60 / (59/60 + 0.05))
for _ = 1, 60 do preRender:Fire(1/60) end
memory = 493
advance(1)
check(delivered, session.GetReport())
check(delivered.status, "complete")
check(delivered.frames, 120)
check(delivered.slowFrames, 1)
check(delivered.memorySamples, 3)
near(delivered.p95FrameMs, 1000/60)
near(delivered.maxFrameMs, 50)
near(delivered.loadSeconds, 0.5)
near(delivered.initialReplicationSeconds, 0.5)
near(delivered.actualSampleSeconds, 2)
near(delivered.peakMemoryMb, 512)
near(delivered.endMemoryMb, 493)
near(delivered.meanMemoryMb, (480 + 512 + 493)/3)
expectedConnections()

-- Manual readiness measures a scene milestone even after initial replication.
memory = 0
local manual = Benchmark.start({manualReady = true, warmupSeconds = 0, sampleSeconds = 1})
advance(0.25)
check(manual.MarkReady(), true)
check(manual.MarkReady(), false)
advance(0)
preRender:Fire(1/60)
preRender:Fire(1/60)
advance(1)
local manualReport = manual.GetReport()
check(manualReport.status, "complete")
check(manualReport.loadMode, "marked_ready")
near(manualReport.loadSeconds, 0.25)
check(manualReport.alreadyLoadedAtStart, true)
check(manualReport.memorySamples, 0)
check(manualReport.peakMemoryMb, nil)
expectedConnections()

local timed = Benchmark.start({manualReady = true, readyTimeoutSeconds = 1})
advance(1)
check(timed.GetReport().status, "ready_timeout")
check(timed.GetReport().loadSeconds, nil)
expectedConnections()

local noFrames = Benchmark.start({warmupSeconds = 0, sampleSeconds = 1})
advance(0)
advance(1)
check(noFrames.GetReport().status, "no_render_frames")
check(noFrames.GetReport().fps, nil)
expectedConnections()

local cancelled = Benchmark.start({warmupSeconds = 0, sampleSeconds = 1})
advance(0)
cancelled.Cancel()
cancelled.Cancel()
check(cancelled.GetReport().status, "cancelled")
expectedConnections()
check(pcall(Benchmark.start, {sampleSeconds = 0}), false)
print("PASS: capture, slow frames, p95, memory, readiness, no frames, cancellation")
