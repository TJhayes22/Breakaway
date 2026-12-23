--!strict
-- SpotPicker (client only): the screen where you pick a team and a position before going on the
-- ice (docs/LOBBY_PLAN.md). A small rink seen from above, with a button on each of the six spots
-- where they line up for a faceoff. Used by LobbyController.
-- The rules live in TeamSlots; the server checks the pick again (ReplicatedStorage.JoinIce).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local TeamSlots = require(ReplicatedStorage.TeamSlots)

local SpotPicker = {}

local PANEL = Vector2.new(660, 500)
local RINK = Vector2.new(612, 290)
local SPOT = 72
local DARK, MID = Color3.fromRGB(22, 26, 34), Color3.fromRGB(52, 59, 73)
local GRAY = Color3.fromRGB(150, 160, 175)
local GO = Color3.fromRGB(38, 120, 235)
local WHITE = Color3.new(1, 1, 1)
local COLORS = Config.Match.TeamColors :: { [string]: Color3 }
-- Home's spots on the drawing (share of the rink, from the center). Home skates to the right, so
-- its left side is up; Away is turned around.
local SPOTS: { [string]: Vector2 } = { C = Vector2.new(-0.11, 0), LD = Vector2.new(-0.27, -0.27), RD = Vector2.new(-0.27, 0.27) }
local ABOUT = { C = "Center: you take the faceoffs", LD = "Left defense", RD = "Right defense" }

local player = Players.LocalPlayer
local joinIce = ReplicatedStorage:WaitForChild("JoinIce") :: RemoteFunction
local changed = Instance.new("BindableEvent")
SpotPicker.Changed = changed.Event -- opened or closed

local gui = Instance.new("ScreenGui")
gui.Name = "SpotPicker"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.Enabled = false
gui.DisplayOrder = 18
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(parent: Instance, scale: number, px: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, px)
	c.Parent = parent
end

local function box(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function text(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, color: Color3, align: Enum.TextXAlignment): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, size + 6)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = align
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.Text = t
	l.Parent = parent
	return l
end
local LEFT, RIGHT, MIDDLE = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right, Enum.TextXAlignment.Center

local function button(parent: Instance, name: string, t: string, size: number, x: number, y: number, w: number, h: number, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Position = UDim2.fromOffset(x, y)
	b.Size = UDim2.fromOffset(w, h)
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Font = Enum.Font.GothamBlack
	b.TextSize = size
	b.TextColor3 = WHITE
	b.Text = t
	b.Parent = parent
	return b
end

local panel = box(gui, "Panel", 0, 0, PANEL.X, PANEL.Y, DARK)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.52)
panel.BackgroundTransparency = 0.05
panel.Active = true
corner(panel, 0, 12)
local fit = Instance.new("UIScale") -- smaller screens
fit.Parent = panel

text(panel, "Title", "PICK YOUR SPOT", 24, 24, 16, 400, WHITE, LEFT)
local close = button(panel, "Close", "X", 18, PANEL.X - 56, 14, 36, 36, MID)
corner(close, 0, 8)
local heads: { [string]: TextLabel } = {
	Home = text(panel, "HomeHead", "", 17, 30, 60, 280, Color3.fromRGB(120, 170, 255), LEFT),
	Away = text(panel, "AwayHead", "", 17, PANEL.X - 310, 60, 280, Color3.fromRGB(255, 120, 110), RIGHT),
}

-- The rink.
local rink = box(panel, "Rink", (PANEL.X - RINK.X) / 2, 88, RINK.X, RINK.Y, Color3.fromRGB(232, 240, 246))
corner(rink, 0, 70)
local edge = Instance.new("UIStroke")
edge.Color = GRAY
edge.Thickness = 3
edge.Parent = rink
local RED, BLUE = Color3.fromRGB(226, 120, 125), Color3.fromRGB(120, 165, 220)
box(rink, "CenterLine", RINK.X / 2 - 2, 0, 4, RINK.Y, RED)
for _, side in { -1, 1 } do
	box(rink, "BlueLine", RINK.X * (0.5 + side * 0.17) - 2, 0, 4, RINK.Y, BLUE)
	box(rink, "GoalLine", RINK.X * (0.5 + side * 0.44) - 1, 26, 2, RINK.Y - 52, RED)
	local net = box(rink, "Net", RINK.X * (0.5 + side * 0.455) - 7, RINK.Y / 2 - 16, 14, 32, Color3.fromRGB(200, 60, 60))
	corner(net, 0, 4)
end
local dot = box(rink, "Dot", RINK.X / 2 - 6, RINK.Y / 2 - 6, 12, 12, Color3.fromRGB(30, 30, 35))
corner(dot, 1, 0)

