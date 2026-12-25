--!strict
-- PlayerList (client only): who's here, in place of Roblox's own list (docs/STATS_PLAN.md §3): HOME,
-- AWAY and the lobby, each with ping, this match's goals and assists, and their overall.
--   * In the lobby it's there unless folded away (Tab, "List" in Settings, or the PLAYERS button). On small screens
--     it starts folded.
--   * On the ice only while Tab (or Select on a gamepad) is held, or after STATS on a touch screen
--     (player attribute ListOpen, MatchHud).
--   * Clicking someone opens their stats (StatsScreen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Stats = require(ReplicatedStorage.Stats)
local HeadIcon = require(script.Parent:WaitForChild("HeadIcon"))
local Kit = require(script.Parent:WaitForChild("Kit"))
local Screens = require(script.Parent:WaitForChild("Screens"))
local Settings = require(script.Parent:WaitForChild("Settings"))
local StatsScreen = require(script.Parent:WaitForChild("StatsScreen"))

local W, HEAD_H, ROW_H, GAP = 372, 34, 40, 4
local EVERY = 0.25 -- s
local LOBBY_Y, ICE_Y = 66, 136 -- under LOBBY and MOUSE on the ice
local COLUMNS = { Ping = 218, G = 264, A = 294, Ovr = 342 } -- their middles
local PING = { { 90, Color3.fromRGB(70, 225, 130) }, { 170, Color3.fromRGB(255, 190, 70) }, { math.huge, Color3.fromRGB(255, 100, 105) } }

local player = Players.LocalPlayer
local statsFolder = ReplicatedStorage:WaitForChild("Match"):WaitForChild("Stats")
local skaters = workspace:WaitForChild("Skaters")

local gui = Kit.screenGui("PlayerList", 12)
gui.Parent = player:WaitForChild("PlayerGui")
local box = Kit.group(gui, "Box", 0, 0, W, 10)
box.AnchorPoint = Vector2.new(1, 0)
local scale = Kit.fit(box, 0.55, 1.1)

local fold = Kit.button(box, "Fold", "PLAYERS", 13, W - 158, 0, 158, 32, Kit.White, { cut = 8, edge = Kit.Line }, Kit.Ink)
local foldKey = Kit.key(fold, "", 5, 2, 42)
local function nameKey()
	(foldKey:FindFirstChild("Label") :: TextLabel).Text = Settings.label("List")
end
Settings.Changed:Connect(nameKey)
nameKey()
local foldLabel = fold:FindFirstChild("Label") :: TextLabel

local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromOffset(0, 40)
list.ScrollBarThickness = 5
list.ScrollBarImageColor3 = Kit.Blue
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.Parent = box

local function middle(parent: Instance, name: string, t: string, size: number, column: string, y: number, color: Color3?): TextLabel
	return Kit.text(parent, name, t, size, COLUMNS[column] - 24, y, 48, color, Kit.Middle)
end

type Head = { frame: Frame, title: TextLabel }
local function header(name: string, color: Color3, ink: Color3): Head
	local f = Kit.plate(list, name, 0, 0, W - 8, HEAD_H, color, { cut = 9 })
	local title = Kit.title(f, "Title", name, 14, 14, 5, 170, ink)
	for column, word in { Ping = "PING", G = "G", A = "A", Ovr = "OVR" } do
		middle(f, column, word, 14, column, 5, ink)
	end
	return { frame = f, title = title }
end
local heads: { [string]: Head } = {
	Home = header("HOME", Kit.Blue, Kit.White),
	Away = header("AWAY", Kit.Red, Kit.White),
	Lobby = header("IN LOBBY", Kit.Ink, Kit.White),
}

type Row = {
	button: TextButton,
	head: HeadIcon.Icon,
	name: TextLabel,
	ping: TextLabel,
	pingBox: Frame,
	goals: TextLabel,
	assists: TextLabel,
	ovr: TextLabel,
	ovrBox: Frame,
	who: Player?,
}
local rows: { Row } = {}
local function rowAt(i: number): Row
	local row = rows[i]
	if not row then
		local b = Kit.button(list, "Row" .. i, "", 14, 0, 0, W - 8, ROW_H, Kit.White, { cut = 0 })
		local pingBox = Kit.plate(b, "PingBox", COLUMNS.Ping - 23, 8, 46, 24, Kit.Ink, { cut = 5 })
		local ovrBox = Kit.plate(b, "OvrBox", COLUMNS.Ovr - 20, 7, 40, 26, Kit.Line, { cut = 6 })
		local new: Row = {
			button = b,
			head = HeadIcon.new(b, 0, 0, ROW_H),
			name = Kit.text(b, "Name", "", 18, 50, 7, 142),
			ping = Kit.text(pingBox, "Ping", "", 16, 0, 0, 46, nil, Kit.Middle),
			pingBox = pingBox,
			goals = middle(b, "G", "", 18, "G", 7),
			assists = middle(b, "A", "", 18, "A", 7),
			ovr = Kit.title(ovrBox, "Ovr", "", 13, 0, 2, 40, nil, Kit.Middle),
			ovrBox = ovrBox,
			who = nil,
		}
		b.Activated:Connect(function()
			if new.who then
				StatsScreen.show(new.who)
			end
		end)
		rows[i] = new
		row = new
	end
	return row
end

type Line = { who: Player?, name: string, team: string, goals: number, assists: number, look: Instance }

local function number(o: Instance?, name: string): number
	local v = if o then o:GetAttribute(name) else nil
	return if typeof(v) == "number" then v else 0
end

local function read(): { [string]: { Line } }
	local out: { [string]: { Line } } = { Home = {}, Away = {}, Lobby = {} }
	local skating: { [Player]: boolean } = {}
	for _, m in skaters:GetChildren() do
		local team, userId = m:GetAttribute("Team"), m:GetAttribute("UserId")
		if m:GetAttribute("Goalie") ~= true and out[team :: any] then
			local who = if typeof(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
			local score = statsFolder:FindFirstChild(if who then "u" .. who.UserId else "b" .. m.Name)
			if who then
				skating[who] = true
			end
			table.insert(out[team :: any], { who = who, name = if who then who.DisplayName else m.Name, team = team :: any, goals = number(score, "Goals"), assists = number(score, "Assists"), look = who or m })
		end
	end
	for _, who in Players:GetPlayers() do
		if not skating[who] then
			table.insert(out.Lobby, { who = who, name = who.DisplayName, team = "Lobby", goals = 0, assists = 0, look = who })
		end
	end
	for _, lines in out do
		table.sort(lines, function(a, b)
			local pa, pb = a.goals + a.assists, b.goals + b.assists
			if pa ~= pb then
				return pa > pb
			end
			return string.lower(a.name) < string.lower(b.name)
		end)
	end
	return out
end

local COLOR = { Home = Kit.Blue, Away = Kit.Red, Lobby = Kit.Gray }
local function draw(most: number)
	local lines = read()
	local y, used = 0, 0
	for _, team in { "Home", "Away", "Lobby" } do
		local head = heads[team]
		head.frame.Visible = #lines[team] > 0 or team ~= "Lobby"
		if team == "Lobby" then
			head.title.Text = if player:GetAttribute("OnIce") == true and #lines.Home + #lines.Away == 0 then "PLAYERS" else "IN LOBBY"
		end
		if head.frame.Visible then
			head.frame.Position = UDim2.fromOffset(0, y)
			y += HEAD_H + GAP
			for _, line in lines[team] do
				used += 1
				local row = rowAt(used)
				row.who = line.who
				row.button.Active = line.who ~= nil
				row.button.Visible = true
				row.button.Position = UDim2.fromOffset(0, y)
				row.head.set(line.look:GetAttribute("Face"), line.look:GetAttribute("Skin"), COLOR[line.team])
				row.name.Text = line.name
				row.name.TextColor3 = if line.who == player then Kit.Blue else Kit.Ink
				local ping = if line.who then line.who:GetAttribute("Ping") else nil
				row.pingBox.Visible = typeof(ping) == "number"
				if typeof(ping) == "number" then
					row.ping.Text = if ping > 999 then "999+" else tostring(ping)
					for _, step in PING do
						if ping < step[1] then
							row.ping.TextColor3 = step[2]
							break
						end
					end
				end
				row.goals.Text = if line.team ~= "Lobby" then tostring(line.goals) else ""
				row.assists.Text = if line.team ~= "Lobby" then tostring(line.assists) else ""
				row.ovrBox.Visible = line.who ~= nil
				if line.who then
					local _, ratings = Stats.read(line.who)
					local ovr = Stats.overall(ratings)
					row.ovr.Text = if ovr then tostring(ovr) else "-"
					row.ovrBox.BackgroundColor3 = Stats.tier(ovr).color
				end
				y += ROW_H + GAP
			end
			y += 6
		end
	end
	for i = used + 1, #rows do
		rows[i].button.Visible = false
		rows[i].who = nil
	end
	list.CanvasSize = UDim2.fromOffset(0, y)
	list.Size = UDim2.fromOffset(W, math.min(y, most))
end

-- Roblox's own list is off. That can fail while its interface is still loading, so it's tried until it
-- works.
task.spawn(function()
	while not pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, false) do
		task.wait(0.2)
	end
end)

local held = false
local folded = false
task.spawn(function()
	while gui.AbsoluteSize.X < 10 do -- not known right away
		task.wait()
	end
	folded = gui.AbsoluteSize.X < 1000
end)
local function isKey(input: InputObject): boolean
	return Settings.matches(input, "List") or input.KeyCode == Enum.KeyCode.ButtonSelect
end
local function onIce(): boolean
	return player:GetAttribute("OnIce") == true
end
fold.Activated:Connect(function()
	folded = not folded
end)
UserInputService.InputBegan:Connect(function(input)
	if isKey(input) and not UserInputService:GetFocusedTextBox() then
		held = true
		if not onIce() and Screens.current() == "" then
			folded = not folded
		end
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if isKey(input) then
		held = false
	end
end)

local last = -math.huge
RunService.RenderStepped:Connect(function()
	local ice = onIce()
	local open = if ice then held or player:GetAttribute("ListOpen") == true else not folded
	box.Visible = Screens.current() == "" and not player:GetAttribute("Travel") and (open or not ice)
	fold.Visible = not ice
	list.Visible = open
	if not box.Visible then
		last = -math.huge
		return
	end
	local keys = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	foldKey.Visible = keys
	foldLabel.Position = UDim2.fromOffset(if keys then 44 else 0, 0)
	foldLabel.Size = UDim2.new(1, if keys then -44 else 0, 1, 0)
	list.Position = UDim2.fromOffset(0, if ice then 0 else 40)
	local top = if ice then ICE_Y * math.clamp(scale.Scale, 0.7, 1.2) else LOBBY_Y
	box.Position = UDim2.new(1, -12, 0, top)
	if open and os.clock() - last >= EVERY then
		last = os.clock()
		draw((gui.AbsoluteSize.Y * 0.74 - top) / scale.Scale)
	end
end)
