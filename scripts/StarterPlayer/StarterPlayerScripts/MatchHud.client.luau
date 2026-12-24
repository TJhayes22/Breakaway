--!strict
-- MatchHud: a plain match HUD (docs/MATCH_PLAN.md stage 1). Display only: everything comes
-- from the attributes MatchServer keeps on ReplicatedStorage.Match. Styling comes later.
--   * Top center: score, period and clock, plus your team.
--   * Center banner: waiting message, faceoff countdown, GOAL! (with scorer and assists),
--     intermission, final score.
--   * Bottom: "REPLAY" tag with the scorer during the goal replay (docs/MATCH_PLAN.md §14).
--   * Shootout (docs/MATCH_PLAN.md §16): a tally under the scoreboard (● goal, ○ no goal per
--     attempt), the round and shooter, the attempt timer, and GOAL! / SAVE / MISS / TIME.
--   * Stats board (docs/MATCH_PLAN.md §9): each skater's goals, assists and points this match,
--     from ReplicatedStorage.Match.Stats. Shown while held during a match: Tab on keyboard,
--     the View/Back button (ButtonSelect) on a gamepad; on touch screens a "Stats" button
--     toggles it. Roblox's own Tab player list is off during a match, back while waiting.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Config)
local Levels = require(ReplicatedStorage.Levels)
local TeamSlots = require(ReplicatedStorage.TeamSlots)

local player = Players.LocalPlayer
local match = ReplicatedStorage:WaitForChild("Match")
local statsFolder = match:WaitForChild("Stats")
local skaterFolder = workspace:WaitForChild("Skaters")
local practice = ReplicatedStorage:WaitForChild("Practice") -- the practice rink has its own bar (PracticeHud)
local tutorial = ReplicatedStorage:WaitForChild("Tutorial") -- so does the tutorial (TutorialHud)

local HOME = Config.Match.TeamColors.Home
local AWAY = Config.Match.TeamColors.Away

local gui = Instance.new("ScreenGui")
gui.Name = "MatchHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 10 -- above the dev DebugOverlay text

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
local assistBanner = label("AssistBanner", gui, UDim2.new(1, 0, 0, 24), UDim2.new(0, 0, 0.3, 88), 18)
local replayTag = label("ReplayTag", gui, UDim2.new(1, 0, 0, 28), UDim2.new(0, 0, 0.84, 0), 22)
local replayAssists = label("ReplayAssists", gui, UDim2.new(1, 0, 0, 22), UDim2.new(0, 0, 0.84, 30), 16)
local soTally = label("ShootoutTally", gui, UDim2.fromOffset(440, 26), UDim2.new(0.5, -220, 0, 76), 20)
local soInfo = label("ShootoutInfo", gui, UDim2.fromOffset(440, 20), UDim2.new(0.5, -220, 0, 102), 15)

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

---------------------------------------------------------------------------------------------
-- Stats board: two team panels side by side, rebuilt a few times a second while open.

local PANEL_W, ROW_H = 310, 26
local statsBoard = Instance.new("Frame")
statsBoard.Name = "StatsBoard"
statsBoard.AnchorPoint = Vector2.new(0.5, 0)
statsBoard.Position = UDim2.new(0.5, 0, 0, 80)
statsBoard.Size = UDim2.fromOffset(2 * PANEL_W + 12, 0)
statsBoard.AutomaticSize = Enum.AutomaticSize.Y
statsBoard.BackgroundTransparency = 1
statsBoard.Visible = false
statsBoard.Parent = gui