local status = text(panel, "Status", "", 17, 26, 412, 380, WHITE, LEFT)
local note = text(panel, "Note", "", 14, 26, 440, 380, GRAY, LEFT)
local go = button(panel, "Go", "JUMP IN", 24, PANEL.X - 224, 410, 200, 60, GO)
corner(go, 0, 10)

type Spot = { team: string, position: string, button: TextButton, ring: UIStroke, name: TextLabel }
local spots: { Spot } = {}
local picked: Spot? = nil
local message = "" -- from the server, until the next pick
local busy = false
local refresh: () -> ()

for _, team in { "Home", "Away" } do
	for _, position in TeamSlots.Order do
		local at = SPOTS[position] * (if team == "Home" then 1 else -1)
		local x, y = RINK.X * (0.5 + at.X), RINK.Y * (0.5 + at.Y) - 8
		local b = button(rink, team .. position, position, 24, x - SPOT / 2, y - SPOT / 2, SPOT, SPOT, COLORS[team])
		b.ZIndex = 2
		corner(b, 1, 0)
		local ring = Instance.new("UIStroke")
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Parent = b
		local name = text(rink, team .. position .. "Name", "", 14, x - 62, y + SPOT / 2 + 3, 124, Color3.fromRGB(50, 58, 72), MIDDLE)
		name.ZIndex = 2
		local spot = { team = team, position = position, button = b, ring = ring, name = name }
		table.insert(spots, spot)
		b.Activated:Connect(function()
			if TeamSlots.check(TeamSlots.read(player), team, position) then
				picked = spot
				message = ""
				refresh()
			end
		end)
	end
end

-- Draws who has what. A pick someone else just took moves to the first open spot.
refresh = function()
	local slots = TeamSlots.read(player)
	if picked and not TeamSlots.check(slots, picked.team, picked.position) then
		picked = nil
	end
	if not picked then
		-- The first open one: a center spot if there is one, else on the smaller team.
		for _, position in TeamSlots.Order do
			for _, spot in spots do
				if not picked and spot.position == position and TeamSlots.check(slots, spot.team, position) then
					picked = spot
				end
			end
		end
	end
	local blocked = ""
	for _, spot in spots do
		local who = slots[spot.team].taken[spot.position]
		local open = TeamSlots.check(slots, spot.team, spot.position)
		local mine = spot == picked
		spot.button.BackgroundColor3 = if open then COLORS[spot.team] else COLORS[spot.team]:Lerp(GRAY, 0.75)
		spot.button.BackgroundTransparency = if open or who then 0 else 0.5
		spot.button.AutoButtonColor = open
		spot.ring.Color = if mine then Color3.fromRGB(255, 205, 60) else WHITE
		spot.ring.Thickness = if mine then 6 else 2
		spot.name.Text = who or (if mine then "You" elseif open then "Open" else "")
		if not open and not who then
			blocked = string.upper(spot.team) .. " has more players right now."
		end
	end
	for team, head in heads do
		head.Text = string.format("%s   %d of %d", string.upper(team), slots[team].count, Config.Match.MaxPerTeam)
	end
	status.Text = if picked then string.upper(picked.team) .. "  " .. ABOUT[picked.position] else "No open spots right now"
	note.Text = if message ~= "" then message else blocked
	go.BackgroundColor3 = if picked and not busy then GO else MID
	go.AutoButtonColor = picked ~= nil
end

go.Activated:Connect(function()
	local spot = picked
	if not spot or busy then
		return
	end
	busy = true
	refresh()
	local ok, result = pcall(function()
		return joinIce:InvokeServer(spot.team, spot.position)
	end)
	busy = false
	if ok and typeof(result) == "table" and result.ok then
		SpotPicker.close()
	else
		message = if ok and typeof(result) == "table" then tostring(result.message or "") else "That didn't work. Try again."
		refresh()
	end
end)

function SpotPicker.isOpen(): boolean
	return gui.Enabled
end

function SpotPicker.close()
	if gui.Enabled then
		gui.Enabled = false
		changed:Fire()
	end
end

function SpotPicker.open()
	if gui.Enabled then
		return
	end
	message = ""
	refresh()
	gui.Enabled = true
	changed:Fire()
	task.spawn(function()
		while gui.Enabled do
			local view = gui.AbsoluteSize
			fit.Scale = math.clamp(math.min(view.X / (PANEL.X + 30), view.Y / (PANEL.Y + 130)), 0.4, 1)
			refresh()
			task.wait(0.2)
		end
	end)
end

close.Activated:Connect(SpotPicker.close)

return SpotPicker
