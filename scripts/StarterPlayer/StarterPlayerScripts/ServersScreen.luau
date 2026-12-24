--!strict
-- ServersScreen (client only; "Servers" in Screens): what PLAY > SWITCH SERVER opens
-- (docs/LOBBY_PLAN.md §15). JOIN RANDOM on top, then the other public servers with their players,
-- score, region and ping (estimated: it can only be measured on the server you're on). The server does the choosing and moving (ServerList, Travel), through
-- ReplicatedStorage.Servers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local Screens = require(script.Parent:WaitForChild("Screens"))
local Ui = require(script.Parent:WaitForChild("Ui"))

local servers = ReplicatedStorage:WaitForChild("Servers") :: RemoteFunction
local C = Config.Servers
local W, H = 620, 460
local ROW = 58
local STATES = { Waiting = "Warming up", Intermission = "Intermission", Shootout = "Shootout", End = "Final" }

local refresh: () -> ()
local _, panel = Ui.screen("Servers", "SWITCH SERVER", W, H, function()
	refresh()
end)

local random = Ui.button(panel, "Random", "JOIN RANDOM", 22, 24, 64, W - 48, 60, Ui.Go)
local status = Ui.text(panel, "Status", "", 14, 24, 136, W - 48, Ui.Gray)
local list = Instance.new("ScrollingFrame")
list.Name = "List"
list.Position = UDim2.fromOffset(24, 164)
list.Size = UDim2.fromOffset(W - 48, H - 188)
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.ScrollBarThickness = 6
list.ScrollingDirection = Enum.ScrollingDirection.Y
list.CanvasSize = UDim2.new()
list.Parent = panel

local asking = false
local noteUntil = 0 -- a message stays this long before the usual line comes back

local function say(message: string)
	status.Text = message
	status.TextColor3 = Ui.Away
	noteUntil = os.clock() + 4
end

local function join(id: string?)
	if asking then
		return
	end
	asking = true
	local ok, answer = pcall(servers.InvokeServer, servers, "join", id)
	asking = false
	if ok and answer.ok then
		Screens.close("Servers")
	else
		say(if ok then tostring(answer.message) else "That didn't work, try again.")
	end
end
random.Activated:Connect(function()
	join(nil)
end)

type Row = { box: Frame, players: TextLabel, match: TextLabel, region: TextLabel, ping: TextLabel, join: TextButton, id: string }
local rows: { Row } = {}
local function rowAt(i: number): Row
	if rows[i] then
		return rows[i]
	end
	local box = Ui.box(list, "Row" .. i, 0, (i - 1) * (ROW + 8), W - 60, ROW, Ui.Low, 8)
	local go = Ui.button(box, "Join", "JOIN", 15, W - 60 - 104, 11, 92, 36, Ui.Mid)
	local row: Row = {
		box = box,
		players = Ui.text(box, "Players", "", 17, 16, 17, 122),
		match = Ui.text(box, "Match", "", 14, 142, 19, 160, Ui.Gray),
		region = Ui.text(box, "Region", "", 15, 310, 18, 50),
		ping = Ui.text(box, "Ping", "", 14, 364, 19, 84),
		join = go,
		id = "",
	}
	go.Activated:Connect(function()
		if go.Active then
			join(row.id)
		end
	end)
	rows[i] = row
	return row
end

local function pingColor(ms: number): Color3
	return if ms < 90 then Color3.fromRGB(110, 215, 130) elseif ms < 160 then Color3.fromRGB(240, 200, 90) else Ui.Away
end

local function draw(found: { any })
	for i, s in found do
		local row = rowAt(i)
		local full = s.players >= C.Size
		row.id = s.id
		row.box.Visible = true
		row.players.Text = string.format("%d / %d players", s.players, C.Size)
		local how = STATES[s.state] or "Period " .. tostring(s.period)
		row.match.Text = if s.state == "Waiting" then how else string.format("%s   %d : %d", how, s.home, s.away)
		row.region.Text = s.area
		row.ping.Text = if s.ping then string.format("~%d ms", s.ping) else ""
		row.ping.TextColor3 = if s.ping then pingColor(s.ping) else Ui.Gray
		row.join.Text = if full then "FULL" else "JOIN"
		row.join.Active = not full
		row.join.AutoButtonColor = not full
		row.join.BackgroundTransparency = if full then 1 else 0
		row.join.TextColor3 = if full then Ui.Gray else Ui.White
	end
	for i = #found + 1, #rows do
		rows[i].box.Visible = false
	end
	list.CanvasSize = UDim2.fromOffset(0, #found * (ROW + 8))
end

local askedAt = -math.huge
local line = "Looking for servers..."
refresh = function()
	if os.clock() > noteUntil then
		status.Text = line
		status.TextColor3 = Ui.Gray
	end
	if os.clock() - askedAt < C.ReadEvery then
		return
	end
	askedAt = os.clock()
	task.spawn(function()
		local ok, answer = pcall(servers.InvokeServer, servers, "list")
		if ok and answer.ok then
			draw(answer.servers)
			local n = #answer.servers
			line = if n == 0 then "No other servers open right now" elseif n == 1 then "1 other server" else n .. " other servers"
		else
			line = "Can't reach the server list. Trying again..."
		end
	end)
end

return nil
