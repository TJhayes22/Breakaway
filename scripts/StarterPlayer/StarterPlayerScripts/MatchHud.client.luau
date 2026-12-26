--!strict
-- MatchHud: a plain match HUD (docs/MATCH_PLAN.md stage 1). Display only: everything comes
-- from the attributes MatchServer keeps on ReplicatedStorage.Match. Styling comes later.
--   * Top center: score, period and clock, plus your team.
--   * Center banner: waiting message, faceoff countdown, GOAL! (with scorer and assists),
--     intermission, final score.
--   * Bottom: "REPLAY" tag with the scorer during the goal replay (docs/MATCH_PLAN.md §14).
--   * Shootout (docs/MATCH_PLAN.md §16): a tally under the scoreboard (● goal, ○ no goal per
--     attempt), the round and shooter, the attempt timer, and GOAL! / SAVE / MISS / TIME.
--   * On touch screens a PLAYERS button opens the player list (PlayerList).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Kit = require(script.Parent:WaitForChild("Kit"))
local TopRow = require(script.Parent:WaitForChild("TopRow"))

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")
local skaterFolder = workspace:WaitForChild("Skaters")
local practice = ReplicatedStorage:WaitForChild("Practice") -- the practice rink has its own bar (PracticeHud)
local tutorial = ReplicatedStorage:WaitForChild("Tutorial") -- so does the tutorial (TutorialHud)

local AWAY = Kit.GlowRed -- text over the game
local PLATE = { Home = Kit.Blue, Away = Kit.Red }

local gui = Kit.screenGui("MatchHud", 10) -- above the dev DebugOverlay text

local function label(name: string, parent: Instance, size: UDim2, pos: UDim2, textSize: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	l.FontFace = if textSize >= 30 then Kit.TitleFont else Kit.BodyFont
	l.TextSize = textSize
	l.Parent = parent
	return l
end

-- Scoreboard: [HOME 2] P2 1:34 [1 AWAY]
local board = Kit.group(gui, "Scoreboard", 0, 0, 436, 46)
Kit.fit(board, 0.56, 1.2) -- small enough to fit between the round buttons and LOBBY on phones
TopRow.seat(board, 12)
local middle = Kit.plate(board, "Middle", 138, 0, 160, 46, Kit.Ink, { slant = 14 })
local clockText = Kit.title(middle, "Clock", "", 17, 0, 11, 160, Kit.White, Kit.Middle)
local function side(team: string, x: number): TextLabel
	local plate = Kit.plate(board, team, x, 0, 148, 46, PLATE[team], { slant = 14 })
	local home = team == "Home"
	Kit.title(plate, "Name", string.upper(team), 14, if home then 22 else 60, 12, 70, Kit.White, if home then Kit.Left else Kit.Right)
	return Kit.title(plate, "Score", "", 24, if home then 88 else 14, 7, 46, Kit.White, Kit.Middle)
end
local homeText, awayText = side("Home", 0), side("Away", 288)

local banner = label("Banner", gui, UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 0.3, 0), 44)
local subBanner = label("SubBanner", gui, UDim2.new(1, 0, 0, 30), UDim2.new(0, 0, 0.3, 58), 22)
local assistBanner = label("AssistBanner", gui, UDim2.new(1, 0, 0, 24), UDim2.new(0, 0, 0.3, 88), 18)
local replayTag = label("ReplayTag", gui, UDim2.new(1, 0, 0, 28), UDim2.new(0, 0, 0.84, 0), 22)
local replayAssists = label("ReplayAssists", gui, UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0.84, 30), 16)
local soTally = label("ShootoutTally", gui, UDim2.fromOffset(440, 26), UDim2.new(0.5, -220, 0, 76), 20)
local soInfo = label("ShootoutInfo", gui, UDim2.fromOffset(440, 20), UDim2.new(0.5, -220, 0, 102), 15)

