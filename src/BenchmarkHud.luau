--!strict
-- Optional client HUD. It draws a fixed number of UI objects and has no frame connection.
local Benchmark = require(script.Parent:WaitForChild("PerformanceBenchmark"))
type Snapshot = Benchmark.Snapshot
type Report = Benchmark.Report

local INK = Color3.fromRGB(9, 23, 21)
local LIGHT = Color3.fromRGB(229, 248, 238)
local MUTED = Color3.fromRGB(170, 197, 184)
local MINT = Color3.fromRGB(129, 244, 180)
local AMBER = Color3.fromRGB(255, 207, 142)
local POINTS = 24

local Hud = {}

local function rounded(gui: GuiObject, radius: number)
	local corners = Instance.new("UICorner")
	corners.CornerRadius = UDim.new(0, radius)
	corners.Parent = gui
end

local function label(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	width: UDim2,
	height: number,
	size: number,
	bold: boolean,
	color: Color3
): TextLabel
	local node = Instance.new("TextLabel")
	node.Name = name
	node.Position = UDim2.fromOffset(x, y)
	node.Size = UDim2.new(width.X.Scale, width.X.Offset, 0, height)
	node.BackgroundTransparency = 1
	node.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
	node.TextSize = size
	node.TextColor3 = color
	node.TextXAlignment = Enum.TextXAlignment.Left
	node.TextTruncate = Enum.TextTruncate.AtEnd
	node.Text = ""
	node.Parent = parent
	return node
end

local function formatted(value: number?, format: string): string
	return if value == nil then "—" else string.format(format, value)
end

local function comparison(
	name: string,
	before: number?,
	after: number?,
	unit: string,
	digits: number
): string
	if before == nil or after == nil then
		return name .. "  —"
	end
	local format = "%." .. digits .. "f"
	return ("%s  %s → %s %s"):format(name, formatted(before, format), formatted(after, format), unit)
end