local function teamPanel(team: string, x: number): Frame
	local panel = Instance.new("Frame")
	panel.Name = team
	panel.Position = UDim2.fromOffset(x, 0)
	panel.Size = UDim2.fromOffset(PANEL_W, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
	panel.BackgroundTransparency = 0.25
	panel.BorderSizePixel = 0
	panel.Parent = statsBoard
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel
	return panel
end
local panels: { [string]: Frame } = { Home = teamPanel("Home", 0), Away = teamPanel("Away", PANEL_W + 12) }

-- One row: name on the left, then the G / A / P columns.
local function row(parent: Instance, order: number, name: string, cols: { string }, color: Color3, bg: Color3?, size: number)
	local f = Instance.new("Frame")
	f.Name = "Row"
	f.LayoutOrder = order
	f.Size = UDim2.new(1, 0, 0, ROW_H)
	f.BackgroundColor3 = bg or Color3.new()
	f.BackgroundTransparency = if bg then 0 else 1
	f.BorderSizePixel = 0
	f.Parent = parent
	local n = label("Name", f, UDim2.new(1, -130, 1, 0), UDim2.fromOffset(10, 0), size)
	n.Text = name
	n.TextXAlignment = Enum.TextXAlignment.Left
	n.TextTruncate = Enum.TextTruncate.AtEnd
	n.TextColor3 = color
	for i, v in cols do
		local c = label("C" .. i, f, UDim2.fromOffset(40, ROW_H), UDim2.new(1, -130 + (i - 1) * 40, 0, 0), size)
		c.Text = v
		c.TextColor3 = color
	end
end

local function num(inst: Instance, name: string): number
	local v = inst:GetAttribute(name)
	return if typeof(v) == "number" then v else 0
end

local function rebuildBoard()
	local myKey = "u" .. player.UserId
	for team, panel in panels do
		for _, child in panel:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local score = num(match, if team == "Home" then "HomeScore" else "AwayScore")
		row(panel, 0, string.upper(team) .. "  " .. score, { "G", "A", "P" }, Color3.new(1, 1, 1), Config.Match.TeamColors[team], 18)
		local entries = {}
		for _, r in statsFolder:GetChildren() do
			if r:GetAttribute("Team") == team then
				table.insert(entries, r)
			end
		end
		local function pts(r: Instance): number
			return num(r, "Goals") + num(r, "Assists")
		end
		table.sort(entries, function(a, b)
			if pts(a) ~= pts(b) then
				return pts(a) > pts(b)
			end
			if num(a, "Goals") ~= num(b, "Goals") then
				return num(a, "Goals") > num(b, "Goals")
			end
			return tostring(a:GetAttribute("Name")) < tostring(b:GetAttribute("Name"))
		end)
		for i, r in entries do
			local left = r:GetAttribute("Left") == true
			local textColor = if left
				then Color3.fromRGB(130, 130, 130)
				elseif r.Name == myKey then Color3.fromRGB(255, 220, 90)
				else Color3.new(1, 1, 1)
			local name = tostring(r:GetAttribute("Name") or r.Name) .. (if left then " (left)" else "")
			local who = Players:GetPlayerByUserId(tonumber(r.Name:sub(2)) or 0)
			if who and r.Name:sub(1, 1) == "u" and who:GetAttribute("XP") and not who:GetAttribute("ProgressOff") then
				name = "Lv " .. Levels.fromXp(num(who, "XP")) .. "  " .. name
			end
			row(panel, i, name, { tostring(num(r, "Goals")), tostring(num(r, "Assists")), tostring(pts(r)) }, textColor, nil, 16)
		end
	end
end

-- Touch screens: a button beside the score toggles the board.
local statsButton = Instance.new("TextButton")
statsButton.Name = "StatsButton"
statsButton.AnchorPoint = Vector2.new(0.5, 0)
statsButton.Position = UDim2.new(0.5, 230, 0, 12)
statsButton.Size = UDim2.fromOffset(70, 40)
statsButton.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
statsButton.BackgroundTransparency = 0.35
statsButton.BorderSizePixel = 0
statsButton.TextColor3 = Color3.new(1, 1, 1)
statsButton.Font = Enum.Font.GothamBold
statsButton.TextSize = 16
statsButton.Text = "Stats"
statsButton.Visible = false
statsButton.Parent = gui

local held = false -- Tab or ButtonSelect held
local toggled = false -- touch button
local BOARD_KEYS = { [Enum.KeyCode.Tab] = true, [Enum.KeyCode.ButtonSelect] = true }
UserInputService.InputBegan:Connect(function(input)
	if BOARD_KEYS[input.KeyCode] and not UserInputService:GetFocusedTextBox() then
		held = true
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if BOARD_KEYS[input.KeyCode] then
		held = false
	end
end)
statsButton.Activated:Connect(function()
	toggled = not toggled
end)

-- Roblox's player list (also on Tab) is off during a match. SetCoreGuiEnabled can fail while
-- the CoreGui is still loading, so it's retried every frame until it works.
local playerListOn: boolean? = nil
local function setPlayerList(on: boolean)
	if playerListOn ~= on then
		local ok = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, on)
		if ok then
			playerListOn = on
		end
	end
