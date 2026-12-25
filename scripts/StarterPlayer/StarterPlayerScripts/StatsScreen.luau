--!strict
-- StatsScreen (client only; "Stats" in Screens): someone's stats (docs/STATS_PLAN.md §4): their player
-- card, overall, playstyle, totals and last match ratings. show(player) opens anyone's; opened by
-- name it's your own. On the ice it frees the mouse and stops your skating (MenuOpen).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Config)
local Levels = require(ReplicatedStorage.Levels)
local Stats = require(ReplicatedStorage.Stats)
local TeamSlots = require(ReplicatedStorage.TeamSlots)
local Kit = require(script.Parent:WaitForChild("Kit"))
local PlayerCard = require(script.Parent:WaitForChild("PlayerCard"))
local PreviewSkater = require(script.Parent:WaitForChild("PreviewSkater"))
local Screens = require(script.Parent:WaitForChild("Screens"))

local W, H = 1064, 604
local CARD_X, CARD_Y, CARD_SCALE = 32, 84, 1.2
local MID_X, MID_W = 344, 340
local RIGHT_X, RIGHT_W = 696, 336
local AT = Vector3.new(0, Config.Rink.IceY, -340) -- where the model for the picture stands, out of sight
local LOOK = { "StickSkin", "HandleTape", "BladeTape", "Face", "Skin", "JerseyName", "JerseyNumber" }

local player = Players.LocalPlayer
local StatsScreen = {}

local who: Player = player
local skater: Model? = nil
local card: PlayerCard.Card? = nil
local cardLook = ""
local refresh: () -> ()

local gui, panel = Kit.window("Stats", "MY STATS", W, H, function()
	refresh()
end, function()
	if player:GetAttribute("OnIce") == true then
		player:SetAttribute("MenuOpen", true)
	end
end, function()
	player:SetAttribute("MenuOpen", false)
	who = player
	if skater then
		skater:Destroy()
		skater = nil
	end
	if card then
		card.frame:Destroy()
		card = nil
	end
end)
local heading = panel:FindFirstChild("Title") :: TextLabel
-- The card's pictures count on one ZIndex for the whole screen, so it has its own.
local cardGui = Kit.screenGui("StatsCard", 19)
cardGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
cardGui.Parent = gui.Parent

local function section(name: string, title: string, x: number, y: number, w: number, h: number): Frame
	local f = Kit.plate(panel, name, x, y, w, h, Kit.Ice, { cut = 14 })
	Kit.title(f, "Head", title, 12, 18, 10, w - 30, Kit.Blue)
	return f
end

---------------------------------------------------------------------------------------------
-- Under the card: the overall

local ovrBox = Kit.plate(panel, "Overall", CARD_X, 502, 92, 70, Kit.Line, { cut = 14 })
local ovrText = Kit.title(ovrBox, "Number", "", 28, 0, 8, 92, nil, Kit.Middle)
Kit.text(ovrBox, "Word", "OVERALL", 13, 0, 44, 92, nil, Kit.Middle)
local position = Kit.text(panel, "Position", "", 20, CARD_X + 106, 502, 182)
local record = Kit.text(panel, "Record", "", 17, CARD_X + 106, 526, 182, Kit.Gray)
local star = Kit.text(panel, "Stars", "", 17, CARD_X + 106, 548, 182, Kit.Gray)

---------------------------------------------------------------------------------------------
-- The hexagon

local STYLE_H = 330
local styleBox = section("Playstyle", "PLAYSTYLE", MID_X, CARD_Y, MID_W, STYLE_H)
local CENTER, RADIUS = Vector2.new(MID_W / 2, 184), 84
local STRIP = 2 -- px high, the filling is made of
local function corner(i: number, share: number): Vector2
	local a = (i - 1) / 6 * 2 * math.pi - math.pi / 2
	return CENTER + Vector2.new(math.cos(a), math.sin(a)) * RADIUS * share
end
local function stroke(f: Frame, a: Vector2, b: Vector2, thick: number)
	local d = b - a
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	f.Size = UDim2.fromOffset(d.Magnitude + thick / 2, thick)
	f.Rotation = math.deg(math.atan2(d.Y, d.X))
end
Kit.group(styleBox, "Web", 0, 0, MID_W, STYLE_H)
for _, share in { 0.25, 0.5, 0.75, 1 } do
	for i = 1, 6 do
		stroke(Kit.bar(styleBox, "Web", 0, 0, 1, 1, Kit.Line), corner(i, share), corner(i % 6 + 1, share), if share == 1 then 2 else 1)
	end
end
for i = 1, 6 do
	stroke(Kit.bar(styleBox, "Spoke", 0, 0, 1, 1, Kit.Line), CENTER, corner(i, 1), 1)
