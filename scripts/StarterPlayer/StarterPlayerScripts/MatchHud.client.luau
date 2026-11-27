--!strict
-- MatchHud: a plain match HUD (docs/MATCH_PLAN.md stage 1). Display only: everything comes
-- from the attributes MatchServer keeps on ReplicatedStorage.Match. Styling comes later.
--   * Top center: score, period and clock, plus your team.
--   * Center banner: waiting message, faceoff countdown, GOAL!, intermission, final score.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")
local skaterFolder = workspace:WaitForChild("Skaters")

local HOME = Config.Match.TeamColors.Home
local AWAY = Config.Match.TeamColors.Away

local gui = Instance.new("ScreenGui")
gui.Name = "MatchHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true

local function label(name: string, parent: Instance, size: UDim2, pos: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	l.Font = Enum.Font.GothamBold
	l.TextSize = textSize
	l.Parent = parent
	return l
end

-- Scoreboard: [HOME 2] P2 1:34 [1 AWAY]
local board = Instance.new("Frame")
board.Name = "Scoreboard"
board.AnchorPoint = Vector2.new(0.5, 0)
board.Position = UDim2.new(0.5, 0, 0, 12)
board.Size = UDim2.fromOffset(360, 40)
board.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
board.BackgroundTransparency = 0.35
board.BorderSizePixel = 0
board.Parent = gui

local homeBox = Instance.new("Frame")
homeBox.Size = UDim2.new(0, 120, 1, 0)
homeBox.BackgroundColor3 = HOME
homeBox.BorderSizePixel = 0
homeBox.Parent = board
local homeText = label("Home", homeBox, UDim2.fromScale(1, 1), UDim2.new(), 20)

local awayBox = Instance.new("Frame")
awayBox.AnchorPoint = Vector2.new(1, 0)
awayBox.Position = UDim2.fromScale(1, 0)
awayBox.Size = UDim2.new(0, 120, 1, 0)
awayBox.BackgroundColor3 = AWAY
awayBox.BorderSizePixel = 0
awayBox.Parent = board
local awayText = label("Away", awayBox, UDim2.fromScale(1, 1), UDim2.new(), 20)

local clockText = label("Clock", board, UDim2.new(0, 120, 1, 0), UDim2.fromOffset(120, 0), 20)

local teamText = label("YourTeam", gui, UDim2.fromOffset(360, 20), UDim2.new(0.5, -180, 0, 54), 14)

local banner = label("Banner", gui, UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 0.3, 0), 44)
local subBanner = label("SubBanner", gui, UDim2.new(1, 0, 0, 30), UDim2.new(0, 0, 0.3, 58), 22)

gui.Parent = player:WaitForChild("PlayerGui")

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds - 1e-3))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function myTeam(): string?
	for _, m in skaterFolder:GetChildren() do
		if m:GetAttribute("UserId") == player.UserId then
			return m:GetAttribute("Team") :: string?
		end
	end
	return nil
end

local function attr(name: string): any
	return match:GetAttribute(name)
end

RunService.RenderStepped:Connect(function()
	local t = workspace:GetServerTimeNow()
	local state = attr("State") or "Waiting"
	local home, away = attr("HomeScore") or 0, attr("AwayScore") or 0
	local period = attr("Period") or 0
	local clockEndsAt = attr("ClockEndsAt") or 0
	local left = if clockEndsAt > 0 then clockEndsAt - t else (attr("ClockLeft") or 0)
	local stateLeft = math.max(0, (attr("StateEndsAt") or 0) - t)

	homeText.Text = "HOME  " .. home
	awayText.Text = away .. "  AWAY"
	clockText.Text = if state == "Waiting" then "--" else string.format("P%d  %s", period, clock(left))

	local team = myTeam()
	teamText.Text = if team then "You: " .. string.upper(team) else ""
	teamText.TextColor3 = if team == "Away" then AWAY elseif team == "Home" then Color3.fromRGB(120, 170, 255) else Color3.new(1, 1, 1)

	local big, small, color = "", "", Color3.new(1, 1, 1)
	if state == "Waiting" then
		small = "Waiting for players: a match starts with one skater on each team"
	elseif state == "Faceoff" then
		big = tostring(math.max(1, math.ceil(stateLeft - 1e-3)))
		small = if left >= Config.Match.PeriodLength - 1e-3 then "Period " .. period else "Faceoff"
	elseif state == "Goal" then
		local scorer = attr("LastGoal") or ""
		big = "GOAL!"
		small = string.upper(scorer)
		color = if scorer == "Away" then AWAY else Color3.fromRGB(120, 170, 255)
	elseif state == "Intermission" then
		big = "End of period " .. period
		small = string.format("Period %d starts in %d", period + 1, math.ceil(stateLeft - 1e-3))
	elseif state == "End" then
		local winner = attr("Winner") or ""
		big = if winner == "Tie" then "TIE" else string.upper(winner) .. " WINS"
		small = string.format("Final  %d - %d", home, away)
		color = if winner == "Away" then AWAY elseif winner == "Home" then Color3.fromRGB(120, 170, 255) else color
	end
	banner.Text = big
	banner.TextColor3 = color
	subBanner.Text = small
end)