end
local lastRebuild = -math.huge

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

	homeText.Text = "HOME  " .. home
	awayText.Text = away .. "  AWAY"
	local soPhase = attr("SOPhase") or ""
	local soHome, soAway = attr("SOHome") or "", attr("SOAway") or ""
	local inShootout = soPhase ~= "" or soHome ~= "" or soAway ~= ""
	clockText.Text = if state == "Waiting" then "--"
		elseif inShootout then "SO"
		else string.format("P%d  %s", period, clock(left))

	local me = mySkater()
	local team = me and me:GetAttribute("Team") :: string?
	local position = me and TeamSlots.Names[me:GetAttribute("Position") :: any]
	local practicing = practice:GetAttribute("On") == true or tutorial:GetAttribute("On") == true
	teamText.Text = if team and not practicing then "You: " .. string.upper(team) .. (if position then "  " .. position else "") else ""
	teamText.TextColor3 = if team == "Away" then AWAY elseif team == "Home" then Color3.fromRGB(120, 170, 255) else Color3.new(1, 1, 1)

	-- None of this shows in the lobby: the board over its window has the score (LobbyBoard).
	local onIce = player:GetAttribute("OnIce") == true
	local inMatch = state ~= "Waiting" and onIce
	board.Visible = onIce and not practicing
	setPlayerList(not inMatch)
	statsButton.Visible = inMatch and UserInputService.TouchEnabled
	if not inMatch then
		toggled = false
	end
	local showBoard = inMatch and (held or toggled)
	statsBoard.Visible = showBoard
	if showBoard and os.clock() - lastRebuild > 0.25 then
		lastRebuild = os.clock()
		rebuildBoard()
	end

	local big, small, assists, color = "", "", "", Color3.new(1, 1, 1)
	local tag, tagAssists = "", ""
	local info = ""
	if state == "Waiting" then
		small = "Waiting for players: a match starts with one skater on each team"
	elseif state == "Faceoff" then
		big = if left >= Config.Match.PeriodLength - 1e-3 then "PERIOD " .. period else "FACEOFF"
		small = if me and me:GetAttribute("TakesFaceoff") == true then "You take the faceoff: watch the puck" else ""
	elseif state == "Goal" then
		local team = attr("LastGoal") or ""
		local scorer = attr("LastScorer") or ""
		big = "GOAL!"
		small = string.upper(team)
			.. (if scorer ~= "" then ":  " .. scorer elseif attr("LastOwnGoal") then "  (own goal)" else "")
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
		big, small, assists, tag, tagAssists, info = "", "", "", "", "", ""
	end
	if showBoard then
		big, small, assists = "", "", "" -- the open board covers the center: hide the banners
	end
	-- Faceoff text goes up under the score, clear of the puck about to drop.
	local up = state == "Faceoff"
	banner.Position = if up then UDim2.fromOffset(0, 74) else UDim2.fromScale(0, 0.3)
	subBanner.Position = if up then UDim2.fromOffset(0, 124) else UDim2.new(0, 0, 0.3, 58)
	banner.TextSize = if up then 32 else 44
	subBanner.TextSize = if up then 18 else 22
	banner.Text = big
	replayTag.Text = if showBoard then "" else tag
	replayTag.TextColor3 = color
	replayAssists.Text = if showBoard then "" else tagAssists
	soTally.Text = if inShootout and onIce and not showBoard then "HOME  " .. dots(soHome) .. "      " .. dots(soAway) .. "  AWAY" else ""
	soInfo.Text = if showBoard then "" else info
	banner.TextColor3 = color
	subBanner.Text = small
	assistBanner.Text = assists
end)
