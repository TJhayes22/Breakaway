--!strict
-- The lobby's sections, one per corner (docs/LOBBY_PLAN.md §13). LobbyBuilder calls build() with
-- its drawing helpers. Each section is decoration around a glowing pad; LobbyController opens the
-- screen named in the pad's Opens attribute when a player steps on it.
--   * Locker room (front right, seen from the start): six stalls, a rack of sticks. Opens Customize.
--   * Practice (back right): the rink's goal with a shooting tarp on a patch of ice. Its pad opens
--     nothing until practice servers exist (stage 4).
--   * Game board: the live score and clock, hanging over the window (run by LobbyBoard).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config)
local StickCosmetics = require(ReplicatedStorage.StickCosmetics)
local Lettering = require(game:GetService("StarterPlayer").StarterPlayerScripts.JerseyLettering)

local LobbySections = {}

local FLOOR_Y = 9
local WALL_X = 40 -- the side walls
local FRONT_Z = -65.2 -- the window wall's inside face

local PURPLE = Color3.fromRGB(126, 56, 255)
local GREEN = Color3.fromRGB(40, 220, 110)
local WHITE = Color3.new(1, 1, 1)
local DARK = Color3.fromRGB(24, 26, 34)
local STALL = Color3.fromRGB(96, 64, 42)
local STALL_BACK = Color3.fromRGB(58, 40, 30)
local METAL = Color3.fromRGB(150, 156, 166)
local NEON = Enum.Material.Neon

-- The rink's own (invented) team, from its banners.
local OTTERS = {
	Jersey = Color3.fromRGB(18, 74, 80), Hem = Color3.fromRGB(240, 178, 62), Wide = Color3.fromRGB(240, 178, 62),
	Thin = Color3.fromRGB(245, 245, 245), Collar = Color3.fromRGB(240, 178, 62), Shell = Color3.fromRGB(18, 74, 80),
	Trim = Color3.fromRGB(240, 178, 62), Text = Color3.fromRGB(245, 245, 245), Outline = Color3.fromRGB(10, 34, 38),
}
local STALLS = {
	{ "Home", "MCSKATES", "9" }, { "Otters", "PUDDLES", "7" }, { "Away", "ICEMAN", "32" },
	{ "Otters", "SOGGY", "13" }, { "Home", "BENCHLEY", "0" }, { "Away", "ZAMBONEY", "88" },
}

local H: any -- LobbyBuilder's helpers

-- A glowing square on the floor with its name floating above it.
local function pad(parent: Instance, x: number, z: number, sx: number, sz: number, color: Color3, title: string, opens: string?)
	local pads = parent:FindFirstChild("Pads") or Instance.new("Folder")
	pads.Name = "Pads"
	pads.Parent = parent
	local area = H.part("Pad", pads, x - sx / 2, x + sx / 2, FLOOR_Y, FLOOR_Y + 0.14, z - sz / 2, z + sz / 2, color, NEON)
	area.Transparency = 0.75
	area.CanCollide = false
	area.CanQuery = false
	area:SetAttribute("Opens", opens)
	H.glow(area, color, 12, 1.2)
	for _, side in { -1, 1 } do
		for _, spec in { { 0.16, 0.26, 0 }, { 0.06, 1.3, 0.78 } } do -- a bright line, and a faint wall of light
			local t, high, clear = spec[1], spec[2], spec[3]
			local ex, ez = x + side * sx / 2, z + side * sz / 2
			for _, e in {
				H.part("PadEdge", parent, ex - t / 2, ex + t / 2, FLOOR_Y, FLOOR_Y + high, z - sz / 2, z + sz / 2, color, NEON),
				H.part("PadEdge", parent, x - sx / 2, x + sx / 2, FLOOR_Y, FLOOR_Y + high - 0.01, ez - t / 2, ez + t / 2, color, NEON),
			} do
				e.Transparency = clear
				e.CanCollide = false
				e.CanQuery = false
			end
		end
	end
	local float = Instance.new("BillboardGui")
	float.Name = "Title"
	float.Size = UDim2.fromScale(6.4, 1.2)
	float.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	float.MaxDistance = 70
	float.LightInfluence = 0
	local l = H.words(float, title, 100, 0, 0, 1, 1, WHITE)
	l.TextScaled = true
	l.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
	local line = Instance.new("UIStroke")
	line.Color = Color3.fromRGB(12, 12, 18)
	line.Thickness = 3
	line.Parent = l
	float.Parent = area
