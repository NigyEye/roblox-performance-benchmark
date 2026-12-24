--!strict
-- Client benchmark. No UI, networking, data stores, or asset requests.
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

export type Options = {
	label: string?,
	warmupSeconds: number?,
	sampleSeconds: number?,
	readyTimeoutSeconds: number?,
	manualReady: boolean?,
}

export type Snapshot = {
	label: string,
	phase: string,
	fps: number?,
	frameMs: number?,
	memoryMb: number?,
	loadSeconds: number?,
	sampleElapsedSeconds: number,
	sampleSeconds: number,
}

export type Report = {
	schemaVersion: number,
	label: string,
	status: string,
	loadMode: string,
	loadSeconds: number?,
	initialReplicationSeconds: number?,
	alreadyLoadedAtStart: boolean,
	warmupSeconds: number,
	requestedSampleSeconds: number,
	actualSampleSeconds: number,
	frames: number,
	fps: number?,
	meanFrameMs: number?,
	p95FrameMs: number?,
	maxFrameMs: number?,
	slowFrames: number,
	memorySamples: number,
	startMemoryMb: number?,
	endMemoryMb: number?,
	meanMemoryMb: number?,
	peakMemoryMb: number?,
}

export type Session = {
	MarkReady: () -> boolean,
	Cancel: () -> (),
	GetReport: () -> Report?,
}

local Benchmark = {}
local MAX_FRAMES = 120000
local SLOW_FRAME_SECONDS = 1 / 30

local function duration(value: number?, fallback: number, lower: number, upper: number): number
	local resolved = if value == nil then fallback else value
	assert(
		typeof(resolved) == "number" and resolved >= lower and resolved <= upper,
		("Expected a duration between %g and %g seconds"):format(lower, upper)
	)
	return resolved
end

local function readMemory(): number?
	local ok, value = pcall(Stats.GetTotalMemoryUsageMb, Stats)
	if ok and typeof(value) == "number" and value > 0 and value < math.huge then
		return value
	end
	return nil
end