function Hud.mount(playerGui: PlayerGui, baseline: Report?)
	local gui = Instance.new("ScreenGui")
	gui.Name = "PerformanceBenchmarkHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ClipToDeviceSafeArea = true

	local card = Instance.new("Frame")
	card.Name = "Performance"
	card.Position = UDim2.fromOffset(10, 8)
	card.Size = UDim2.new(1, -20, 0, 164)
	card.BackgroundColor3 = INK
	card.BackgroundTransparency = 0.14
	card.BorderSizePixel = 0
	rounded(card, 13)
	local maxWidth = Instance.new("UISizeConstraint")
	maxWidth.MaxSize = Vector2.new(318, 1000)
	maxWidth.Parent = card
	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(131, 224, 179)
	border.Transparency = 0.67
	border.Thickness = 1
	border.Parent = card
	local sheen = Instance.new("UIGradient")
	sheen.Color = ColorSequence.new(Color3.fromRGB(219, 255, 235), Color3.fromRGB(154, 189, 174))
	sheen.Rotation = 125
	sheen.Parent = card
	card.Parent = gui

	local title = label(card, "Title", 13, 9, UDim2.new(1, -104, 0, 0), 16, 11, true, MINT)
	title.Text = "ROBLOX PERFORMANCE"
	local status = label(card, "Status", 13, 26, UDim2.new(1, -104, 0, 0), 15, 11, false, MUTED)

	local toggle = Instance.new("TextButton")
	toggle.Name = "ToggleDetails"
	toggle.AnchorPoint = Vector2.new(1, 0)
	toggle.Position = UDim2.new(1, -10, 0, 8)
	toggle.Size = UDim2.fromOffset(78, 33)
	toggle.BackgroundColor3 = Color3.fromRGB(31, 65, 53)
	toggle.BackgroundTransparency = 0.26
	toggle.BorderSizePixel = 0
	toggle.Text = "Details +"
	toggle.Font = Enum.Font.GothamMedium
	toggle.TextColor3 = LIGHT
	toggle.TextSize = 12
	rounded(toggle, 7)
	toggle.Parent = card

	local fps = label(card, "FPS", 13, 42, UDim2.fromOffset(93, 0), 44, 37, true, LIGHT)
	local fpsUnit = label(card, "FPSUnit", 83, 61, UDim2.fromOffset(27, 0), 18, 11, true, MINT)
	fpsUnit.Text = "FPS"
	local memoryLabel = label(card, "MemoryLabel", 120, 47, UDim2.fromOffset(67, 0), 18, 12, false, MUTED)
	memoryLabel.Text = "Memory"
	local loadLabel = label(card, "LoadLabel", 120, 64, UDim2.fromOffset(67, 0), 18, 12, false, MUTED)
	loadLabel.Text = "Load"
	local memoryValue = label(card, "Memory", 186, 47, UDim2.new(1, -199, 0, 0), 18, 12, true, LIGHT)
	local loadValue = label(card, "Load", 186, 64, UDim2.new(1, -199, 0, 0), 18, 12, true, LIGHT)
	memoryValue.TextXAlignment = Enum.TextXAlignment.Right
	loadValue.TextXAlignment = Enum.TextXAlignment.Right
	local chart = Instance.new("Frame")
	chart.Name = "FrameTimeChart"
	chart.Position = UDim2.fromOffset(13, 106)
	chart.Size = UDim2.new(1, -26, 0, 45)
	chart.BackgroundColor3 = Color3.fromRGB(19, 51, 42)
	chart.BackgroundTransparency = 0.45
	chart.BorderSizePixel = 0
	chart.ClipsDescendants = true
	rounded(chart, 5)
	chart.Parent = card
	local chartTitle = label(card, "FrameTime", 13, 88, UDim2.new(1, -26, 0, 0), 16, 11, true, MUTED)
	local chartScale = label(card, "FrameTimeScale", 13, 88, UDim2.new(1, -26, 0, 0), 16, 10, false, MUTED)
	chartScale.TextXAlignment = Enum.TextXAlignment.Right
	local guide = Instance.new("Frame")
	guide.Name = "Guide60Fps"
	guide.BackgroundColor3 = MINT
	guide.BackgroundTransparency = 0.75
	guide.BorderSizePixel = 0
	guide.Size = UDim2.new(1, 0, 0, 1)
	guide.Parent = chart

	local segments: {Frame} = {}
	for i = 1, POINTS - 1 do
		local line = Instance.new("Frame")
		line.Name = "Segment" .. i
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = MINT
		line.Visible = false
		line.Parent = chart
		segments[i] = line
	end

	local details = label(card, "Details", 13, 159, UDim2.new(1, -26, 0, 0), 100, 13, false, LIGHT)
	details.TextWrapped = true
	details.LineHeight = 1.18
	details.TextTruncate = Enum.TextTruncate.None
	details.TextYAlignment = Enum.TextYAlignment.Top
	details.Visible = false
	local detailOpen = false
	local toggleConnection = toggle.Activated:Connect(function()
		detailOpen = not detailOpen
		details.Visible = detailOpen
		toggle.Text = if detailOpen then "Details −" else "Details +"
		card.Size = UDim2.new(1, -20, 0, if detailOpen then 269 else 164)
	end)

	local history: {number} = {}
	local frozen = false
	local function drawGraph()
		local peak = 33.333
		for _, sample in history do
			peak = math.max(peak, sample)
		end
		local scale = math.ceil(peak / 10) * 10
		local size = chart.AbsoluteSize
		local columns = if frozen then math.max(1, #history - 1) else POINTS - 1
		local step = (size.X - 8) / columns
		local height = math.max(1, size.Y - 8)
		chartScale.Text = ("%d ms"):format(scale)
		guide.Position = UDim2.fromOffset(0, 4 + height * (1 - 16.667 / scale))
		for i, line in segments do
			if i >= #history or step <= 0 then
				line.Visible = false
				continue
			end
			local first, second = history[i], history[i + 1]
			local dy = height * (first - second) / scale
			line.Size = UDim2.fromOffset(math.sqrt(step * step + dy * dy) + 1, 2)
			line.Position = UDim2.fromOffset(4 + (i - 0.5) * step, 4 + height * (1 - (first + second) / (2 * scale)))
			line.Rotation = math.deg(math.atan2(dy, step))
			line.BackgroundColor3 = if math.max(first, second) > 33.333 then AMBER else MINT
			line.Visible = true
		end
	end

	local resizeConnection = chart:GetPropertyChangedSignal("AbsoluteSize"):Connect(drawGraph)
	local destroyingConnection = gui.Destroying:Once(function()
		toggleConnection:Disconnect()
		resizeConnection:Disconnect()
	end)
	gui.Parent = playerGui

	local function showMetrics(rate: number?, memory: number?, loadSeconds: number?)
		fps.Text = formatted(rate, "%.0f")
		memoryValue.Text = formatted(memory, "%.1f MB")
		loadValue.Text = formatted(loadSeconds, "%.2f s")
	end

	local function update(sample: Snapshot)
		if not gui.Parent then
			return
		end
		showMetrics(sample.fps, sample.memoryMb, sample.loadSeconds)
		if sample.phase == "sampling" then
			status.Text = ("%s  /  %.0f of %.0f s"):format(sample.label, sample.sampleElapsedSeconds, sample.sampleSeconds)
		else
			status.Text = sample.label .. (if sample.phase == "warmup" then "  /  warmup" else "  /  loading")
		end
		chartTitle.Text = "Frame time  ·  " .. formatted(sample.frameMs, "%.1f ms")
		details.Text = "FPS · rendered frames per second\n"
			.. "Frame time · lower is smoother\n"
			.. "Memory · Roblox session total, sampled\n"
			.. "Load · until the chosen ready milestone\n"
			.. "Graph guide · 16.7 ms (60 FPS)"
		if sample.frameMs then
			if #history == POINTS then
				table.remove(history, 1)
			end
			table.insert(history, sample.frameMs)
			drawGraph()
		end
	end

	local function complete(report: Report)
		if not gui.Parent then
			return
		end
		showMetrics(report.fps, report.peakMemoryMb, report.loadSeconds)
		memoryLabel.Text = "Peak mem."
		frozen = true
		drawGraph()
		status.Text = report.label .. (if report.status == "complete" then "  /  complete" else "  /  " .. report.status)
		chartTitle.Text = "Frame time p95  ·  " .. formatted(report.p95FrameMs, "%.1f ms")
		if baseline and baseline.status == "complete" and report.status == "complete"
			and baseline.schemaVersion == report.schemaVersion and baseline.loadMode == report.loadMode
			and baseline.warmupSeconds == report.warmupSeconds
			and baseline.requestedSampleSeconds == report.requestedSampleSeconds
			and baseline.alreadyLoadedAtStart == report.alreadyLoadedAtStart
		then
			details.Text = "BEFORE → AFTER\n"
				.. comparison("FPS", baseline.fps, report.fps, "FPS", 1) .. "\n"
				.. comparison("Frame p95", baseline.p95FrameMs, report.p95FrameMs, "ms", 1) .. "\n"
				.. comparison("Peak memory", baseline.peakMemoryMb, report.peakMemoryMb, "MB", 1) .. "\n"
				.. comparison("Load", baseline.loadSeconds, report.loadSeconds, "s", 2)
		else
			details.Text = ("Samples  %d frames / %d memory reads\n"):format(report.frames, report.memorySamples)
				.. "Peak observed memory  " .. formatted(report.peakMemoryMb, "%.1f MB") .. "\n"
				.. "Frame p95  " .. formatted(report.p95FrameMs, "%.1f ms") .. " (lower is better)\n"
				.. "Load  " .. formatted(report.loadSeconds, "%.2f s")
				.. (if baseline then "\nBaseline settings differ or capture is incomplete." else "\nJSON report is in Studio Output.")
		end
	end

	return {
		Update = update,
		Complete = complete,
		Destroy = function()
			if gui.Parent then
				destroyingConnection:Disconnect()
				toggleConnection:Disconnect()
				resizeConnection:Disconnect()
				gui:Destroy()
			end
		end,
	}
end

return table.freeze(Hud)