end

-- Copies pieces of the skater's body (the jersey, or the helmet) in a kit's colors. `cf` is where
-- the point `height` studs up the body goes; the body's front faces cf's -Z.
local function gear(parent: Instance, slot: string, height: number, cf: CFrame, scale: number, kit: any)
	local body = ReplicatedStorage.SkaterParts.Skater
	local o = body.PrimaryPart.Position
	local pivot = CFrame.new(o.X, height, o.Z)
	for _, src in body:GetChildren() do
		if src:IsA("MeshPart") and src:GetAttribute("Slot") == slot then
			local p = src:Clone()
			local at = pivot:ToObjectSpace(src.CFrame)
			p.Size = src.Size * scale
			p.CFrame = cf * CFrame.new(at.Position * scale) * at.Rotation
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.TextureID = ""
			p.Material = Enum.Material.SmoothPlastic
			local paint = p:GetAttribute("Paint")
			if paint == "Glass" then
				p.Color, p.Transparency = Config.Look.GlassColor, Config.Look.GlassTransparency
			elseif paint == "Metal" then
				p.Color = Config.Look.Metal
			elseif paint == "Dark" then
				p.Color = Config.Look.Dark
			else
				p.Color = kit[paint] or DARK
			end
			p.Parent = parent
		end
	end
end

-- A hanging jersey, its back to the room, with a name and number.
local function jersey(parent: Instance, cf: CFrame, scale: number, kit: any, name: string, number: string)
	local J, HEIGHT = Config.Look.Jersey, 3.25
	gear(parent, "Jersey", HEIGHT, cf, scale, kit)
	for _, spec in {
		{ name, J.NameY, J.NameMaxWidth + 0.1, J.NameHeight * 2, J.NameHeight, J.NameMaxWidth },
		{ number, J.NumberY, J.NumberMaxWidth + 0.1, J.NumberHeight * 1.5, J.NumberHeight, J.NumberMaxWidth },
	} :: { any } do
		local at = cf * CFrame.new(Vector3.new(0, spec[2] - HEIGHT, J.BackZ) * scale)
		local gui = H.sheet("Lettering", parent, Vector3.new(spec[3] * scale, spec[4] * scale, 0.03), at, Enum.NormalId.Back, J.PixelsPerStud / scale, 1)
		Lettering.draw(gui, Vector2.new(spec[3], spec[4]) * J.PixelsPerStud, spec[1], {
			capHeight = spec[5] * J.PixelsPerStud,
			maxWidth = spec[6] * J.PixelsPerStud,
			squeezeMin = J.NameSqueezeMin,
			fill = kit.Text,
			outline = kit.Outline,
		})
	end
end

-- One of the players' sticks. `cf` is where its blade goes; the shaft rises toward cf's -X.
local function stick(parent: Instance, cf: CFrame, id: string)
	local skin = StickCosmetics.get(id)
	local model = ReplicatedStorage.StickModel:Clone()
	model.Name = "DisplayStick"
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local slot = p:GetAttribute("Slot")
			if slot == "blade" or slot == "shaft" then
				p.Color, p.Material = skin[slot].color, skin[slot].material
			elseif slot then
				p.Color, p.Material = skin[slot].color, Enum.Material.Fabric
			end
			p.CFrame = cf * p.CFrame -- the template sits at the world's origin
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	model.Parent = parent
end