-- Nearest-rank percentile. Sorting happens once after sampling has stopped.
local function p95(samples: {number}): number?
	if #samples == 0 then
		return nil
	end
	table.sort(samples)
	return samples[math.ceil(#samples * 0.95)] * 1000
end

function Benchmark.start(
	options: Options?,
	onUpdate: ((Snapshot) -> ())?,
	onComplete: ((Report) -> ())?
): Session
	assert(RunService:IsClient(), "PerformanceBenchmark.start must run on the client")
	local settings = options or {}
	local label = settings.label or "benchmark"
	assert(typeof(label) == "string" and #label > 0 and #label <= 64, "Pass a label of 1–64 bytes")
	local warmup = duration(settings.warmupSeconds, 3, 0, 60)
	local sampleSeconds = duration(settings.sampleSeconds, 15, 1, 120)
	local readyTimeout = duration(settings.readyTimeoutSeconds, 60, 1, 300)
	local manualReady = settings.manualReady == true

	local startedAt = os.clock()
	local alreadyLoaded = game:IsLoaded()
	local initialReplication: number? = if alreadyLoaded then 0 else nil
	local readyAt: number? = nil
	local sampleStart: number? = nil
	local report: Report? = nil
	local finished = false
	local connections: {RBXScriptConnection} = {}
	local renderConnection: RBXScriptConnection? = nil
	local frames: {number} = table.create(math.ceil(sampleSeconds * 60))
	local frameSum, maxFrame, slowFrames = 0, 0, 0
	local windowFrames, windowSum = 0, 0
	local memoryCount, memorySum = 0, 0
	local startMemory: number? = nil
	local endMemory: number? = nil
	local peakMemory: number? = nil
	local displayedMemory: number? = readMemory()
	local nextUpdate = startedAt + 1
	local skipFirstFrame = true

	local function sampleMemory(value: number?)
		if value == nil then
			return
		end
		startMemory = startMemory or value
		endMemory = value
		peakMemory = if peakMemory then math.max(peakMemory, value) else value
		memoryCount += 1
		memorySum += value
	end

	local function finish(status: string)
		if finished then
			return
		end
		finished = true
		if renderConnection then
			renderConnection:Disconnect()
			renderConnection = nil
		end
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)

		local actualSample = if sampleStart then os.clock() - sampleStart else 0
		if sampleStart then
			sampleMemory(readMemory())
		end
		local count = #frames
		local percentile = p95(frames)
		table.clear(frames)
		local result: Report = {
			schemaVersion = 1,
			label = label,
			status = if status == "complete" and count == 0 then "no_render_frames" else status,
			loadMode = if manualReady then "marked_ready" else "initial_replication",
			loadSeconds = if readyAt then readyAt - startedAt else nil,
			initialReplicationSeconds = initialReplication,
			alreadyLoadedAtStart = alreadyLoaded,
			warmupSeconds = warmup,
			requestedSampleSeconds = sampleSeconds,
			actualSampleSeconds = actualSample,
			frames = count,
			fps = if count > 0 then count / frameSum else nil,
			meanFrameMs = if count > 0 then 1000 * frameSum / count else nil,
			p95FrameMs = percentile,
			maxFrameMs = if count > 0 then 1000 * maxFrame else nil,
			slowFrames = slowFrames,
			memorySamples = memoryCount,
			startMemoryMb = startMemory,
			endMemoryMb = endMemory,
			meanMemoryMb = if memoryCount > 0 then memorySum / memoryCount else nil,
			peakMemoryMb = peakMemory,
		}
		table.freeze(result)
		report = result
		if onComplete then
			task.defer(onComplete, result)
		end
	end

	local function update(now: number)
		if not onUpdate then
			return
		end
		local snapshot: Snapshot = {
			label = label,
			phase = if sampleStart then "sampling" elseif readyAt then "warmup" else "loading",
			fps = if windowFrames > 0 then windowFrames / windowSum else nil,
			frameMs = if windowFrames > 0 then 1000 * windowSum / windowFrames else nil,
			memoryMb = displayedMemory,
			loadSeconds = if readyAt then readyAt - startedAt else nil,
			sampleElapsedSeconds = if sampleStart then now - sampleStart else 0,
			sampleSeconds = sampleSeconds,
		}
		windowFrames, windowSum = 0, 0
		-- Callbacks may format text or update UI. Keep them out of PreRender.
		task.defer(function()
			if not finished and onUpdate then
				onUpdate(snapshot)
			end
		end)
	end

	local function markReady(): boolean
		if finished or readyAt then
			return false
		end
		readyAt = os.clock()
		update(readyAt)
		return true
	end

	if alreadyLoaded then
		if not manualReady then
			markReady()
		end
	else
		table.insert(connections, game.Loaded:Once(function()
			initialReplication = os.clock() - startedAt
			if not manualReady then
				markReady()
			end
		end))
	end

	table.insert(connections, RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if not readyAt then
			if now - startedAt >= readyTimeout then
				finish("ready_timeout")
				return
			end
		elseif not sampleStart and now - readyAt >= warmup then
			sampleStart = now
			displayedMemory = readMemory()
			sampleMemory(displayedMemory)
			nextUpdate = now + 1
			update(now)
			renderConnection = RunService.PreRender:Connect(function(deltaSeconds)
				if skipFirstFrame then
					skipFirstFrame = false
					return
				end
				if deltaSeconds <= 0 or deltaSeconds ~= deltaSeconds or deltaSeconds >= math.huge then
					return
				end
				if #frames >= MAX_FRAMES then
					return
				end
				frames[#frames + 1] = deltaSeconds
				frameSum += deltaSeconds
				windowFrames += 1
				windowSum += deltaSeconds
				maxFrame = math.max(maxFrame, deltaSeconds)
				if deltaSeconds > SLOW_FRAME_SECONDS then
					slowFrames += 1
				end
			end)
		end

		if sampleStart and (now - sampleStart >= sampleSeconds or #frames >= MAX_FRAMES) then
			finish(if #frames >= MAX_FRAMES then "frame_limit" else "complete")
		elseif now >= nextUpdate then
			nextUpdate = now + 1
			displayedMemory = readMemory()
			if sampleStart then
				sampleMemory(displayedMemory)
			end
			update(now)
		end
	end))
	update(startedAt)

	return {
		MarkReady = function()
			return manualReady and markReady()
		end,
		Cancel = function()
			finish("cancelled")
		end,
		GetReport = function()
			return report
		end,
	}
end

return table.freeze(Benchmark)
