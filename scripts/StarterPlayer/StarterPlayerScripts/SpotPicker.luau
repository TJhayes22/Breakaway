--!strict
-- SpotPicker (client only; the screen named "Spots" in Screens): the screen where you pick a team and a position before going on the
-- ice (docs/LOBBY_PLAN.md). A small rink seen from above, with a button on each of the six spots
-- where they line up for a faceoff. Used by LobbyController.
-- The rules live in TeamSlots; the server checks the pick again (ReplicatedStorage.JoinIce).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local TeamSlots = require(ReplicatedStorage.TeamSlots)
local Kit = require(script.Parent:WaitForChild("Kit"))
local Screens = require(script.Parent:WaitForChild("Screens"))

local SpotPicker = {}

local PANEL = Vector2.new(740, 534)
local RINK = Vector2.new(676, 300)
local SPOT = 72
local COLORS: { [string]: Color3 } = { Home = Kit.Blue, Away = Kit.Red }
-- Home's spots on the drawing (share of the rink, from the center). Home skates to the right, so
-- its left side is up; Away is turned around.
local SPOTS: { [string]: Vector2 } = { C = Vector2.new(-0.11, 0), LD = Vector2.new(-0.27, -0.27), RD = Vector2.new(-0.27, 0.27) }
local ABOUT = { C = "Center: you take the faceoffs", LD = "Left defense", RD = "Right defense" }

local player = Players.LocalPlayer
local joinIce = ReplicatedStorage:WaitForChild("JoinIce") :: RemoteFunction

local refresh: () -> ()
local message = "" -- from the server, until the next pick
local _, panel = Kit.window("Spots", "PICK YOUR SPOT", PANEL.X, PANEL.Y, function()
	refresh()
end, function()
	message = ""
end)

local box = Kit.box
local heads: { [string]: TextLabel } = {}
for i, team in { "Home", "Away" } do
	local bar = Kit.plate(panel, team .. "Head", if i == 1 then 32 else PANEL.X - 32 - 210, 80, 210, 32, COLORS[team], { slant = 9 })
	heads[team] = Kit.title(bar, "Text", "", 13, 0, 5, 210, Kit.White, Kit.Middle)
end

-- The rink.
local rink = box(panel, "Rink", 32, 122, RINK.X, RINK.Y, Kit.Ice, 70)
local edge = Instance.new("UIStroke")
edge.Color = Kit.Line
edge.Thickness = 3
edge.Parent = rink
local RED, BLUE = Color3.fromRGB(222, 130, 142), Color3.fromRGB(130, 156, 220)
box(rink, "CenterLine", RINK.X / 2 - 2, 0, 4, RINK.Y, RED)
for _, side in { -1, 1 } do
	box(rink, "BlueLine", RINK.X * (0.5 + side * 0.17) - 2, 0, 4, RINK.Y, BLUE)
	box(rink, "GoalLine", RINK.X * (0.5 + side * 0.44) - 1, 26, 2, RINK.Y - 52, RED)
	box(rink, "Net", RINK.X * (0.5 + side * 0.455) - 7, RINK.Y / 2 - 16, 14, 32, Kit.Red, 4)
end
box(rink, "Dot", RINK.X / 2 - 6, RINK.Y / 2 - 6, 12, 12, Kit.Ink, 6)

local status = Kit.text(panel, "Status", "", 20, 34, 440, 420)
local note = Kit.text(panel, "Note", "", 17, 34, 468, 420, Kit.Gray)
local go = Kit.button(panel, "Go", "JUMP IN", 22, PANEL.X - 32 - 220, 438, 220, 64, Kit.Blue, { cut = 16 })

type Spot = { team: string, position: string, button: TextButton, ring: UIStroke, name: TextLabel }
local spots: { Spot } = {}
local picked: Spot? = nil
local busy = false

for _, team in { "Home", "Away" } do
	for _, position in TeamSlots.Order do
		local at = SPOTS[position] * (if team == "Home" then 1 else -1)
		local x, y = RINK.X * (0.5 + at.X), RINK.Y * (0.5 + at.Y) - 8
		local b = Instance.new("TextButton") -- round, like a faceoff spot
		b.Name = team .. position
		b.Position = UDim2.fromOffset(x - SPOT / 2, y - SPOT / 2)
		b.Size = UDim2.fromOffset(SPOT, SPOT)
		b.FontFace = Kit.TitleFont
		b.TextSize = 20
		b.TextColor3 = Kit.White
		b.Text = position
		b.ZIndex = 2
		b.Parent = rink
		Kit.round(b, SPOT)
		local ring = Instance.new("UIStroke")
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Parent = b
		local name = Kit.text(rink, team .. position .. "Name", "", 16, x - 62, y + SPOT / 2 + 4, 124, Kit.Ink, Kit.Middle)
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
		spot.button.BackgroundColor3 = if open then COLORS[spot.team] else COLORS[spot.team]:Lerp(Kit.Line, 0.75)
		spot.button.BackgroundTransparency = if open or who then 0 else 0.5
		spot.button.AutoButtonColor = open
		spot.ring.Color = if mine then Kit.Ink else Kit.White
		spot.ring.Thickness = if mine then 5 else 2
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
	go.BackgroundColor3 = if picked and not busy then Kit.Blue else Kit.Ice
	go.TextColor3 = if picked and not busy then Kit.White else Kit.Gray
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
		Screens.close("Spots")
	else
		message = if ok and typeof(result) == "table" then tostring(result.message or "") else "That didn't work. Try again."
		refresh()
	end
end)

return SpotPicker