local function lockerRoom(parent: Instance)
	local kits: any = { Home = Config.Look.Kits.Home, Away = Config.Look.Kits.Away, Otters = OTTERS }
	local WOOD = Enum.Material.Wood
	local z0, wide = -67.6, 4.4
	local z1 = z0 - wide * #STALLS
	local function box(name: string, x0: number, x1: number, y0: number, y1: number, za: number, zb: number, color: Color3, material: Enum.Material?): BasePart
		return H.part(name, parent, -WALL_X + x0, -WALL_X + x1, y0, y1, za, zb, color, material) -- x from the wall
	end
	box("Mat", 0, 13, FLOOR_Y, FLOOR_Y + 0.07, FRONT_Z, -95, Color3.fromRGB(38, 40, 48), Enum.Material.Rubber)
	box("StallBack", 0.1, 0.4, FLOOR_Y, 18.4, z0, z1, STALL_BACK, WOOD)
	box("StallSeat", 0.4, 3.5, FLOOR_Y, 10.9, z0, z1, STALL, WOOD)
	box("StallCushion", 0.4, 3.6, 10.9, 11.1, z0 - 0.14, z1 + 0.14, Color3.fromRGB(58, 36, 92), Enum.Material.Fabric)
	box("StallShelf", 0.4, 2.9, 16.2, 16.42, z0, z1, STALL, WOOD)
	box("StallTop", 0.1, 3.8, 18.4, 18.75, z0 + 0.2, z1 - 0.2, STALL, WOOD)
	box("StallNeon", 3.5, 3.66, 18.24, 18.4, z0, z1, PURPLE, NEON)
	for i = 0, #STALLS do
		local z = z0 - i * wide
		box("StallSide", 0.15, 3.4, FLOOR_Y, 18.4, z - 0.13, z + 0.13, STALL, WOOD)
	end
	local outward = CFrame.Angles(0, math.pi / 2, 0) -- the jersey's back faces the room
	for i, spec in STALLS do
		local z = z0 - (i - 0.5) * wide
		local at = Vector3.new(-WALL_X + 1.7, 13.75, z)
		H.tube("Hanger", parent, Vector3.new(at.X, 15.45, z + 2), Vector3.new(at.X, 15.45, z - 2), 0.12, METAL, Enum.Material.Metal)
		H.tube("Hook", parent, Vector3.new(at.X, 15.45, z), Vector3.new(at.X, 15, z), 0.1, METAL, Enum.Material.Metal)
		jersey(parent, CFrame.new(at) * outward, 1.25, kits[spec[1]], spec[2], spec[3])
		gear(parent, "Helmet", 4.74, CFrame.new(-WALL_X + 1.7, 17.02, z) * CFrame.Angles(0, -math.pi / 2, 0), 1.25, kits[spec[1]])
		if i % 2 == 0 then
			-- A gear bag on the seat.
			local bag = H.tube("Bag", parent, Vector3.new(-WALL_X + 2.4, 11.6, z + 1.3), Vector3.new(-WALL_X + 2.4, 11.6, z - 1.3), 1.05, DARK, Enum.Material.Fabric)
			bag.CanQuery = false
			for _, k in { -0.6, 0.6 } do
				H.tube("BagStrap", parent, Vector3.new(-WALL_X + 2.4, 11.6, z + k - 0.09), Vector3.new(-WALL_X + 2.4, 11.6, z + k + 0.09), 1.1, kits[spec[1]].Jersey, Enum.Material.Fabric)
			end
			H.glow(bag, Color3.fromRGB(255, 236, 214), 9, 0.7)
		end
	end
	-- The name over the stalls.
	local mid = (z0 + z1) / 2
	local board = H.part("LockerSign", parent, -WALL_X + 0.1, -WALL_X + 0.6, 19.3, 22.1, mid - 9.5, mid + 9.5, DARK)
	H.glow(board, PURPLE, 14, 1)
	local gui = H.sheet("LockerSignArt", parent, Vector3.new(0.05, 2.8, 19), CFrame.new(-WALL_X + 0.63, 20.7, mid), Enum.NormalId.Right, 40, 0)
	gui.Brightness = 2
	H.words(gui, "LOCKER ROOM", 88, 0, 0, 1, 1, WHITE)
	for _, y in { 19.3, 22.1 } do
		H.part("LockerSignNeon", parent, -WALL_X + 0.1, -WALL_X + 0.72, y - 0.08, y + 0.08, mid - 9.6, mid + 9.6, PURPLE, NEON)
	end

	-- A wooden rack of plain sticks beside the window, blades up, leaning on the back rail.
	local x0, x1 = -36, -30.9
	local base = FRONT_Z - 1.5 -- where the butt ends stand
	H.part("RackBase", parent, x0, x1, FLOOR_Y, FLOOR_Y + 0.35, base - 0.5, base + 0.7, STALL, WOOD)
	H.part("RackLip", parent, x0, x1, FLOOR_Y + 0.35, FLOOR_Y + 0.8, base - 0.5, base - 0.3, STALL, WOOD)
	for _, x in { x0, x1 } do
		H.part("RackPost", parent, x - 0.15, x + 0.15, FLOOR_Y, FLOOR_Y + 4.4, base + 0.3, base + 0.72, STALL, WOOD)
	end
	H.part("RackRail", parent, x0, x1, FLOOR_Y + 3.8, FLOOR_Y + 4.1, base + 0.5, base + 0.7, STALL, WOOD)
	for k = 0, 7 do
		local wobble = math.sin(k * 2.4) -- so they don't stand like soldiers
		local foot = CFrame.new(x0 + 0.65 + k * 0.54, FLOOR_Y + 0.42, base) * CFrame.Angles(math.rad(5.5), 0, math.rad(wobble * 1.2))
		stick(parent, foot * CFrame.Angles(0, math.rad(-62 + wobble * 7), 0) * CFrame.new(-0.5, 5.75, 0) * CFrame.Angles(0, 0, math.rad(135)), StickCosmetics.DefaultId)
	end
	-- A bucket of pucks next to it.
	local bucket = Vector3.new(-29.2, FLOOR_Y, -67.2)
	H.tube("Bucket", parent, bucket, bucket + Vector3.new(0, 1.7, 0), 1.7, Color3.fromRGB(200, 34, 52)).CanCollide = true
	for i, p in { { 0.1, 1.72, 0.1, 0.1 }, { -0.35, 1.86, -0.25, 0.4 }, { 0.35, 1.9, -0.2, -0.35 }, { 1.7, 0.1, -0.5, 0 }, { 1.2, 0.1, -1.5, 0 } } do
		local c = bucket + Vector3.new(p[1], p[2], p[3])
		local up = CFrame.Angles(p[4], 0, p[4]).YVector * 0.12
		H.tube("LoosePuck", parent, c - up, c + up, 0.9, Color3.fromRGB(16, 16, 18))
	end

	pad(parent, -31.4, -81, 6.6, 9, PURPLE, "CUSTOMIZE", "Customize")