end
local fillBox = Kit.group(styleBox, "Fill", 0, 0, MID_W, STYLE_H)
fillBox.ZIndex = 2
local strips: { Frame } = {}
local sides: { Frame } = {}
local dots: { Frame } = {}
local names: { TextLabel }, values: { TextLabel } = {}, {}
local LABELS = { { 0, -40 }, { 48, -20 }, { 48, -10 }, { 0, 6 }, { -48, -10 }, { -48, -20 } } -- from the corner
for i = 1, 6 do
	sides[i] = Kit.bar(styleBox, "Side", 0, 0, 1, 1, Kit.Blue)
	sides[i].ZIndex = 3
	dots[i] = Kit.box(styleBox, "Dot", 0, 0, 8, 8, Kit.Blue, 4)
	dots[i].AnchorPoint = Vector2.new(0.5, 0.5)
	dots[i].ZIndex = 4
	local at = corner(i, 1) + Vector2.new(LABELS[i][1], LABELS[i][2])
	names[i] = Kit.text(styleBox, "Name", "", 15, at.X - 55, at.Y - 6, 110, Kit.Gray, Kit.Middle)
	values[i] = Kit.title(styleBox, "Value", "", 13, at.X - 55, at.Y + 11, 110, nil, Kit.Middle)
end

local function drawStyle(style: { Stats.Style })
	local points: { Vector2 } = {}
	for i, side in style do
		points[i] = corner(i, math.max(0.04, side.value / 99))
		names[i].Text, values[i].Text = side.name, tostring(side.value)
		dots[i].Position = UDim2.fromOffset(points[i].X, points[i].Y)
	end
	for i = 1, 6 do
		stroke(sides[i], points[i], points[i % 6 + 1], 2)
	end
	-- Filled strip by strip: between every two sides a line across meets.
	local used = 0
	for y = CENTER.Y - RADIUS, CENTER.Y + RADIUS, STRIP do
		local across, meets = y + STRIP / 2, {}
		for i = 1, 6 do
			local a, b = points[i], points[i % 6 + 1]
			if (a.Y <= across) ~= (b.Y <= across) then
				table.insert(meets, a.X + (b.X - a.X) * (across - a.Y) / (b.Y - a.Y))
			end
		end
		table.sort(meets)
		for i = 1, #meets - 1, 2 do
			used += 1
			local f = strips[used]
			if not f then
				f = Kit.bar(fillBox, "Strip", 0, 0, 1, 1, Kit.GlowBlue)
				f.BackgroundTransparency = 0.6
				strips[used] = f
			end
			f.Visible = true
			f.Position = UDim2.fromOffset(meets[i], y)
			f.Size = UDim2.fromOffset(meets[i + 1] - meets[i], STRIP)
		end
	end
	for i = used + 1, #strips do
		strips[i].Visible = false
	end
end

---------------------------------------------------------------------------------------------
-- The numbers

