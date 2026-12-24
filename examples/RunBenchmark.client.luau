--!strict
-- Keep this LocalScript and both ModuleScripts together in ReplicatedFirst.
local Benchmark = require(script.Parent:WaitForChild("PerformanceBenchmark"))
local Hud = require(script.Parent:WaitForChild("BenchmarkHud"))
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local function attributeNumber(key: string, fallback: number): number
	local value = script:GetAttribute(key)
	return if typeof(value) == "number" then value else fallback
end

local function readBaseline(): Benchmark.Report?
	local value = script:GetAttribute("BaselineJSON")
	if typeof(value) ~= "string" or value == "" then
		return nil
	end
	local json = (value:gsub("^ROBLOX_PERF_REPORT%s+", ""))
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok or typeof(decoded) ~= "table" or decoded.schemaVersion ~= 1 then
		warn("[PerformanceBenchmark] BaselineJSON must contain a version 1 benchmark report")
		return nil
	end
	for _, key in {"fps", "p95FrameMs", "peakMemoryMb", "loadSeconds"} do
		local item = decoded[key]
		if item ~= nil and (typeof(item) ~= "number" or item < 0 or item >= math.huge or item ~= item) then
			warn("[PerformanceBenchmark] BaselineJSON contains an invalid metric")
			return nil
		end
	end
	return decoded :: Benchmark.Report
end

local runLabel = script:GetAttribute("RunLabel")
local hud: ReturnType<typeof(Hud.mount)>? = nil
local latest: Benchmark.Snapshot? = nil
local result: Benchmark.Report? = nil

local session = Benchmark.start({
	label = if typeof(runLabel) == "string" and runLabel ~= "" then runLabel else "baseline",
	warmupSeconds = attributeNumber("WarmupSeconds", 3),
	sampleSeconds = attributeNumber("SampleSeconds", 15),
}, function(snapshot)
	latest = snapshot
	if hud then
		hud.Update(snapshot)
	end
end, function(report)
	result = report
	if hud then
		hud.Complete(report)
	end
	print("ROBLOX_PERF_REPORT " .. HttpService:JSONEncode(report))
end)

task.defer(function()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", 15)
	if not playerGui or not playerGui:IsA("PlayerGui") or not script.Parent then
		return
	end
	hud = Hud.mount(playerGui, readBaseline())
	if result then
		hud.Complete(result)
	elseif latest then
		hud.Update(latest)
	end
end)

script.Destroying:Once(function()
	session.Cancel()
	if hud then
		hud.Destroy()
		hud = nil
	end
end)