end

local function cone(parent: Instance, x: number, y: number, z: number)
	local ORANGE = Color3.fromRGB(255, 106, 26)
	H.part("ConeBase", parent, x - 0.6, x + 0.6, y, y + 0.12, z - 0.6, z + 0.6, ORANGE)
	for k = 0, 13 do
		local at = Vector3.new(x, y + 0.12 + k * 0.115, z)
		H.tube("Cone", parent, at, at + Vector3.new(0, 0.115, 0), 0.92 - k * 0.055, if k >= 5 and k <= 8 then WHITE else ORANGE)
	end
end

local function practice(parent: Instance)
	local z = -116 -- the middle of the section
	local x0, x1 = -WALL_X + 0.4, -21
	local half, top = 9, FLOOR_Y + 0.12
	local BLUE, RED = Color3.fromRGB(30, 80, 200), Color3.fromRGB(205, 30, 50)
	H.part("PracticeIce", parent, x0, x1, FLOOR_Y, top, z - half, z + half, Color3.fromRGB(196, 210, 222))
	-- Low boards down both sides.
	for _, side in { -1, 1 } do
		local a = z + side * half
		H.part("PracticeBoard", parent, x0, x1 + 3, FLOOR_Y, FLOOR_Y + 2, a, a + side * 0.35, Color3.fromRGB(238, 240, 244))
		H.part("PracticeKick", parent, x0, x1 + 3.02, FLOOR_Y, FLOOR_Y + 0.4, a - side * 0.03, a + side * 0.38, Color3.fromRGB(240, 190, 50))
		H.part("PracticeCap", parent, x0, x1 + 3.05, FLOOR_Y + 2, FLOOR_Y + 2.16, a - side * 0.06, a + side * 0.41, BLUE)
	end

	-- The rink's own goal, facing the hall. The one it copies has its goal line at x 77, facing -X.
	local line = Vector3.new(-35, top, z)
	local goals = workspace:FindFirstChild("Rink") and workspace.Rink:FindFirstChild("Goals")
	local look = goals and goals:FindFirstChild("GoalEast") and goals.GoalEast:FindFirstChild("Look")
	if look then
		local move = CFrame.lookAt(line, line + Vector3.xAxis) * CFrame.lookAt(Vector3.new(77, 0, 0), Vector3.new(76, 0, 0)):Inverse()
		local goal = Instance.new("Model")
		goal.Name = "PracticeGoal"
		for _, src in look:GetDescendants() do
			if src:IsA("BasePart") then
				local p = src:Clone()
				p.CFrame = move * src.CFrame
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				p.Parent = goal
			end
		end
		goal.Parent = parent
	end
	local block = H.part("GoalBlock", parent, line.X - 3.4, line.X + 0.1, top, top + 4.1, z - 3.1, z + 3.1, DARK)
	block.Transparency = 1 -- so nobody walks through the goal
	block.CanQuery = false
	H.part("GoalLine", parent, line.X - 0.1, line.X + 0.1, top, top + 0.02, z - half + 0.05, z + half - 0.05, RED)
	-- A half circle of crease in front of the goal line.
	local crease = H.sheet("Crease", parent, Vector3.new(5, 0.05, 10), CFrame.new(line.X + 2.6, top + 0.01, z), Enum.NormalId.Top, 40, 1)
	crease.ClipsDescendants = true
	local arc = Instance.new("Frame")
	arc.AnchorPoint = Vector2.new(0.5, 0.5)
	arc.BackgroundColor3 = Color3.fromRGB(120, 185, 235)
	arc.Size = UDim2.fromOffset(360, 360)
	arc.Position = UDim2.fromScale(0.5, 0) -- centered on the goal line
	Instance.new("UICorner", arc).CornerRadius = UDim.new(0.5, 0)
	local edge = Instance.new("UIStroke")
	edge.Color = RED
	edge.Thickness = 5
	edge.Parent = arc
	arc.Parent = crease

	-- The shooting tarp: covers the goal except the four corners and the five-hole.
	local TARP = Color3.fromRGB(22, 60, 46)
	local function cloth(a: number, b: number, y0: number, y1: number)
		H.part("Tarp", parent, line.X - 0.06, line.X + 0.02, top + y0, top + y1, z + a, z + b, TARP, Enum.Material.Fabric).CanCollide = false
	end
	cloth(-2.9, 2.9, 3.6, 3.85)
	cloth(-1.55, 1.55, 2.55, 3.6)
	cloth(-2.9, 2.9, 1.25, 2.55)
	for _, side in { -1, 1 } do
		cloth(side * 2.75, side * 2.9, 2.55, 3.6)
		cloth(side * 2.75, side * 2.9, 0.05, 1.25)
		cloth(side * 0.45, side * 1.55, 0.05, 1.25)
	end
	local art = H.sheet("TarpArt", parent, Vector3.new(0.05, 2.2, 3.1), CFrame.new(line.X + 0.03, top + 2.45, z), Enum.NormalId.Right, 60, 1)
	H.words(art, "GARY", 62, 0, 0.02, 1, 0.5, WHITE)
	H.words(art, "0 SAVES", 26, 0, 0.5, 1, 0.22, GREEN)
	H.words(art, "SINCE 1987", 26, 0, 0.7, 1, 0.22, GREEN)

	-- Pucks: a row to shoot, a small pile, and one that found the net.
	local function puck(x: number, y: number, dz: number)
		H.tube("LoosePuck", parent, Vector3.new(x, top + y, z + dz), Vector3.new(x, top + y + 0.24, z + dz), 0.9, Color3.fromRGB(16, 16, 18))
	end
	for k = -2, 2 do
		puck(-25.5 + math.abs(k) * 0.35, 0, k * 1.7)
	end
	for _, p in { { 0, 0, 0 }, { 0.95, 0, 0.2 }, { 0.4, 0, 0.95 }, { 0.45, 0.24, 0.35 }, { -0.5, 0, 0.9 } } do
		puck(-23.5 + p[1], p[2], 6.4 + p[3])
	end
	puck(-36.4, 0, 1.9)
	for _, c in { { -29, -6.4 }, { -26.2, -6.9 }, { -23.4, -6.4 } } do
		cone(parent, c[1], top, z + c[2])
	end

	-- The name on the wall.
	local board = H.part("PracticeSign", parent, -WALL_X, -WALL_X + 0.5, 16.6, 19.4, z - 7.5, z + 7.5, DARK)
	H.glow(board, GREEN, 14, 1)
	local gui = H.sheet("PracticeSignArt", parent, Vector3.new(0.05, 2.8, 15), CFrame.new(-WALL_X + 0.53, 18, z), Enum.NormalId.Right, 40, 0)
	gui.Brightness = 2
	H.words(gui, "PRACTICE", 88, 0, 0, 1, 1, WHITE)
	for _, y in { 16.6, 19.4 } do
		H.part("PracticeSignNeon", parent, -WALL_X, -WALL_X + 0.62, y - 0.08, y + 0.08, z - 7.6, z + 7.6, GREEN, NEON)
	end
	pad(parent, -13.6, z, 6.6, 9, GREEN, "COMING SOON", nil)