-- After a goal: only "NAME SCORED!" in light, high up, so the goal effect at the net stays in
-- view (user, 2026-12-24). It fades in, floats and breathes a little.
local goalText = Kit.glow(gui, "GoalText", 38)
goalText.frame.Visible = false
Kit.fit(goalText.frame, 0.6, 1.2)
goalText.frame.AnchorPoint = Vector2.new(0.5, 0)
goalText.frame.Size = UDim2.fromOffset(1400, 48)
local goalSince = 0
local GOAL_Y, GOAL_IN = 92, 0.35

-- Shootout marks ("G" goal, "X" no goal per attempt) as dots.
local function dots(marks: string): string
	if marks == "" then
		return "-"
	end
	local out = {}
	for i = 1, #marks do
		out[i] = if marks:sub(i, i) == "G" then "●" else "○"
	end
	return table.concat(out, " ")
end

local RESULT_TEXT = { Goal = "GOAL!", Save = "SAVE", Miss = "MISS", Time = "TIME" }

-- Touch screens: a button under LOBBY opens and closes the player list (PlayerList).
local statsButton = Kit.button(gui, "StatsButton", "PLAYERS", 15, 0, 0, 158, 44, Kit.White, { cut = 10, edge = Kit.Line }, Kit.Ink)
statsButton.AnchorPoint = Vector2.new(1, 0)
local statsScale = Kit.fit(statsButton, 0.7, 1.2) -- as LOBBY's (LobbyController)
local function underLobby()
	statsButton.Position = UDim2.new(1, -16, 0, 12 + 52 * statsScale.Scale)
end
statsScale:GetPropertyChangedSignal("Scale"):Connect(underLobby)
underLobby()
statsButton.Visible = false

statsButton.Activated:Connect(function()
	player:SetAttribute("ListOpen", player:GetAttribute("ListOpen") ~= true)
end)

gui.Parent = player:WaitForChild("PlayerGui")

