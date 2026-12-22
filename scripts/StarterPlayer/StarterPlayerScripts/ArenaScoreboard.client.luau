--!strict
-- ArenaScoreboard: runs the two scoreboards on the end walls (built by ServerStorage.ArenaBuilder,
-- docs/RINK_LOOK_PLAN.md stage 4b). Display only, from the same ReplicatedStorage.Match
-- attributes as MatchHud, so the two always agree.
--   * Score, clock and period. Waiting for players: dashes on the clock.
--   * After a goal, that team's score blinks until the replay starts.
--   * Shootout: the clock is the attempt timer and "PERIOD" becomes "ROUND".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local match = ReplicatedStorage:WaitForChild("Match")
local arena = workspace:WaitForChild("Arena", 30)
if not arena then
	return -- no building in this place
end

local OFF = Color3.fromRGB(34, 30, 30)
local BLINK = 0.25 -- s on, s off
local SEGMENTS: { [string]: string } = {
	["0"] = "ABCDEF", ["1"] = "BC", ["2"] = "ABGED", ["3"] = "ABGCD", ["4"] = "FGBC",
	["5"] = "AFGCD", ["6"] = "AFGECD", ["7"] = "ABC", ["8"] = "ABCDEFG", ["9"] = "ABCDFG",
	["-"] = "G", [" "] = "",
}

local screens: { Instance } = {}
local shown: { [Instance]: string } = {} -- what each digit or label shows now

local function addScreen(inst: Instance)
	if inst.Name == "Scoreboard" then
		local gui = inst:WaitForChild("SurfaceGui", 10)
		if gui then
			table.insert(screens, gui)
		end
	end
end
for _, inst in arena:GetChildren() do
	task.spawn(addScreen, inst)
end
arena.ChildAdded:Connect(addScreen)

local function setDigit(name: string, char: string)
	for _, gui in screens do
		local d = gui:FindFirstChild(name)
		if d and shown[d] ~= char then
			shown[d] = char
			local lit = d:GetAttribute("Lit") :: Color3
			local on = SEGMENTS[char] or ""
			for _, bar in d:GetChildren() do
				if bar:IsA("Frame") then
					bar.BackgroundColor3 = if on:find(bar.Name, 1, true) then lit else OFF
				end
			end
		end
	end
end

local function setLabel(name: string, text: string)
	for _, gui in screens do
		local l = gui:FindFirstChild(name)
		if l and l:IsA("TextLabel") and shown[l] ~= text then
			shown[l] = text
			l.Text = text
		end
	end
end

local function number(name: string): number
	local v = match:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

RunService.Heartbeat:Connect(function()
	local t = workspace:GetServerTimeNow()
	local state = match:GetAttribute("State") or "Waiting"

	local blinkOff = state == "Goal" and (t / BLINK) % 2 >= 1
	for _, team in { "Home", "Away" } do
		local text = string.format("%2d", math.min(number(team .. "Score"), 99))
		if blinkOff and match:GetAttribute("LastGoal") == team then
			text = "  "
		end
		setDigit(team .. "1", text:sub(1, 1))
		setDigit(team .. "2", text:sub(2, 2))
	end

	local shootout = state == "Shootout"
	local left: number
	if shootout then
		left = if match:GetAttribute("SOPhase") == "Attempt" then number("StateEndsAt") - t else 0
	else
		local endsAt = number("ClockEndsAt")
		left = if endsAt > 0 then endsAt - t else number("ClockLeft")
	end
	local sec = math.clamp(math.ceil(left - 1e-3), 0, 599)
	local clock = if state == "Waiting" then "---" else string.format("%d%02d", sec // 60, sec % 60)
	for i = 1, 3 do
		setDigit("Clock" .. i, clock:sub(i, i))
	end

	setLabel("PeriodName", if shootout then "ROUND" else "PERIOD")
	local n = if shootout then number("SORound") else number("Period")
	setDigit("Period", if state == "Waiting" then "-" else tostring(n % 10))
end)