end

-- The live score, hanging from the ceiling over the middle of the window. LobbyBoard fills it in.
local function gameBoard(parent: Instance)
	local half, y0, y1, z = 7, 22.5, 24.9, FRONT_Z - 1.4
	H.part("GameBoard", parent, -half - 0.15, half + 0.15, y0 - 0.15, y1 + 0.15, z, z + 0.35, DARK).CanCollide = false
	for _, x in { -5.5, 5.5 } do
		H.tube("Cable", parent, Vector3.new(x, y1, z + 0.17), Vector3.new(x, 26, z + 0.17), 0.1, DARK)
	end
	local art = H.sheet("GameBoardArt", parent, Vector3.new(half * 2, y1 - y0, 0.05), CFrame.new(0, (y0 + y1) / 2, z - 0.04), Enum.NormalId.Front, 40, 0)
	art.Brightness = 1.4
	for _, side in { { "Home", 0 }, { "Away", 0.66 } } :: { any } do
		local team = Instance.new("Frame")
		team.Position = UDim2.fromScale(side[2], 0)
		team.Size = UDim2.fromScale(0.34, 1)
		team.BackgroundColor3 = Config.Match.TeamColors[side[1] ]
		team.BorderSizePixel = 0
		team.Parent = art
		local home = side[1] == "Home"
		H.words(team, string.upper(side[1]), 38, if home then 0.04 else 0.3, 0, 0.66, 1, WHITE)
		H.words(team, "0", 68, if home then 0.68 else 0.04, 0, 0.28, 1, WHITE).Name = "Score"
		team.Name = side[1]
	end
	H.words(art, "--", 52, 0.34, 0.02, 0.32, 0.62, WHITE).Name = "Clock"
	H.words(art, "", 22, 0.34, 0.62, 0.32, 0.3, Color3.fromRGB(255, 205, 90)).Name = "Status"
end

function LobbySections.build(lobby: Instance, helpers: any)
	H = helpers
	lockerRoom(lobby)
	practice(lobby)
	gameBoard(lobby)
end

return LobbySections