local function clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds - 1e-3))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function mySkater(): Instance?
	for _, m in skaterFolder:GetChildren() do
		if m:GetAttribute("UserId") == player.UserId then
			return m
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

	homeText.Text, awayText.Text = tostring(home), tostring(away)
	local soPhase = attr("SOPhase") or ""
	local soHome, soAway = attr("SOHome") or "", attr("SOAway") or ""
	local inShootout = soPhase ~= "" or soHome ~= "" or soAway ~= ""
	clockText.Text = if state == "Waiting" then "--"
		elseif inShootout then "SO"
		else string.format("P%d  %s", period, clock(left))

	local me = mySkater()
	local practicing = practice:GetAttribute("On") == true or tutorial:GetAttribute("On") == true
	-- None of this shows in the lobby: the board over its window has the score (LobbyBoard).
	local onIce = player:GetAttribute("OnIce") == true
	local inMatch = state ~= "Waiting" and onIce
	board.Visible = onIce and not practicing
	statsButton.Visible = inMatch and UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if not inMatch and player:GetAttribute("ListOpen") then
		player:SetAttribute("ListOpen", false)
	end

	local big, small, assists, color = "", "", "", Color3.new(1, 1, 1)
	local tag, tagAssists = "", ""
	local info = ""
	local goal = ""
	if state == "Waiting" then
		small = "Waiting for players: a match starts with one skater on each team"
	elseif state == "Faceoff" then
		big = if left >= Config.Match.PeriodLength - 1e-3 then "PERIOD " .. period else "FACEOFF"
		small = if me and me:GetAttribute("TakesFaceoff") == true then "You take the faceoff: watch the puck" else ""
	elseif state == "Goal" then
		local team = attr("LastGoal") or ""
		local scorer = attr("LastScorer") or ""
		goal = if scorer ~= "" then string.upper(scorer) .. " SCORED!"
			elseif attr("LastOwnGoal") then "OWN GOAL!"
			else string.upper(team) .. " SCORED!"
		local a1, a2 = attr("LastAssist1") or "", attr("LastAssist2") or ""
		if a1 ~= "" then
			assists = "Assist: " .. a1 .. (if a2 ~= "" then ", " .. a2 else "")
		end
		color = if team == "Away" then AWAY else Color3.fromRGB(120, 170, 255)
	elseif state == "Replay" then
		-- The center stays clear for the replay; the goal goes on a tag at the bottom.
		local team = attr("LastGoal") or ""
		local scorer = attr("LastScorer") or ""
		tag = "REPLAY   " .. string.upper(team) .. " GOAL"
			.. (if scorer ~= "" then ":  " .. scorer elseif attr("LastOwnGoal") then "  (own goal)" else "")
		local a1, a2 = attr("LastAssist1") or "", attr("LastAssist2") or ""
		if a1 ~= "" then
			tagAssists = "Assist: " .. a1 .. (if a2 ~= "" then ", " .. a2 else "")
		end
		color = if team == "Away" then AWAY else Color3.fromRGB(120, 170, 255)
	elseif state == "Intermission" then
		big = "End of period " .. period
		small = string.format("Period %d starts in %d", period + 1, math.ceil(stateLeft - 1e-3))
	elseif state == "Shootout" then
		local soTeam = attr("SOTeam") or ""
		local shooter = string.upper(soTeam) .. ":  " .. (attr("SOShooter") or "")
		local teamColor = if soTeam == "Away" then AWAY else Color3.fromRGB(120, 170, 255)
		info = string.format("Round %d   %s", attr("SORound") or 1, shooter)
		if soPhase == "Setup" then
			big = tostring(math.max(1, math.ceil(stateLeft - 1e-3)))
			small = shooter
			color = teamColor
		elseif soPhase == "Attempt" then
			-- The center stays clear for the shooter; the timer goes on the info line.
			info ..= string.format("   %d", math.ceil(stateLeft - 1e-3))
		elseif soPhase == "Result" then
			local result = attr("SOResult") or ""
			big = RESULT_TEXT[result] or ""
			small = shooter
			color = if result == "Goal" then teamColor else Color3.new(1, 1, 1)
		end
	elseif state == "End" then
		local winner = attr("Winner") or ""
		big = if winner == "Tie" then "TIE" else string.upper(winner) .. " WINS"
		small = string.format("Final  %d - %d", home, away) .. (if attr("ShootoutWin") then " (SO)" else "")
		color = if winner == "Away" then AWAY elseif winner == "Home" then Color3.fromRGB(120, 170, 255) else color
	end
	if not onIce or practicing then
		big, small, assists, tag, tagAssists, info, goal = "", "", "", "", "", "", ""
	end
	-- Faceoff text goes up under the score, clear of the puck about to drop.
	local up = state == "Faceoff"
	banner.Position = if up then UDim2.fromOffset(0, 74) else UDim2.fromScale(0, 0.3)
	subBanner.Position = if up then UDim2.fromOffset(0, 124) else UDim2.new(0, 0, 0.3, 58)
	banner.TextSize = if up then 28 else 38
	subBanner.TextSize = if up then 18 else 22
	banner.Text = big
	replayTag.Text = tag
	replayTag.TextColor3 = color
	replayAssists.Text = tagAssists
	soTally.Text = if inShootout and onIce then "HOME  " .. dots(soHome) .. "      " .. dots(soAway) .. "  AWAY" else ""
	soInfo.Text = info
	banner.TextColor3 = color
	subBanner.Text = small
	assistBanner.Text = assists
	assistBanner.Position = if state == "Goal" then UDim2.fromOffset(0, 146) else UDim2.new(0, 0, 0.3, 88)
	if goal == "" then
		goalText.frame.Visible = false
	else
		if not goalText.frame.Visible then
			goalText.frame.Visible = true
			goalSince = os.clock()
			goalText.set(goal, if attr("LastGoal") == "Away" then Kit.GlowRed else Kit.GlowBlue)
		end
		local t = os.clock() - goalSince
		goalText.frame.Position = UDim2.new(0.5, 0, 0, GOAL_Y + 3 * math.sin(t * 2.4))
		goalText.fade(math.max(0, 1 - t / GOAL_IN), 0.15 + 0.15 * math.sin(t * 5))
	end
end)