local cells: { [string]: TextLabel } = {}
local function numbers(name: string, title: string, y: number, list: { { string } })
	local lines = math.ceil(#list / 2)
	local box = section(name, title, RIGHT_X, y, RIGHT_W, 44 + lines * 34)
	local w = (RIGHT_W - 36) / 2
	for i, cell in list do
		local x = 14 + (i - 1) % 2 * (w + 8)
		local f = Kit.bar(box, cell[1], x, 38 + (i - 1) // 2 * 34, w, 30, Kit.White)
		Kit.text(f, "Name", cell[2], 16, 9, 3, w - 14, Kit.Gray)
		cells[cell[1]] = Kit.text(f, "Value", "", 18, 60, 2, w - 69, nil, Kit.Right)
	end
end
numbers("Attack", "ATTACK", CARD_Y, { { "goals", "Goals" }, { "assists", "Assists" }, { "shots", "Shots" }, { "perMatch", "Goals / game" }, { "passes", "Passes" }, { "past", "Dekes" } })
numbers("Defense", "DEFENSE", CARD_Y + 159, { { "steals", "Steals" }, { "hits", "Knockdowns" } })
numbers("Record", "MATCHES", CARD_Y + 250, { { "matches", "Played" }, { "wins", "Won" }, { "lost", "Not won" }, { "stars", "Star" } })
numbers("Time", "ON THE ICE", CARD_Y + 376, { { "time", "Total" }, { "carry", "With puck" }, { "timeC", "Center" }, { "defense", "Defense" } })

---------------------------------------------------------------------------------------------
-- The last ratings

local KEPT = Config.Rating.Kept
local ratingBox = section("Ratings", "LAST MATCHES", MID_X, CARD_Y + STYLE_H + 8, MID_W, 150)
local BAR_BOTTOM, BAR_MOST = 138, 86
local bars: { Frame }, barTexts: { TextLabel } = {}, {}
local step = (MID_W - 32) / KEPT
for i = 1, KEPT do
	bars[i] = Kit.bar(ratingBox, "Bar" .. i, 16 + (i - 1) * step, 0, step - 3, 10, Kit.Blue)
	barTexts[i] = Kit.text(bars[i], "Rating", "", 11, -4, -17, step + 5, Kit.Ink, Kit.Middle)
end
local average = Kit.text(ratingBox, "Average", "", 16, MID_W - 150, 7, 134, Kit.Gray, Kit.Right)
local none = Kit.text(ratingBox, "None", "", 17, 0, 74, MID_W, Kit.Gray, Kit.Middle)

---------------------------------------------------------------------------------------------

local function duration(s: number): string
	return if s >= 3600 then string.format("%dh %dm", s // 3600, s % 3600 // 60) else string.format("%dm", s // 60)
end

refresh = function()
	if not who.Parent then
		Screens.close("Stats") -- they left
		return
	end
	local counts, ratings = Stats.read(who)
	local ovr = Stats.overall(ratings)
	heading.Text = if who == player then "MY STATS" else string.upper(who.DisplayName)
	ovrText.Text = if ovr then tostring(ovr) else "-"
	ovrBox.BackgroundColor3 = Stats.tier(ovr).color
	local main = Stats.position(counts)
	position.Text = if main then TeamSlots.Names[main] else "No position yet"
	local matches = counts.matches or 0
	record.Text = if matches > 0 then string.format("%d%% of matches won", math.round(100 * counts.wins / matches)) else "No matches yet"
	local stars = counts.stars or 0
	star.Text = if ovr then string.format("%d %s star of the match", stars, if stars == 1 then "time" else "times")
		else string.format("Overall after %d %s", Config.Rating.MinMatches - #ratings, if Config.Rating.MinMatches - #ratings == 1 then "match" else "matches")
	drawStyle(Stats.style(counts))
	for name, label in cells do
		local n = if name == "lost" then matches - (counts.wins or 0) elseif name == "defense" then (counts.timeLD or 0) + (counts.timeRD or 0) else counts[name] or 0
		label.Text = if name == "perMatch" then (if matches > 0 then string.format("%.1f", counts.goals / matches) else "-")
			elseif name == "time" or name == "carry" or name == "timeC" or name == "defense" then duration(n)
			else tostring(n)
	end
	local sum = 0
	for i = 1, KEPT do
		local rating = ratings[i]
		bars[i].Visible = rating ~= nil
		if rating then
			sum += rating
			local h = math.max(6, (rating - 3) / 7 * BAR_MOST) -- 3 is as low as they go in practice
			bars[i].Position = UDim2.fromOffset(16 + (i - 1) * step, BAR_BOTTOM - h)
			bars[i].Size = UDim2.fromOffset(step - 3, h)
			bars[i].BackgroundColor3 = if rating >= 8 then Kit.Blue elseif rating >= 6.5 then Color3.fromRGB(92, 128, 220) else Color3.fromRGB(150, 170, 212)
			barTexts[i].Text = if rating == 10 then "10" else string.format("%.1f", rating)
		end
	end
	average.Text = if #ratings > 0 then string.format("average %.1f", sum / #ratings) else ""
	none.Text = if #ratings > 0 then "" else "Every match you finish gets a rating"

	-- The card, with their player as they look now.
	local cardId = who:GetAttribute("Card")
	if not skater then
		local look: { [string]: any } = { Team = "Home" }
		for _, name in LOOK do
			look[name] = who:GetAttribute(name)
		end
		skater = PreviewSkater.build("StatsPreview", AT, look)
		cardLook = ""
	end
	if not card then
		card = PlayerCard.new(cardGui, cardId)
	end
	local jersey = who:GetAttribute("JerseyName")
	local xp = who:GetAttribute("XP");
	(card :: PlayerCard.Card).set({
		name = if typeof(jersey) == "string" and jersey ~= "" then jersey else string.upper(who.DisplayName),
		number = (who:GetAttribute("JerseyNumber") :: any) or "",
		team = "Home",
		position = if main then TeamSlots.Names[main] else "",
		level = if typeof(xp) == "number" then (Levels.fromXp(xp)) else nil,
		goals = counts.goals or 0,
		assists = counts.assists or 0,
	})
end

RunService.RenderStepped:Connect(function()
	local now, model = card, skater
	if not (now and model and gui.Enabled) then
		return
	end
	local s = (panel:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local corner = panel.AbsolutePosition - cardGui.AbsolutePosition
	now.scale.Scale = CARD_SCALE * s
	now.frame.Position = UDim2.fromOffset(corner.X + (CARD_X + PlayerCard.Width * CARD_SCALE / 2) * s, corner.Y + (CARD_Y + PlayerCard.Height * CARD_SCALE / 2) * s)
	now.step(os.clock())
	-- The looks and a stick's design come a moment later: take the picture again.
	local looks, sticks = workspace:FindFirstChild("SkaterLooks"), workspace:FindFirstChild("StickLooks")
	local body, stick = looks and looks:FindFirstChild(model.Name), sticks and sticks:FindFirstChild(model.Name)
	local shaft = stick and stick:FindFirstChild("Shaft")
	local look = table.concat({ if body then #body:GetDescendants() else 0, if stick then #stick:GetDescendants() else 0, if shaft and shaft:IsA("BasePart") then shaft.Material.Name else "" }, " ")
	if look ~= cardLook and body then
		cardLook = look
		now.pose(model)
	end
end)

function StatsScreen.show(of: Player)
	Screens.close("Stats")
	who = of
	Screens.open("Stats")
end

return StatsScreen
